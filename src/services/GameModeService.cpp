#include "GameModeService.h"
#include "compat/QsWindow.h"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QSet>
#include <QStandardPaths>
#include <atomic>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <tlhelp32.h>
#endif

namespace {

#ifdef Q_OS_WIN
struct SekaiPowerThrottlingState
{
    ULONG Version;
    ULONG ControlMask;
    ULONG StateMask;
};

constexpr ULONG kPowerThrottlingVersion = 1;
constexpr ULONG kExecSpeed = 0x1;
constexpr ULONG kIgnoreTimerRes = 0x4;
constexpr ULONG kProcessPowerThrottling = 4;
constexpr int kQunsRunningD3dFullScreen = 3;

std::atomic<GameModeService*> s_gmInstance{nullptr};
std::atomic<bool> s_fgWakeQueued{false};
std::atomic<bool> s_fgWakeAgain{false};
std::atomic<bool> s_gmHibernatedMirror{false};

void setEcoQosAndPriority(bool eco, bool trimWorkingSet)
{
    HANDLE self = GetCurrentProcess();
    SetPriorityClass(self, eco ? IDLE_PRIORITY_CLASS : NORMAL_PRIORITY_CLASS);

    using SetProcessInfoFn = BOOL(WINAPI*)(HANDLE, PROCESS_INFORMATION_CLASS, LPVOID, DWORD);
    static auto fnSetProcessInfo = reinterpret_cast<SetProcessInfoFn>(
        GetProcAddress(GetModuleHandleW(L"kernel32.dll"), "SetProcessInformation"));
    if (fnSetProcessInfo) {
        SekaiPowerThrottlingState state{};
        state.Version = kPowerThrottlingVersion;
        state.ControlMask = kExecSpeed | kIgnoreTimerRes;
        state.StateMask = eco ? (kExecSpeed | kIgnoreTimerRes) : 0;
        if (!fnSetProcessInfo(self,
                              static_cast<PROCESS_INFORMATION_CLASS>(kProcessPowerThrottling),
                              &state,
                              sizeof(state))) {
            // Fallback for older Windows 10 builds that reject IGNORE_TIMER_RESOLUTION.
            state.ControlMask = kExecSpeed;
            state.StateMask = eco ? kExecSpeed : 0;
            fnSetProcessInfo(self,
                             static_cast<PROCESS_INFORMATION_CLASS>(kProcessPowerThrottling),
                             &state,
                             sizeof(state));
        }
    }

    if (eco && trimWorkingSet) {
        SetProcessWorkingSetSize(self, static_cast<SIZE_T>(-1), static_cast<SIZE_T>(-1));
    }
}

void CALLBACK foregroundWinEventProc(HWINEVENTHOOK, DWORD event, HWND fgHwnd,
                                     LONG idObject, LONG idChild, DWORD, DWORD)
{
    if (event != 0x0003 /*EVENT_SYSTEM_FOREGROUND*/
        || idObject != OBJID_WINDOW || idChild != CHILDID_SELF) {
        return;
    }
    if (s_gmHibernatedMirror.load(std::memory_order_acquire)) {
        wchar_t clsBuf[128]{};
        const QString cls = (fgHwnd && GetClassNameW(fgHwnd, clsBuf, static_cast<int>(std::size(clsBuf))) > 0)
            ? QString::fromWCharArray(clsBuf)
            : QStringLiteral("?");
        qInfo("GameModeService: WinEvent FOREGROUND cls=%s (hibernated)", qPrintable(cls));
    }
    if (auto* self = s_gmInstance.load(std::memory_order_acquire)) {
        if (!s_fgWakeQueued.exchange(true, std::memory_order_acq_rel)) {
            QMetaObject::invokeMethod(self, "onForegroundChanged", Qt::QueuedConnection);
        } else {
            // A wakeup is already queued but has not run yet: remember that
            // foreground moved again meanwhile (e.g. the decisive "desktop"
            // step in a Win+D burst) so onForegroundChanged re-polls once
            // more after the queued one instead of dropping this event.
            s_fgWakeAgain.store(true, std::memory_order_release);
        }
    }
}

bool isTransientFocusOverlay(const QString& cls, const QString& lowerExe)
{
    if (cls == QLatin1String("ForegroundStaging")
        || cls == QLatin1String("MultitaskingViewFrame")
        || cls == QLatin1String("TaskSwitchingWnd")
        || cls == QLatin1String("XamlExplorerHostIslandWindow")
        || cls == QLatin1String("Windows.UI.Core.CoreWindow")
        || cls.contains(QStringLiteral("ScreenClipping"), Qt::CaseInsensitive)
        || cls.contains(QStringLiteral("Snipping"), Qt::CaseInsensitive)) {
        return true;
    }
    return lowerExe == QLatin1String("gamebar.exe")
        || lowerExe == QLatin1String("gamebarftserver.exe")
        || lowerExe == QLatin1String("screenclippinghost.exe")
        || lowerExe == QLatin1String("snippingtool.exe")
        || lowerExe == QLatin1String("snipandsketch.exe")
        || lowerExe == QLatin1String("searchhost.exe")
        || lowerExe == QLatin1String("searchapp.exe")
        || lowerExe == QLatin1String("credentialuibroker.exe")
        || lowerExe == QLatin1String("lockapp.exe");
}

bool isD3dExclusiveFullscreenActive()
{
    using QueryStateFn = HRESULT(WINAPI*)(int*);
    static auto fnQueryState = reinterpret_cast<QueryStateFn>(
        GetProcAddress(GetModuleHandleW(L"shell32.dll"), "SHQueryUserNotificationState"));
    if (!fnQueryState)
        return false;
    int state = 0;
    return SUCCEEDED(fnQueryState(&state)) && state == kQunsRunningD3dFullScreen;
}

QString queryProcessExeNameWin(DWORD pid)
{
    if (pid == 0)
        return {};
    HANDLE proc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!proc)
        return {};
    wchar_t buf[MAX_PATH * 2]{};
    DWORD len = static_cast<DWORD>(std::size(buf));
    QString out;
    if (QueryFullProcessImageNameW(proc, 0, buf, &len) && len > 0) {
        out = QFileInfo(QString::fromWCharArray(buf, static_cast<int>(len))).fileName().toLower();
    }
    CloseHandle(proc);
    return out;
}

bool isSystemOverlayOrShellExe(const QString& lowerExe)
{
    if (lowerExe.isEmpty())
        return false;
    static const QSet<QString> kSystemExes = {
        QStringLiteral("explorer.exe"),
        QStringLiteral("dwm.exe"),
        QStringLiteral("sekaidesk.exe"),
        QStringLiteral("screenclippinghost.exe"),
        QStringLiteral("snippingtool.exe"),
        QStringLiteral("snipandsketch.exe"),
        QStringLiteral("textinputhost.exe"),
        QStringLiteral("pickerhost.exe"),
        QStringLiteral("shellexperiencehost.exe"),
        QStringLiteral("startmenuexperiencehost.exe"),
        QStringLiteral("searchhost.exe"),
        QStringLiteral("searchapp.exe"),
        QStringLiteral("searchui.exe"),
        QStringLiteral("lockapp.exe"),
        QStringLiteral("applicationframehost.exe"),
        QStringLiteral("credentialuibroker.exe"),
        QStringLiteral("credihost.exe"),
        QStringLiteral("consent.exe"),
        QStringLiteral("logonui.exe"),
        QStringLiteral("gamebar.exe"),
        QStringLiteral("gamebarftserver.exe"),
        QStringLiteral("wallpaper64.exe"),
        QStringLiteral("wallpaper32.exe"),
        QStringLiteral("sharex.exe"),
        QStringLiteral("flameshot.exe"),
        QStringLiteral("lightshot.exe"),
        QStringLiteral("greenshot.exe"),
        QStringLiteral("picpick.exe"),
    };
    return kSystemExes.contains(lowerExe);
}

bool isSystemOverlayWindowClass(const QString& cls)
{
    if (cls.isEmpty())
        return false;
    return cls == QStringLiteral("Progman")
        || cls == QStringLiteral("WorkerW")
        || cls == QStringLiteral("Shell_TrayWnd")
        || cls == QStringLiteral("Shell_SecondaryTrayWnd")
        || cls == QStringLiteral("NotifyIconOverflowWindow")
        || cls == QStringLiteral("Windows.UI.Core.CoreWindow")
        || cls == QStringLiteral("XamlExplorerHostIslandWindow")
        || cls == QStringLiteral("ForegroundStaging")
        || cls == QStringLiteral("MultitaskingViewFrame")
        || cls.contains(QStringLiteral("ScreenClipping"), Qt::CaseInsensitive)
        || cls.contains(QStringLiteral("Snipping"), Qt::CaseInsensitive);
}

bool isWindowGenuineBorderlessFullscreen(HWND hwnd)
{
    if (!hwnd || !IsWindowVisible(hwnd) || IsIconic(hwnd))
        return false;

    wchar_t classBuf[128]{};
    GetClassNameW(hwnd, classBuf, static_cast<int>(std::size(classBuf)));
    if (isSystemOverlayWindowClass(QString::fromWCharArray(classBuf)))
        return false;

    DWORD cloaked = 0;
    if (SUCCEEDED(DwmGetWindowAttribute(hwnd, 14 /*DWMWA_CLOAKED*/, &cloaked, sizeof(cloaked))) && cloaked != 0)
        return false;

    const LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    if ((exStyle & WS_EX_TOOLWINDOW) && !(exStyle & WS_EX_APPWINDOW))
        return false;

    const LONG_PTR style = GetWindowLongPtrW(hwnd, GWL_STYLE);
    if ((style & WS_CHILD) || (style & WS_CAPTION) != 0)
        return false;

    RECT wr{};
    if (!GetWindowRect(hwnd, &wr))
        return false;

    HMONITOR mon = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    if (!mon || !GetMonitorInfoW(mon, &mi))
        return false;

    constexpr LONG kTol = 2;
    return wr.left <= mi.rcMonitor.left + kTol
        && wr.top <= mi.rcMonitor.top + kTol
        && wr.right >= mi.rcMonitor.right - kTol
        && wr.bottom >= mi.rcMonitor.bottom - kTol;
}

bool isProcessAliveBySnapshot(DWORD pid, const QString& lowerExe)
{
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE)
        return false;

    PROCESSENTRY32W pe{};
    pe.dwSize = sizeof(pe);
    bool found = false;
    if (Process32FirstW(snap, &pe)) {
        do {
            if (pid != 0 && pe.th32ProcessID == pid) {
                found = true;
                break;
            }
            if (!lowerExe.isEmpty()
                && QString::fromWCharArray(pe.szExeFile).compare(lowerExe, Qt::CaseInsensitive) == 0) {
                found = true;
                break;
            }
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);
    return found;
}

DWORD findPidByExeName(const QString& lowerExe)
{
    if (lowerExe.isEmpty())
        return 0;
    HANDLE snap = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if (snap == INVALID_HANDLE_VALUE)
        return 0;

    PROCESSENTRY32W pe{};
    pe.dwSize = sizeof(pe);
    DWORD foundPid = 0;
    if (Process32FirstW(snap, &pe)) {
        do {
            if (QString::fromWCharArray(pe.szExeFile).compare(lowerExe, Qt::CaseInsensitive) == 0) {
                foundPid = pe.th32ProcessID;
                break;
            }
        } while (Process32NextW(snap, &pe));
    }
    CloseHandle(snap);
    return foundPid;
}

QString readRegistryString(HKEY root, const wchar_t* subKey, const wchar_t* valueName)
{
    HKEY key = nullptr;
    if (RegOpenKeyExW(root, subKey, 0, KEY_READ, &key) != ERROR_SUCCESS)
        return {};
    wchar_t buf[MAX_PATH * 2]{};
    DWORD type = 0;
    DWORD bytes = sizeof(buf);
    QString result;
    if (RegQueryValueExW(key, valueName, nullptr, &type, reinterpret_cast<LPBYTE>(buf), &bytes) == ERROR_SUCCESS
        && (type == REG_SZ || type == REG_EXPAND_SZ) && bytes >= sizeof(wchar_t)) {
        result = QString::fromWCharArray(buf).trimmed();
    }
    RegCloseKey(key);
    return result;
}

QString discoverRtssInstallDir()
{
    const QStringList regCandidates = {
        readRegistryString(HKEY_LOCAL_MACHINE, L"SOFTWARE\\WOW6432Node\\Unwinder\\RTSS", L"InstallDir"),
        readRegistryString(HKEY_LOCAL_MACHINE, L"SOFTWARE\\Unwinder\\RTSS", L"InstallDir"),
        readRegistryString(HKEY_CURRENT_USER, L"Software\\Unwinder\\RTSS", L"InstallDir"),
    };
    const QStringList dirCandidates = regCandidates + QStringList{
        QStringLiteral("C:/Program Files (x86)/RivaTuner Statistics Server"),
        QStringLiteral("C:/Program Files/RivaTuner Statistics Server"),
        QStringLiteral("D:/Program Files (x86)/RivaTuner Statistics Server"),
    };
    for (const QString& raw : dirCandidates) {
        if (raw.isEmpty())
            continue;
        QString dir = QDir::cleanPath(raw);
        if (QFileInfo::exists(dir + QStringLiteral("/RTSS.exe"))
            || QDir(dir + QStringLiteral("/Profiles")).exists()) {
            return dir;
        }
    }
    return {};
}
#endif

} // namespace

GameModeService::GameModeService(QObject* parent)
    : QObject(parent)
{
    loadConfig();
    PanelWindow::setTrimMemoryOnHibernate(m_trimMemoryInHibernate);
    refreshRtssStatus();

    m_pollTimer.setInterval(800);
    m_pollTimer.setTimerType(Qt::CoarseTimer);
    connect(&m_pollTimer, &QTimer::timeout, this, &GameModeService::pollForeground);

    m_enterConfirmTimer.setSingleShot(true);
    m_enterConfirmTimer.setTimerType(Qt::PreciseTimer);
    connect(&m_enterConfirmTimer, &QTimer::timeout, this, &GameModeService::pollForeground);
#ifdef Q_OS_WIN
    s_gmInstance.store(this, std::memory_order_release);
#endif
    if (m_autoDetect) {
        syncForegroundHook(true);
        m_pollTimer.start();
    }
}

GameModeService::~GameModeService()
{
#ifdef Q_OS_WIN
    s_gmInstance.store(nullptr, std::memory_order_release);
    s_gmHibernatedMirror.store(false, std::memory_order_release);
#endif
    syncForegroundHook(false);
}

void GameModeService::syncForegroundHook(bool enable)
{
#ifdef Q_OS_WIN
    if (enable && !m_fgWinEventHook) {
        m_fgWinEventHook = reinterpret_cast<void*>(
            SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND,
                            nullptr, foregroundWinEventProc, 0, 0,
                            WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS));
    } else if (!enable && m_fgWinEventHook) {
        UnhookWinEvent(reinterpret_cast<HWINEVENTHOOK>(m_fgWinEventHook));
        m_fgWinEventHook = nullptr;
    }
#else
    Q_UNUSED(enable)
#endif
}

int GameModeService::runWaitGameWatchdog(unsigned long targetPid,
                                         const QString& waitExe,
                                         const QString& instanceTag)
{
#ifdef Q_OS_WIN
    setEcoQosAndPriority(true, true);

    const QString lowerExe = waitExe.trimmed().toLower();
    DWORD currentPid = static_cast<DWORD>(targetPid);

    Sleep(600);

    while (true) {
        if (currentPid != 0) {
            HANDLE hProc = OpenProcess(SYNCHRONIZE, FALSE, currentPid);
            if (hProc) {
                while (true) {
                    DWORD waitRes = WaitForSingleObject(hProc, 1500);
                    SetProcessWorkingSetSize(GetCurrentProcess(), static_cast<SIZE_T>(-1), static_cast<SIZE_T>(-1));
                    if (waitRes != WAIT_TIMEOUT)
                        break;
                }
                CloseHandle(hProc);
                currentPid = 0;
            }
        }

        // Handle anti-cheat processes that deny SYNCHRONIZE, child relaunches of same exe,
        // or lingering exclusive Direct3D fullscreen sessions.
        Sleep(800);
        if (DWORD respawnPid = findPidByExeName(lowerExe); respawnPid != 0 && respawnPid != GetCurrentProcessId()) {
            currentPid = respawnPid;
            SetProcessWorkingSetSize(GetCurrentProcess(), static_cast<SIZE_T>(-1), static_cast<SIZE_T>(-1));
            Sleep(700);
            continue;
        }
        if ((currentPid != 0 && isProcessAliveBySnapshot(currentPid, QString())) || isD3dExclusiveFullscreenActive()) {
            SetProcessWorkingSetSize(GetCurrentProcess(), static_cast<SIZE_T>(-1), static_cast<SIZE_T>(-1));
            Sleep(700);
            continue;
        }
        break;
    }

    // Wait briefly until main instance's single-instance mutex has closed.
    const std::wstring mutexName = instanceTag.isEmpty()
        ? std::wstring(L"Local\\SekaiDesk_SingleInstance_v1")
        : (std::wstring(L"Local\\SekaiDesk_SingleInstance_") + instanceTag.toStdWString());
    for (int i = 0; i < 30; ++i) {
        HANDLE hMtx = OpenMutexW(SYNCHRONIZE, FALSE, mutexName.c_str());
        if (!hMtx)
            break;
        CloseHandle(hMtx);
        Sleep(150);
    }

    wchar_t exeBuf[MAX_PATH * 2]{};
    DWORD len = GetModuleFileNameW(nullptr, exeBuf, static_cast<DWORD>(std::size(exeBuf)));
    if (len > 0) {
        const QString exePath = QString::fromWCharArray(exeBuf, static_cast<int>(len));
        const QString workDir = QFileInfo(exePath).absolutePath();
        const std::wstring wExe = exePath.toStdWString();
        const std::wstring wDir = workDir.toStdWString();
        std::wstring cmdLine = L"\"" + wExe + L"\"";
        if (!instanceTag.isEmpty())
            cmdLine += L" --instance=\"" + instanceTag.toStdWString() + L"\"";

        STARTUPINFOW si{};
        si.cb = sizeof(si);
        PROCESS_INFORMATION pi{};
        if (CreateProcessW(wExe.c_str(), cmdLine.data(), nullptr, nullptr, FALSE,
                           DETACHED_PROCESS, nullptr, wDir.c_str(), &si, &pi)) {
            CloseHandle(pi.hThread);
            CloseHandle(pi.hProcess);
        }
    }
    return 0;
#else
    Q_UNUSED(targetPid)
    Q_UNUSED(waitExe)
    Q_UNUSED(instanceTag)
    return 0;
#endif
}

QString GameModeService::normalizeExeName(const QString& exeOrPath)
{
    QString trimmed = exeOrPath.trimmed();
    if (trimmed.isEmpty())
        return {};
    if (trimmed.startsWith('"') && trimmed.endsWith('"') && trimmed.size() >= 2)
        trimmed = trimmed.mid(1, trimmed.size() - 2).trimmed();
    QString name = QFileInfo(trimmed).fileName().toLower();
    if (name.isEmpty())
        name = trimmed.toLower();
    if (!name.isEmpty() && !name.endsWith(QStringLiteral(".exe")))
        name += QStringLiteral(".exe");
    return name;
}

QStringList GameModeService::defaultGameList()
{
    return {
        QStringLiteral("cs2.exe"),
        QStringLiteral("csgo.exe"),
        QStringLiteral("valorant.exe"),
        QStringLiteral("valorant-win64-shipping.exe"),
        QStringLiteral("league of legends.exe"),
        QStringLiteral("genshinimpact.exe"),
        QStringLiteral("starrail.exe"),
        QStringLiteral("zenlesszonezero.exe"),
        QStringLiteral("wuthering waves.exe"),
        QStringLiteral("client-win64-shipping.exe"),
        QStringLiteral("eldenring.exe"),
        QStringLiteral("darksoulsiii.exe"),
        QStringLiteral("sekiro.exe"),
        QStringLiteral("cyberpunk2077.exe"),
        QStringLiteral("witcher3.exe"),
        QStringLiteral("r5apex.exe"),
        QStringLiteral("overwatch.exe"),
        QStringLiteral("dota2.exe"),
        QStringLiteral("tslgame.exe"),
        QStringLiteral("fortniteclient-win64-shipping.exe"),
        QStringLiteral("gta5.exe"),
        QStringLiteral("rdr2.exe"),
        QStringLiteral("javaw.exe"),
        QStringLiteral("osu!.exe"),
        QStringLiteral("holocure.exe"),
        QStringLiteral("cinebench.exe"),
        QStringLiteral("cinebench windows 64 bit.exe"),
        QStringLiteral("furmark.exe"),
        QStringLiteral("furmark_win64.exe"),
        QStringLiteral("furmark_gui.exe"),
        QStringLiteral("3dmark.exe"),
        QStringLiteral("superposition.exe"),
    };
}

QStringList GameModeService::defaultExcludeList()
{
    return {
        QStringLiteral("chrome.exe"),
        QStringLiteral("msedge.exe"),
        QStringLiteral("firefox.exe"),
        QStringLiteral("brave.exe"),
        QStringLiteral("opera.exe"),
        QStringLiteral("vivaldi.exe"),
        QStringLiteral("vlc.exe"),
        QStringLiteral("mpv.exe"),
        QStringLiteral("mpc-hc64.exe"),
        QStringLiteral("mpc-be64.exe"),
        QStringLiteral("potplayermini64.exe"),
        QStringLiteral("explorer.exe"),
        QStringLiteral("dwm.exe"),
        QStringLiteral("screenclippinghost.exe"),
        QStringLiteral("snippingtool.exe"),
        QStringLiteral("textinputhost.exe"),
        QStringLiteral("pickerhost.exe"),
        QStringLiteral("searchhost.exe"),
        QStringLiteral("searchapp.exe"),
        QStringLiteral("shellexperiencehost.exe"),
        QStringLiteral("startmenuexperiencehost.exe"),
        QStringLiteral("applicationframehost.exe"),
        QStringLiteral("lockapp.exe"),
        QStringLiteral("sekaidesk.exe"),
        QStringLiteral("obs64.exe"),
        QStringLiteral("discord.exe"),
        QStringLiteral("spotify.exe"),
        QStringLiteral("code.exe"),
        QStringLiteral("windowsterminal.exe"),
    };
}

QString GameModeService::configFilePath()
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(dir);
    return dir + QStringLiteral("/game_mode.json");
}

void GameModeService::loadConfig()
{
    m_gameList = defaultGameList();
    m_excludeList = defaultExcludeList();

    QFile f(configFilePath());
    if (!f.open(QIODevice::ReadOnly))
        return;

    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject())
        return;

    const QJsonObject obj = doc.object();
    if (obj.contains(QStringLiteral("autoDetect")))
        m_autoDetect = obj.value(QStringLiteral("autoDetect")).toBool(true);
    const QString m = obj.value(QStringLiteral("mode")).toString(QStringLiteral("hibernate")).toLower();
    if (m == QStringLiteral("hibernate") || m == QStringLiteral("zero"))
        m_mode = m;
    if (obj.contains(QStringLiteral("restoreTaskbarInZero")))
        m_restoreTaskbarInZero = obj.value(QStringLiteral("restoreTaskbarInZero")).toBool(true);
    if (obj.contains(QStringLiteral("trimMemoryInHibernate")))
        m_trimMemoryInHibernate = obj.value(QStringLiteral("trimMemoryInHibernate")).toBool(false);

    auto readStringArray = [](const QJsonObject& o, const QString& key, QStringList& dst) {
        if (!o.contains(key) || !o.value(key).isArray())
            return;
        QStringList parsed;
        QSet<QString> seen;
        for (const QJsonValue& v : o.value(key).toArray()) {
            const QString norm = normalizeExeName(v.toString());
            if (!norm.isEmpty() && !seen.contains(norm)) {
                seen.insert(norm);
                parsed.append(norm);
            }
        }
        dst = parsed;
    };

    readStringArray(obj, QStringLiteral("gameList"), m_gameList);
    readStringArray(obj, QStringLiteral("excludeList"), m_excludeList);

    // Ensure system screenshot / shell overlays are always present in existing configs
    const QStringList kMandatorySystemExcludes = {
        QStringLiteral("screenclippinghost.exe"),
        QStringLiteral("snippingtool.exe"),
        QStringLiteral("textinputhost.exe"),
        QStringLiteral("pickerhost.exe"),
        QStringLiteral("searchapp.exe"),
    };
    for (const QString& sysExe : kMandatorySystemExcludes) {
        if (!m_excludeList.contains(sysExe) && !m_gameList.contains(sysExe))
            m_excludeList.append(sysExe);
    }
}

void GameModeService::saveConfig() const
{
    QJsonObject obj;
    obj.insert(QStringLiteral("autoDetect"), m_autoDetect);
    obj.insert(QStringLiteral("mode"), m_mode);
    obj.insert(QStringLiteral("restoreTaskbarInZero"), m_restoreTaskbarInZero);
    obj.insert(QStringLiteral("trimMemoryInHibernate"), m_trimMemoryInHibernate);

    QJsonArray games;
    for (const QString& g : m_gameList)
        games.append(g);
    obj.insert(QStringLiteral("gameList"), games);

    QJsonArray excludes;
    for (const QString& e : m_excludeList)
        excludes.append(e);
    obj.insert(QStringLiteral("excludeList"), excludes);

    QFile f(configFilePath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    }
}

void GameModeService::setAutoDetect(bool on)
{
    if (m_autoDetect == on)
        return;
    m_autoDetect = on;
    saveConfig();
    if (on) {
        syncForegroundHook(true);
        m_pollTimer.setInterval(m_hibernatedState && m_fgWinEventHook ? 1500 : 800);
        m_pollTimer.start();
    } else {
        m_pollTimer.stop();
        syncForegroundHook(false);
        m_pendingHits = 0;
        m_clearMisses = 0;
        const bool wasManualSuspended = m_manualSuspended;
        m_manualSuspended = false;
        if (m_autoActive) {
            m_autoActive = false;
            m_activeGameExe.clear();
            m_activeGameTitle.clear();
            m_activeReason.clear();
            applyEffectiveState(QStringLiteral("Auto-Detect Disabled"));
            emit activeChanged();
        } else if (m_manualActive && wasManualSuspended) {
            applyEffectiveState(QStringLiteral("Auto-Detect Disabled"));
            emit activeChanged();
        }
    }
    setStatus(on ? QStringLiteral("Auto Game Mode enabled (%1)").arg(m_mode)
                 : QStringLiteral("Auto Game Mode disabled"));
    emit autoDetectChanged();
}

void GameModeService::setMode(const QString& mode)
{
    const QString normalized = (mode.trimmed().toLower() == QStringLiteral("zero"))
        ? QStringLiteral("zero")
        : QStringLiteral("hibernate");
    if (m_mode == normalized)
        return;
    m_mode = normalized;
    saveConfig();
    emit modeChanged();
}

void GameModeService::setRestoreTaskbarInZero(bool on)
{
    if (m_restoreTaskbarInZero == on)
        return;
    m_restoreTaskbarInZero = on;
    saveConfig();
    emit restoreTaskbarInZeroChanged();
}

void GameModeService::setTrimMemoryInHibernate(bool on)
{
    if (m_trimMemoryInHibernate == on)
        return;
    m_trimMemoryInHibernate = on;
    PanelWindow::setTrimMemoryOnHibernate(on);
    saveConfig();
    emit trimMemoryInHibernateChanged();
}

void GameModeService::toggleManual()
{
    setManualActive(!m_manualActive);
}

void GameModeService::setManualActive(bool on)
{
    if (m_manualActive == on)
        return;
    m_manualActive = on;
    m_manualSuspended = false;
    if (on) {
        m_activeGameExe = QStringLiteral("Manual");
        m_activeGameTitle = QStringLiteral("Manual Game Mode");
        m_activeReason = QStringLiteral("Ctrl+Alt+G / Manual Toggle");
        emit activeChanged();
        applyEffectiveState(QStringLiteral("Manual"));
    } else {
        if (!m_autoActive) {
            m_activeGameExe.clear();
            m_activeGameTitle.clear();
            m_activeReason.clear();
        }
        applyEffectiveState(QStringLiteral("Manual Off"));
        emit activeChanged();
    }
}

void GameModeService::addGameExe(const QString& exeOrPath)
{
    const QString norm = normalizeExeName(exeOrPath);
    if (norm.isEmpty())
        return;
    if (m_excludeList.removeAll(norm) > 0)
        emit excludeListChanged();
    if (!m_gameList.contains(norm)) {
        m_gameList.prepend(norm);
        saveConfig();
        emit gameListChanged();
        setStatus(QStringLiteral("Added %1 to Game List").arg(norm));
    }
}

void GameModeService::removeGameExe(const QString& exe)
{
    const QString norm = normalizeExeName(exe);
    if (m_gameList.removeAll(norm) > 0) {
        saveConfig();
        emit gameListChanged();
    }
}

void GameModeService::addExcludeExe(const QString& exeOrPath)
{
    const QString norm = normalizeExeName(exeOrPath);
    if (norm.isEmpty())
        return;
    if (m_gameList.removeAll(norm) > 0)
        emit gameListChanged();
    if (!m_excludeList.contains(norm)) {
        m_excludeList.prepend(norm);
        saveConfig();
        emit excludeListChanged();
        setStatus(QStringLiteral("Excluded %1 from Auto Game Mode").arg(norm));
    }
}

void GameModeService::removeExcludeExe(const QString& exe)
{
    const QString norm = normalizeExeName(exe);
    if (m_excludeList.removeAll(norm) > 0) {
        saveConfig();
        emit excludeListChanged();
    }
}

void GameModeService::resetDefaultLists()
{
    m_gameList = defaultGameList();
    m_excludeList = defaultExcludeList();
    saveConfig();
    emit gameListChanged();
    emit excludeListChanged();
    setStatus(QStringLiteral("Reset Game & Exclude lists to defaults"));
}

void GameModeService::refreshRtssStatus()
{
#ifdef Q_OS_WIN
    const QString dir = discoverRtssInstallDir();
    const bool detected = !dir.isEmpty();
    bool excluded = false;
    if (detected) {
        const QString cfgPath = dir + QStringLiteral("/Profiles/SekaiDesk.exe.cfg");
        QFile f(cfgPath);
        if (f.open(QIODevice::ReadOnly)) {
            const QString content = QString::fromUtf8(f.readAll());
            excluded = content.contains(QStringLiteral("EnableHooking=0"), Qt::CaseInsensitive);
        }
    }
    if (m_rtssDetected != detected || m_rtssExcluded != excluded || m_rtssInstallDir != dir) {
        m_rtssDetected = detected;
        m_rtssExcluded = excluded;
        m_rtssInstallDir = dir;
        emit rtssStatusChanged();
    }
#endif
}

bool GameModeService::applyRtssExclusion()
{
#ifdef Q_OS_WIN
    refreshRtssStatus();
    if (!m_rtssDetected || m_rtssInstallDir.isEmpty()) {
        setStatus(QStringLiteral("RTSS not found on system"));
        return false;
    }

    const QByteArray profileBytes =
        "[Hooking]\r\n"
        "EnableHooking=0\r\n"
        "\r\n"
        "[RendererDirect3D8]\r\n"
        "HookDirect3D8=0\r\n"
        "\r\n"
        "[RendererDirect3D9]\r\n"
        "HookDirect3D9=0\r\n"
        "\r\n"
        "[RendererDirect3D10]\r\n"
        "HookDXGI=0\r\n"
        "\r\n"
        "[RendererDirect3D11]\r\n"
        "HookDXGI=0\r\n"
        "\r\n"
        "[RendererDirect3D12]\r\n"
        "HookDirect3D12=0\r\n"
        "HookDXGI=0\r\n"
        "\r\n"
        "[RendererOpenGL]\r\n"
        "HookOpenGL=0\r\n"
        "\r\n"
        "[RendererVulkan]\r\n"
        "HookVulkan=0\r\n";

    const QString profilesDir = m_rtssInstallDir + QStringLiteral("/Profiles");
    QDir().mkpath(profilesDir);
    const QString destPath = QDir::toNativeSeparators(profilesDir + QStringLiteral("/SekaiDesk.exe.cfg"));

    QFile destFile(destPath);
    if (destFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        destFile.write(profileBytes);
        destFile.close();
        refreshRtssStatus();
        setStatus(QStringLiteral("RTSS profile created: %1").arg(destPath));
        return m_rtssExcluded;
    }

    // Program Files (x86) requires UAC elevation: stage in %TEMP% and copy with runas.
    const QString tempPath = QDir::toNativeSeparators(
        QStandardPaths::writableLocation(QStandardPaths::TempLocation) + QStringLiteral("/SekaiDesk_rtss.cfg"));
    QFile tmp(tempPath);
    if (!tmp.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        setStatus(QStringLiteral("Failed to stage temporary RTSS profile"));
        return false;
    }
    tmp.write(profileBytes);
    tmp.close();

    const QString cmdArgs = QStringLiteral("/c if not exist \"%1\" mkdir \"%1\" & copy /y \"%2\" \"%3\"")
                                .arg(QDir::toNativeSeparators(profilesDir), tempPath, destPath);
    const std::wstring wArgs = cmdArgs.toStdWString();

    SHELLEXECUTEINFOW sei{};
    sei.cbSize = sizeof(sei);
    sei.fMask = SEE_MASK_NOCLOSEPROCESS;
    sei.lpVerb = L"runas";
    sei.lpFile = L"cmd.exe";
    sei.lpParameters = wArgs.c_str();
    sei.nShow = SW_HIDE;

    if (ShellExecuteExW(&sei)) {
        if (sei.hProcess) {
            WaitForSingleObject(sei.hProcess, 8000);
            CloseHandle(sei.hProcess);
        }
        QFile::remove(tempPath);
        refreshRtssStatus();
        if (m_rtssExcluded) {
            setStatus(QStringLiteral("RTSS exclusion applied via UAC"));
            return true;
        }
    } else {
        QFile::remove(tempPath);
    }

    setStatus(QStringLiteral("Could not write RTSS profile (UAC declined or denied)"));
    return false;
#else
    return false;
#endif
}

void GameModeService::setStatus(const QString& msg)
{
    if (m_lastStatus == msg)
        return;
    m_lastStatus = msg;
    emit lastStatusChanged();
}

void GameModeService::applyProcessPowerState(bool eco)
{
#ifdef Q_OS_WIN
    setEcoQosAndPriority(eco, m_trimMemoryInHibernate);
#else
    Q_UNUSED(eco)
#endif
}

void GameModeService::applyEffectiveState(const QString& reason)
{
    const bool wantHibernated = (m_manualActive && !m_manualSuspended)
        || (m_autoActive && m_mode == QStringLiteral("hibernate"));
    if (wantHibernated == m_hibernatedState)
        return;

    m_hibernatedState = wantHibernated;
    s_gmHibernatedMirror.store(wantHibernated, std::memory_order_release);
    qInfo("GameModeService: %s (%s)", wantHibernated ? "ENTER HIBERNATE" : "EXIT HIBERNATE", qPrintable(reason));
    // Restore NORMAL_PRIORITY + disable EcoQoS BEFORE waking QML/PanelWindow/services,
    // and only apply EcoQoS AFTER overlays/timers pause when entering Hibernate.
    if (!wantHibernated)
        applyProcessPowerState(false);
    emit hibernateChanged(wantHibernated, reason);
    if (wantHibernated)
        applyProcessPowerState(true);

    if (m_autoDetect)
        m_pollTimer.setInterval((wantHibernated && m_fgWinEventHook) ? 1500 : 800);
}

void GameModeService::setSpotlightOverride(bool open)
{
    if (m_spotlightOverride == open)
        return;
    m_spotlightOverride = open;
    if (m_hibernatedState) {
        if (open) {
            applyProcessPowerState(false);
        } else {
            applyProcessPowerState(true);
            emit spotlightHiddenWhileHibernated();
        }
    }
}

bool GameModeService::launchWaitGameAndExit(unsigned long targetPid, const QString& exeName)
{
#ifdef Q_OS_WIN
    if (m_zeroLaunching)
        return false;
    m_zeroLaunching = true;

    const QString exePath = QCoreApplication::applicationFilePath();
    const QString workDir = QCoreApplication::applicationDirPath();
    const QString cleanExe = exeName.trimmed().toLower();
    QString cmdLine = QStringLiteral("\"%1\" --wait-game=%2 --wait-exe=\"%3\"")
                          .arg(QDir::toNativeSeparators(exePath))
                          .arg(targetPid)
                          .arg(cleanExe);
    if (!m_instanceTag.isEmpty())
        cmdLine += QStringLiteral(" --instance=\"%1\"").arg(m_instanceTag);

    std::wstring wExe = QDir::toNativeSeparators(exePath).toStdWString();
    std::wstring wDir = QDir::toNativeSeparators(workDir).toStdWString();
    std::wstring wCmd = cmdLine.toStdWString();

    STARTUPINFOW si{};
    si.cb = sizeof(si);
    PROCESS_INFORMATION pi{};
    if (!CreateProcessW(wExe.c_str(), wCmd.data(), nullptr, nullptr, FALSE,
                        DETACHED_PROCESS, nullptr, wDir.c_str(), &si, &pi)) {
        qWarning("GameModeService: CreateProcessW watchdog failed (err=%lu)", GetLastError());
        m_zeroLaunching = false;
        return false;
    }

    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);

    qInfo("GameModeService: Zero-Footprint handoff -> watchdog waiting for %s (pid=%lu)",
          qPrintable(cleanExe), targetPid);
    emit zeroFootprintRequested();
    return true;
#else
    Q_UNUSED(targetPid)
    Q_UNUSED(exeName)
    return false;
#endif
}

void GameModeService::pollForeground()
{
    pollForegroundInternal(false);
}

void GameModeService::onForegroundChanged()
{
#ifdef Q_OS_WIN
    s_fgWakeQueued.store(false, std::memory_order_release);
    // While hibernated this process runs at IDLE_PRIORITY_CLASS + EcoQoS,
    // which can delay the queued poll by seconds under game load — exactly
    // when Win+D responsiveness matters. Lift throttling for the poll, then
    // re-apply it if we are still hibernated afterwards.
    const bool wasHibernated = m_hibernatedState;
    if (wasHibernated)
        applyProcessPowerState(false);
#endif
    pollForegroundInternal(true);
#ifdef Q_OS_WIN
    if (wasHibernated && m_hibernatedState)
        applyProcessPowerState(true);
    if (s_fgWakeAgain.exchange(false, std::memory_order_acq_rel))
        QMetaObject::invokeMethod(this, "onForegroundChanged", Qt::QueuedConnection);
#endif
}

void GameModeService::pollForegroundInternal(bool fromEventHook)
{
#ifdef Q_OS_WIN
    if (!m_autoDetect || m_zeroLaunching)
        return;
    if (m_spotlightOverride)
        return;

    HWND hwnd = GetForegroundWindow();
    DWORD pid = 0;
    QString exe;
    QString cls;
    QString title;
    QString triggerReason;
    bool matched = false;

    if (hwnd) {
        GetWindowThreadProcessId(hwnd, &pid);
        if (pid != 0 && pid != GetCurrentProcessId()) {
            exe = queryProcessExeNameWin(pid);
            const bool isExcluded = (!exe.isEmpty() && (m_excludeList.contains(exe) || isSystemOverlayOrShellExe(exe)));
            if (!isExcluded) {
                wchar_t classBuf[128]{};
                GetClassNameW(hwnd, classBuf, static_cast<int>(std::size(classBuf)));
                cls = QString::fromWCharArray(classBuf);
                const bool isDesktopShell = isSystemOverlayWindowClass(cls);

                if (!isDesktopShell) {
                    const QString displayExe = exe.isEmpty()
                        ? QStringLiteral("protected-game")
                        : exe;
                    if (!exe.isEmpty() && m_gameList.contains(exe)
                        && IsWindowVisible(hwnd) && !IsIconic(hwnd)) {
                        matched = true;
                        triggerReason = QStringLiteral("Game List (%1)").arg(displayExe);
                    } else if (IsWindowVisible(hwnd) && !IsIconic(hwnd) && isD3dExclusiveFullscreenActive()) {
                        matched = true;
                        triggerReason = QStringLiteral("D3D Fullscreen (%1)").arg(displayExe);
                    } else if (isWindowGenuineBorderlessFullscreen(hwnd)) {
                        matched = true;
                        triggerReason = QStringLiteral("Borderless Fullscreen (%1)").arg(displayExe);
                    }
                }
            } else {
                wchar_t classBuf[128]{};
                GetClassNameW(hwnd, classBuf, static_cast<int>(std::size(classBuf)));
                cls = QString::fromWCharArray(classBuf);
            }
        }
    }

    // Foreground descriptors used by the Win+D / desktop exit paths below.
    const bool fgIconic = (hwnd && IsIconic(hwnd));
    const bool fgIsDesktopShell = (cls == QStringLiteral("Progman")
        || cls == QStringLiteral("WorkerW")
        || cls == QStringLiteral("Shell_TrayWnd")
        || cls == QStringLiteral("Shell_SecondaryTrayWnd")
        || exe == QStringLiteral("explorer.exe"));
    const bool fgIsTransient = isTransientFocusOverlay(cls, exe);

    // Manual Game Mode is sticky by design, except: when the foreground
    // transitions onto the desktop shell (Win+D "show desktop"), suspend it
    // so the desktop layer (dock/widgets) comes back. Leaving the desktop for
    // a real window (game or app) resumes manual hibernate. Edge-triggered on
    // entering the desktop, so toggling manual ON while already sitting on
    // the desktop still hides the shell as intended. Only meaningful while
    // auto-detect polling runs; this function already bails out without it.
    const bool fgKnown = (hwnd && pid != 0 && pid != GetCurrentProcessId());
    const bool fgBecameDesktop = fgKnown && fgIsDesktopShell && !m_fgWasDesktopShell;
    if (m_manualActive && fgKnown) {
        if (!m_manualSuspended && fgBecameDesktop) {
            m_manualSuspended = true;
            applyEffectiveState(QStringLiteral("Manual suspended: desktop foreground (Win+D)"));
            emit activeChanged();
        } else if (m_manualSuspended && !fgIsDesktopShell && !fgIsTransient) {
            m_manualSuspended = false;
            applyEffectiveState(QStringLiteral("Manual resumed: foreground left desktop"));
            emit activeChanged();
        }
    }
    if (fgKnown)
        m_fgWasDesktopShell = fgIsDesktopShell;

    // Transition-only foreground log while Game Mode is engaged: pinpoints
    // Win+D detection latency (press -> first poll seeing the desktop)
    // without spamming a line per poll tick.
    if (fgKnown && (m_manualActive || m_autoActive || m_hibernatedState)) {
        const QString fgKey = cls + QLatin1Char('|') + exe + (fgIconic ? QLatin1String("|iconic") : QString());
        if (fgKey != m_lastFgLogKey) {
            m_lastFgLogKey = fgKey;
            qInfo("GameModeService: fg change cls=%s exe=%s iconic=%d desktop=%d transient=%d fromHook=%d",
                  qPrintable(cls), qPrintable(exe), fgIconic ? 1 : 0, fgIsDesktopShell ? 1 : 0,
                  fgIsTransient ? 1 : 0, fromEventHook ? 1 : 0);
        }
    }

    const QString displayExe = exe.isEmpty() ? QStringLiteral("protected-game") : exe;

    if (matched) {
        wchar_t titleBuf[256]{};
        int len = GetWindowTextW(hwnd, titleBuf, static_cast<int>(std::size(titleBuf)));
        title = (len > 0) ? QString::fromWCharArray(titleBuf, len).trimmed() : displayExe;

        m_clearMisses = 0;
        m_d3dExitRetries = 0;
        if (m_pendingPid == pid && m_pendingExe == displayExe) {
            if (!fromEventHook)
                ++m_pendingHits;
        } else {
            m_pendingPid = pid;
            m_pendingExe = displayExe;
            m_pendingTitle = title;
            m_pendingReason = triggerReason;
            m_pendingHits = 1;
        }

        // Require 2 confirmation checks: instant event-hook fires a 160ms follow-up
        // instead of waiting up to ~2.4s on the coarse 800ms poll timer.
        if (m_pendingHits == 1 && fromEventHook && !m_autoActive) {
            m_enterConfirmTimer.start(160);
        }
        if (m_pendingHits >= 2) {
            m_enterConfirmTimer.stop();
            if (m_mode == QStringLiteral("zero") && !m_manualActive) {
                if (launchWaitGameAndExit(pid, exe))
                    return;
            }
            if (!m_autoActive || m_activeGameExe != displayExe) {
                m_autoActive = true;
                m_activeGameExe = displayExe;
                m_activeGameTitle = title;
                m_activeReason = triggerReason;
                emit activeChanged();
                applyEffectiveState(triggerReason);
            }
        }
        return;
    }

    // No active game in foreground.
    m_pendingHits = 0;
    if (!m_autoActive && fromEventHook && hwnd && pid != 0 && pid != GetCurrentProcessId()) {
        const bool isExcl = (!exe.isEmpty() && (m_excludeList.contains(exe) || isSystemOverlayOrShellExe(exe)));
        if (!isExcl && !isSystemOverlayWindowClass(cls)) {
            // Borderless/fullscreen games sometimes finish resizing 100-250ms after focus switch.
            m_enterConfirmTimer.start(220);
        } else {
            m_enterConfirmTimer.stop();
        }
    } else if (!fromEventHook) {
        m_enterConfirmTimer.stop();
    }
    if (m_autoActive) {
        const bool transientOverlay = fgIsTransient;
        // The D3D-exclusive veto only applies while the fullscreen app itself
        // still owns the foreground. After Win+D (or minimizing the game) the
        // foreground is the desktop shell / an iconic window / another app,
        // even though SHQueryUserNotificationState may keep reporting
        // QUNS_RUNNING_D3D_FULL_SCREEN for the minimized exclusive app —
        // vetoing there would keep the shell hibernated on the desktop forever.
        const bool fgIsActiveGame = !fgIconic && !fgIsDesktopShell
            && (exe.isEmpty() || exe == m_activeGameExe);
        const bool d3dActive = isD3dExclusiveFullscreenActive();
        const bool d3dBlocksExit = d3dActive && fgIsActiveGame;
        qInfo("GameModeService: exit-path poll fgCls=%s fgExe=%s iconic=%d desktop=%d transient=%d d3d=%d d3dBlocks=%d fromHook=%d misses=%d manual=%d manualSusp=%d",
              qPrintable(cls), qPrintable(exe), fgIconic ? 1 : 0, fgIsDesktopShell ? 1 : 0,
              transientOverlay ? 1 : 0, d3dActive ? 1 : 0, d3dBlocksExit ? 1 : 0,
              fromEventHook ? 1 : 0, m_clearMisses, m_manualActive ? 1 : 0,
              m_manualSuspended ? 1 : 0);
        if (d3dBlocksExit) {
            m_clearMisses = 0;
            if (fromEventHook && !transientOverlay && m_d3dExitRetries < 3) {
                ++m_d3dExitRetries;
                QTimer::singleShot(110, Qt::PreciseTimer, this, [this]() {
                    if (m_autoActive)
                        pollForegroundInternal(true);
                });
            }
            return;
        }
        m_d3dExitRetries = 0;
        if (fgIsDesktopShell || fgIconic || (fromEventHook && !transientOverlay)) {
            // Instant wakeup when landing on the desktop (Win+D), a minimized
            // game, or a real app. Desktop/iconic count on the timer path too:
            // the foreground event for "desktop" is easy to lose in the Win+D
            // burst (coalesced wakeups), and the next poll must not need a
            // second miss to notice the user is sitting on the desktop.
            m_clearMisses = 2;
        } else {
            ++m_clearMisses;
        }
        if (m_clearMisses >= 2) {
            m_autoActive = false;
            if (!m_manualActive) {
                m_activeGameExe.clear();
                m_activeGameTitle.clear();
                m_activeReason.clear();
            }
            applyEffectiveState(fromEventHook ? QStringLiteral("Instant Alt-Tab (%1)").arg(exe.isEmpty() ? cls : exe)
                                              : QStringLiteral("Game Inactive"));
            emit activeChanged();
        }
    }
#else
    Q_UNUSED(fromEventHook)
#endif
}
