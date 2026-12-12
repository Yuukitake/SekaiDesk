#include "ThemeStoreService.h"
#include "core/SettingsStore.h"

#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QDirIterator>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QPointer>
#include <QProcess>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QUrl>
#include <QVariantMap>
#include <QVersionNumber>
#include <functional>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <winhttp.h>
#ifndef WINHTTP_OPTION_REDIRECT_POLICY
#define WINHTTP_OPTION_REDIRECT_POLICY 88
#endif
#ifndef WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS
#define WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS 2
#endif
#endif

#ifndef SEKAIDESK_VERSION
#define SEKAIDESK_VERSION "0.3.6"
#endif

namespace {

constexpr char kDefaultRegistryUrl[] =
    "https://raw.githubusercontent.com/Yuukitake/SekaiDesk/main/registry.json";

QString stripVersionPrefix(const QString& ver)
{
    QString s = ver.trimmed();
    if (s.startsWith(QLatin1Char('v'), Qt::CaseInsensitive))
        s = s.mid(1);
    const int dash = s.indexOf(QLatin1Char('-'));
    if (dash > 0)
        s = s.left(dash);
    return s;
}

bool isVersionNewer(const QString& latestRaw, const QString& currentRaw)
{
    const QString lClean = stripVersionPrefix(latestRaw);
    const QString cClean = stripVersionPrefix(currentRaw);
    if (lClean.isEmpty() || cClean.isEmpty())
        return false;
    const QVersionNumber latest = QVersionNumber::fromString(lClean);
    const QVersionNumber current = QVersionNumber::fromString(cClean);
    if (latest.isNull() || current.isNull())
        return false;
    return QVersionNumber::compare(latest, current) > 0;
}

#ifdef Q_OS_WIN
struct StoreHttpHandles {
    HINTERNET hSession = nullptr;
    HINTERNET hConnect = nullptr;
    HINTERNET hRequest = nullptr;

    ~StoreHttpHandles()
    {
        if (hRequest) WinHttpCloseHandle(hRequest);
        if (hConnect) WinHttpCloseHandle(hConnect);
        if (hSession) WinHttpCloseHandle(hSession);
    }
};

bool openStoreHttpRequest(const QString& urlStr,
                          const QString& extraHeaders,
                          int timeoutMs,
                          StoreHttpHandles& out,
                          DWORD& outStatusCode,
                          qint64& outContentLength,
                          QString& outError)
{
    outStatusCode = 0;
    outContentLength = -1;

    const QUrl url(urlStr);
    if (!url.isValid() || url.host().isEmpty()) {
        outError = QStringLiteral("Invalid theme store URL");
        return false;
    }

    const bool isHttps = (url.scheme().compare(QStringLiteral("https"), Qt::CaseInsensitive) == 0);
    const INTERNET_PORT port = static_cast<INTERNET_PORT>(url.port(isHttps ? 443 : 80));
    QString path = url.path(QUrl::FullyEncoded);
    if (path.isEmpty())
        path = QStringLiteral("/");
    if (url.hasQuery())
        path += QLatin1Char('?') + url.query(QUrl::FullyEncoded);

    const QString ua = QStringLiteral("SekaiDesk-ThemeStore/") + QStringLiteral(SEKAIDESK_VERSION);
    out.hSession = WinHttpOpen(
        reinterpret_cast<LPCWSTR>(ua.utf16()),
        WINHTTP_ACCESS_TYPE_AUTOMATIC_PROXY,
        WINHTTP_NO_PROXY_NAME,
        WINHTTP_NO_PROXY_BYPASS,
        0);
    if (!out.hSession) {
        outError = QStringLiteral("WinHttpOpen failed (%1)").arg(GetLastError());
        return false;
    }

    WinHttpSetTimeouts(out.hSession, timeoutMs, timeoutMs, timeoutMs, timeoutMs);
    DWORD redirPolicy = WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS;
    WinHttpSetOption(out.hSession, WINHTTP_OPTION_REDIRECT_POLICY, &redirPolicy, sizeof(redirPolicy));

    const std::wstring hostW = url.host().toStdWString();
    out.hConnect = WinHttpConnect(out.hSession, hostW.c_str(), port, 0);
    if (!out.hConnect) {
        outError = QStringLiteral("Connection failed (%1)").arg(GetLastError());
        return false;
    }

    const std::wstring pathW = path.toStdWString();
    out.hRequest = WinHttpOpenRequest(
        out.hConnect,
        L"GET",
        pathW.c_str(),
        nullptr,
        WINHTTP_NO_REFERER,
        WINHTTP_DEFAULT_ACCEPT_TYPES,
        isHttps ? WINHTTP_FLAG_SECURE : 0);
    if (!out.hRequest) {
        outError = QStringLiteral("Request init failed (%1)").arg(GetLastError());
        return false;
    }

    WinHttpSetOption(out.hRequest, WINHTTP_OPTION_REDIRECT_POLICY, &redirPolicy, sizeof(redirPolicy));

    if (!extraHeaders.isEmpty()) {
        const std::wstring hdrW = extraHeaders.toStdWString();
        WinHttpAddRequestHeaders(out.hRequest, hdrW.c_str(), static_cast<DWORD>(hdrW.size()),
                                 WINHTTP_ADDREQ_FLAG_ADD | WINHTTP_ADDREQ_FLAG_REPLACE);
    }

    if (!WinHttpSendRequest(out.hRequest, WINHTTP_NO_ADDITIONAL_HEADERS, 0,
                            WINHTTP_NO_REQUEST_DATA, 0, 0, 0)) {
        outError = QStringLiteral("Network error (%1)").arg(GetLastError());
        return false;
    }

    if (!WinHttpReceiveResponse(out.hRequest, nullptr)) {
        outError = QStringLiteral("No server response (%1)").arg(GetLastError());
        return false;
    }

    DWORD statusSize = sizeof(outStatusCode);
    WinHttpQueryHeaders(out.hRequest,
                        WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER,
                        WINHTTP_HEADER_NAME_BY_INDEX,
                        &outStatusCode,
                        &statusSize,
                        WINHTTP_NO_HEADER_INDEX);

    wchar_t clBuf[64]{};
    DWORD clBytes = sizeof(clBuf);
    if (WinHttpQueryHeaders(out.hRequest,
                            WINHTTP_QUERY_CONTENT_LENGTH,
                            WINHTTP_HEADER_NAME_BY_INDEX,
                            clBuf,
                            &clBytes,
                            WINHTTP_NO_HEADER_INDEX)) {
        bool ok = false;
        const qint64 len = QString::fromWCharArray(clBuf).trimmed().toLongLong(&ok);
        if (ok && len > 0)
            outContentLength = len;
    }

    if (outStatusCode < 200 || outStatusCode >= 300) {
        outError = QStringLiteral("HTTP %1").arg(outStatusCode);
        return false;
    }
    return true;
}

bool storeHttpGetBytes(const QString& urlStr,
                       QByteArray& outBytes,
                       QString& outError,
                       const std::atomic<bool>& cancelFlag)
{
    outBytes.clear();
    StoreHttpHandles http;
    DWORD status = 0;
    qint64 contentLen = -1;
    const QString headers = QStringLiteral("Cache-Control: no-cache\r\nPragma: no-cache\r\n");
    if (!openStoreHttpRequest(urlStr, headers, 12000, http, status, contentLen, outError))
        return false;

    DWORD avail = 0;
    while (WinHttpQueryDataAvailable(http.hRequest, &avail) && avail > 0) {
        if (cancelFlag.load()) {
            outError = QStringLiteral("Cancelled");
            return false;
        }
        const DWORD toRead = qMin<DWORD>(avail, 65536);
        QByteArray chunk(static_cast<int>(toRead), Qt::Uninitialized);
        DWORD readBytes = 0;
        if (!WinHttpReadData(http.hRequest, chunk.data(), toRead, &readBytes) || readBytes == 0)
            break;
        chunk.truncate(static_cast<int>(readBytes));
        outBytes.append(chunk);
        if (outBytes.size() > 8 * 1024 * 1024) {
            outError = QStringLiteral("Catalog response too large");
            return false;
        }
    }
    return true;
}

bool storeHttpDownloadFile(const QString& urlStr,
                           const QString& destPath,
                           const std::function<void(qint64, qint64)>& onProgress,
                           QString& outError,
                           const std::atomic<bool>& cancelFlag)
{
    StoreHttpHandles http;
    DWORD status = 0;
    qint64 contentLen = -1;
    const QString headers = QStringLiteral("Cache-Control: no-cache\r\n");
    if (!openStoreHttpRequest(urlStr, headers, 25000, http, status, contentLen, outError))
        return false;

    QFile outFile(destPath);
    if (!outFile.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        outError = QStringLiteral("Cannot write temporary preset zip");
        return false;
    }

    qint64 downloaded = 0;
    QElapsedTimer uiThrottle;
    uiThrottle.start();

    if (onProgress)
        onProgress(0, contentLen);

    DWORD avail = 0;
    while (WinHttpQueryDataAvailable(http.hRequest, &avail)) {
        if (avail == 0)
            break;
        if (cancelFlag.load()) {
            outFile.close();
            QFile::remove(destPath);
            outError = QStringLiteral("Cancelled");
            return false;
        }
        const DWORD toRead = qMin<DWORD>(avail, 65536);
        QByteArray buf(static_cast<int>(toRead), Qt::Uninitialized);
        DWORD readBytes = 0;
        if (!WinHttpReadData(http.hRequest, buf.data(), toRead, &readBytes)) {
            outError = QStringLiteral("Download stream interrupted (%1)").arg(GetLastError());
            outFile.close();
            QFile::remove(destPath);
            return false;
        }
        if (readBytes == 0)
            break;

        const qint64 written = outFile.write(buf.constData(), static_cast<qint64>(readBytes));
        if (written != static_cast<qint64>(readBytes)) {
            outError = QStringLiteral("Disk write error while downloading preset");
            outFile.close();
            QFile::remove(destPath);
            return false;
        }
        downloaded += static_cast<qint64>(readBytes);
        if (downloaded > 128 * 1024 * 1024) {
            outError = QStringLiteral("Preset archive exceeds 128 MB safety limit");
            outFile.close();
            QFile::remove(destPath);
            return false;
        }

        if (onProgress && uiThrottle.elapsed() >= 70) {
            uiThrottle.restart();
            onProgress(downloaded, contentLen);
        }
    }

    outFile.flush();
    outFile.close();
    if (onProgress)
        onProgress(downloaded, contentLen > 0 ? contentLen : downloaded);
    return true;
}

bool extractZipSilentWin32(const QString& zipPath, const QString& stageDir, QString& outError)
{
    QDir().mkpath(stageDir);

    // Primary: Windows built-in bsdtar (tar.exe) supports .zip silently via CREATE_NO_WINDOW
    const QString zipNative = QDir::toNativeSeparators(zipPath);
    const QString stageNative = QDir::toNativeSeparators(stageDir);

    auto runHiddenCmd = [](const QString& cmdLine, DWORD& exitCode) -> bool {
        STARTUPINFOW si{};
        si.cb = sizeof(si);
        si.dwFlags = STARTF_USESHOWWINDOW;
        si.wShowWindow = SW_HIDE;
        PROCESS_INFORMATION pi{};
        std::wstring mutableCmd = cmdLine.toStdWString();
        if (!CreateProcessW(nullptr, mutableCmd.data(), nullptr, nullptr, FALSE,
                            CREATE_NO_WINDOW | NORMAL_PRIORITY_CLASS, nullptr, nullptr, &si, &pi)) {
            return false;
        }
        WaitForSingleObject(pi.hProcess, 45000);
        exitCode = 1;
        GetExitCodeProcess(pi.hProcess, &exitCode);
        CloseHandle(pi.hThread);
        CloseHandle(pi.hProcess);
        return true;
    };

    DWORD exitCode = 1;
    const QString tarCmd = QStringLiteral("tar.exe -xf \"%1\" -C \"%2\"").arg(zipNative, stageNative);
    if (runHiddenCmd(tarCmd, exitCode) && exitCode == 0)
        return true;

    // Fallback: hidden PowerShell Expand-Archive
    QString zEsc = zipNative;
    zEsc.replace(QLatin1Char('\''), QStringLiteral("''"));
    QString sEsc = stageNative;
    sEsc.replace(QLatin1Char('\''), QStringLiteral("''"));
    const QString psCmd = QStringLiteral(
        "powershell.exe -NoProfile -NonInteractive -WindowStyle Hidden -Command "
        "\"Expand-Archive -LiteralPath '%1' -DestinationPath '%2' -Force\"")
        .arg(zEsc, sEsc);
    DWORD psExit = 1;
    if (runHiddenCmd(psCmd, psExit) && psExit == 0)
        return true;

    outError = QStringLiteral("Failed to extract theme archive (tar=%1, ps=%2)").arg(exitCode).arg(psExit);
    return false;
}
#endif

} // namespace

ThemeStoreService::ThemeStoreService(SettingsStore* settings, QObject* parent)
    : QObject(parent)
    , m_settings(settings)
{
    const QString genericData = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const QString baseDir = genericData.isEmpty() ? QCoreApplication::applicationDirPath() : genericData;
    m_themesDir = QDir(baseDir).absoluteFilePath(QStringLiteral("SekaiDesk/themes"));
    QDir().mkpath(m_themesDir);
    seedBundledPresets();

    m_registryUrl = m_settings
        ? m_settings->stringValue(QStringLiteral("theme.registryUrl"), QString::fromLatin1(kDefaultRegistryUrl)).trimmed()
        : QString::fromLatin1(kDefaultRegistryUrl);
    if (m_registryUrl.isEmpty())
        m_registryUrl = QString::fromLatin1(kDefaultRegistryUrl);

    QString savedActive = m_settings
        ? m_settings->stringValue(QStringLiteral("theme.activePreset"), QStringLiteral("pjsk")).trimmed()
        : QStringLiteral("pjsk");
    savedActive = sanitizePresetId(savedActive);
    if (savedActive.isEmpty())
        savedActive = QStringLiteral("pjsk");

    if (savedActive != QLatin1String("pjsk")) {
        const QString entryQml = QDir(m_themesDir).absoluteFilePath(savedActive + QStringLiteral("/PresetShell.qml"));
        if (!QFileInfo::exists(entryQml)) {
            qWarning("ThemeStoreService: saved active preset '%s' missing PresetShell.qml; falling back to pjsk.",
                     qPrintable(savedActive));
            savedActive = QStringLiteral("pjsk");
            if (m_settings)
                m_settings->set(QStringLiteral("theme.activePreset"), savedActive);
        }
    }

    m_activePreset = savedActive;
    rescanAndRebuild();
    m_statusMessage = (m_activePreset == QLatin1String("pjsk"))
        ? QStringLiteral("Built-in PJSK active")
        : QStringLiteral("Active preset: %1").arg(m_activePreset);

    // Background catalog check so a bundled preset can self-update to the
    // latest pack from the registry without the user opening the store.
    if (QFileInfo::exists(QDir(m_themesDir).absoluteFilePath(QStringLiteral("material-you/PresetShell.qml"))))
        refreshCatalog();
}

ThemeStoreService::~ThemeStoreService()
{
    m_destroyed.store(true);
    joinWorkerIfFinished();
    if (m_worker.joinable())
        m_worker.detach();
}

void ThemeStoreService::joinWorkerIfFinished()
{
    if (m_worker.joinable() && !m_workerBusy.load())
        m_worker.join();
}

QString ThemeStoreService::sanitizePresetId(const QString& id)
{
    QString clean = id.trimmed().toLower();
    clean.remove(QRegularExpression(QStringLiteral("[^a-z0-9_-]")));
    if (clean.startsWith(QLatin1Char('_')) || clean.startsWith(QLatin1Char('.')))
        clean.clear();
    return clean;
}

QString ThemeStoreService::activePresetQmlUrl() const
{
    if (m_activePreset.isEmpty() || m_activePreset == QLatin1String("pjsk"))
        return {};
    const QString path = QDir(m_themesDir).absoluteFilePath(m_activePreset + QStringLiteral("/PresetShell.qml"));
    if (!QFileInfo::exists(path))
        return {};
    return QUrl::fromLocalFile(path).toString();
}

QString ThemeStoreService::activePresetDirUrl() const
{
    if (m_activePreset.isEmpty() || m_activePreset == QLatin1String("pjsk"))
        return {};
    const QString dirPath = QDir(m_themesDir).absoluteFilePath(m_activePreset);
    QString url = QUrl::fromLocalFile(dirPath).toString();
    if (!url.endsWith(QLatin1Char('/')))
        url += QLatin1Char('/');
    return url;
}

QVariantMap ThemeStoreService::scanLocalPreset(const QString& dirPath, const QString& folderId) const
{
    QVariantMap out;
    out.insert(QStringLiteral("id"), folderId);
    out.insert(QStringLiteral("name"), folderId);
    out.insert(QStringLiteral("author"), QStringLiteral("Community"));
    out.insert(QStringLiteral("version"), QStringLiteral("1.0.0"));
    out.insert(QStringLiteral("installedVersion"), QStringLiteral("1.0.0"));
    out.insert(QStringLiteral("description"), QStringLiteral("Installed local preset pack."));
    out.insert(QStringLiteral("tags"), QStringList{QStringLiteral("Local")});
    out.insert(QStringLiteral("accent"), QStringLiteral("#04FEEE"));
    out.insert(QStringLiteral("previewColorA"), QStringLiteral("#04FEEE"));
    out.insert(QStringLiteral("previewColorB"), QStringLiteral("#1E293B"));
    out.insert(QStringLiteral("license"), QStringLiteral("Custom"));
    out.insert(QStringLiteral("builtIn"), false);
    out.insert(QStringLiteral("installed"), true);
    out.insert(QStringLiteral("updateAvailable"), false);
    out.insert(QStringLiteral("downloadUrl"), QString());
    out.insert(QStringLiteral("sizeKb"), 0);

    const QString manifestPath = QDir(dirPath).absoluteFilePath(QStringLiteral("manifest.json"));
    QFile f(manifestPath);
    if (f.open(QIODevice::ReadOnly)) {
        const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
        if (doc.isObject()) {
            const QJsonObject obj = doc.object();
            if (!obj.value(QStringLiteral("name")).toString().isEmpty())
                out.insert(QStringLiteral("name"), obj.value(QStringLiteral("name")).toString());
            if (!obj.value(QStringLiteral("author")).toString().isEmpty())
                out.insert(QStringLiteral("author"), obj.value(QStringLiteral("author")).toString());
            const QString ver = obj.value(QStringLiteral("version")).toString().trimmed();
            if (!ver.isEmpty()) {
                out.insert(QStringLiteral("version"), ver);
                out.insert(QStringLiteral("installedVersion"), ver);
            }
            if (!obj.value(QStringLiteral("description")).toString().isEmpty())
                out.insert(QStringLiteral("description"), obj.value(QStringLiteral("description")).toString());
            if (!obj.value(QStringLiteral("accent")).toString().isEmpty())
                out.insert(QStringLiteral("accent"), obj.value(QStringLiteral("accent")).toString());
            if (!obj.value(QStringLiteral("previewColorA")).toString().isEmpty())
                out.insert(QStringLiteral("previewColorA"), obj.value(QStringLiteral("previewColorA")).toString());
            if (!obj.value(QStringLiteral("previewColorB")).toString().isEmpty())
                out.insert(QStringLiteral("previewColorB"), obj.value(QStringLiteral("previewColorB")).toString());
            if (!obj.value(QStringLiteral("license")).toString().isEmpty())
                out.insert(QStringLiteral("license"), obj.value(QStringLiteral("license")).toString());
            const QJsonArray tagsArr = obj.value(QStringLiteral("tags")).toArray();
            if (!tagsArr.isEmpty()) {
                QStringList t;
                for (const QJsonValue& v : tagsArr) {
                    const QString ts = v.toString().trimmed();
                    if (!ts.isEmpty())
                        t.append(ts);
                }
                if (!t.isEmpty())
                    out.insert(QStringLiteral("tags"), t);
            }
        }
    }
    return out;
}

void ThemeStoreService::seedBundledPresets()
{
    // Presets shipped next to the executable (<exeDir>/themes/<id>) are
    // copied into the per-user themes dir on first run / version upgrade,
    // so users get material-you preinstalled without downloading anything.
    // Later updates flow through the normal registry pack download.
    const QString bundledRoot = QDir(QCoreApplication::applicationDirPath())
                                    .absoluteFilePath(QStringLiteral("themes"));
    QDir bundled(bundledRoot);
    if (!bundled.exists())
        return;

    const QFileInfoList dirs = bundled.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QFileInfo& fi : dirs) {
        const QString id = sanitizePresetId(fi.fileName());
        if (id.isEmpty() || id == QLatin1String("pjsk") || id != fi.fileName().toLower())
            continue;
        if (!QFileInfo::exists(QDir(fi.absoluteFilePath()).absoluteFilePath(QStringLiteral("PresetShell.qml"))))
            continue;

        const QString bundledVer = scanLocalPreset(fi.absoluteFilePath(), id)
                                       .value(QStringLiteral("installedVersion")).toString();
        const QString destDir = QDir(m_themesDir).absoluteFilePath(id);
        const QString destEntry = QDir(destDir).absoluteFilePath(QStringLiteral("PresetShell.qml"));
        QString installedVer;
        if (QFileInfo::exists(destEntry)) {
            installedVer = scanLocalPreset(destDir, id)
                               .value(QStringLiteral("installedVersion")).toString();
            if (!isVersionNewer(bundledVer, installedVer))
                continue;
        }

        bool ok = true;
        QDirIterator it(fi.absoluteFilePath(), QDir::Files | QDir::Subdirectories, QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString src = it.next();
            const QString rel = QDir(fi.absoluteFilePath()).relativeFilePath(src);
            const QString dst = QDir(destDir).absoluteFilePath(rel);
            QDir().mkpath(QFileInfo(dst).absolutePath());
            QFile::remove(dst);
            if (!QFile::copy(src, dst)) {
                ok = false;
                break;
            }
        }
        qInfo("ThemeStoreService: %s bundled preset %s v%s -> %s",
              ok ? "seeded" : "FAILED seeding", qPrintable(id),
              qPrintable(bundledVer), qPrintable(destDir));
    }
}

void ThemeStoreService::maybeAutoUpdatePresets()
{
    // Called on the GUI thread after a successful registry sync. Downloads
    // the first installed preset that has a newer registry version using
    // the normal install worker; new files take effect on next launch
    // (the running QML is already loaded in memory).
    if (m_autoUpdateAttempted || m_workerBusy.load())
        return;
    m_autoUpdateAttempted = true;
    for (const QVariant& itemVar : m_presets) {
        const QVariantMap item = itemVar.toMap();
        if (item.value(QStringLiteral("installed")).toBool()
            && item.value(QStringLiteral("updateAvailable")).toBool()) {
            const QString id = item.value(QStringLiteral("id")).toString();
            qInfo("ThemeStoreService: auto-update available for %s, downloading", qPrintable(id));
            installPreset(id);
            break;
        }
    }
}

void ThemeStoreService::rescanAndRebuild()
{
    QVariantList result;

    // 1. Built-in PJSK preset (always present, cannot be deleted)
    QVariantMap pjsk;
    pjsk.insert(QStringLiteral("id"), QStringLiteral("pjsk"));
    pjsk.insert(QStringLiteral("name"), QStringLiteral("PJSK (SekaiPop)"));
    pjsk.insert(QStringLiteral("author"), QStringLiteral("Yuukitake"));
    pjsk.insert(QStringLiteral("version"), QStringLiteral(SEKAIDESK_VERSION));
    pjsk.insert(QStringLiteral("installedVersion"), QStringLiteral(SEKAIDESK_VERSION));
    pjsk.insert(QStringLiteral("description"),
                QStringLiteral("Built-in pop-comic desktop shell with animated TopBar, keycap Dock, 2.5D phone Quick Panel & stickers."));
    pjsk.insert(QStringLiteral("tags"), QStringList{QStringLiteral("Built-in"), QStringLiteral("Pop-Comic"), QStringLiteral("Default")});
    pjsk.insert(QStringLiteral("accent"), QStringLiteral("#04FEEE"));
    pjsk.insert(QStringLiteral("previewColorA"), QStringLiteral("#04FEEE"));
    pjsk.insert(QStringLiteral("previewColorB"), QStringLiteral("#FF5C9A"));
    pjsk.insert(QStringLiteral("license"), QStringLiteral("MIT"));
    pjsk.insert(QStringLiteral("builtIn"), true);
    pjsk.insert(QStringLiteral("installed"), true);
    pjsk.insert(QStringLiteral("updateAvailable"), false);
    pjsk.insert(QStringLiteral("downloadUrl"), QString());
    pjsk.insert(QStringLiteral("sizeKb"), 0);
    result.append(pjsk);

    // 2. Scan local installed folders under %LOCALAPPDATA%/SekaiDesk/themes/
    QMap<QString, QVariantMap> localMap;
    QDir root(m_themesDir);
    const QFileInfoList dirs = root.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QFileInfo& fi : dirs) {
        const QString folderId = sanitizePresetId(fi.fileName());
        if (folderId.isEmpty() || folderId == QLatin1String("pjsk") || folderId != fi.fileName().toLower())
            continue;
        const QString entryQml = QDir(fi.absoluteFilePath()).absoluteFilePath(QStringLiteral("PresetShell.qml"));
        if (!QFileInfo::exists(entryQml))
            continue;
        localMap.insert(folderId, scanLocalPreset(fi.absoluteFilePath(), folderId));
    }

    // 3. Merge remote catalog entries with locally installed versions
    QSet<QString> seen;
    for (const QVariant& itemVar : m_remoteCatalog) {
        QVariantMap item = itemVar.toMap();
        const QString id = sanitizePresetId(item.value(QStringLiteral("id")).toString());
        if (id.isEmpty() || id == QLatin1String("pjsk") || seen.contains(id))
            continue;
        seen.insert(id);

        const bool isInstalled = localMap.contains(id);
        item.insert(QStringLiteral("builtIn"), false);
        item.insert(QStringLiteral("installed"), isInstalled);
        if (isInstalled) {
            const QVariantMap loc = localMap.value(id);
            const QString instVer = loc.value(QStringLiteral("installedVersion")).toString();
            const QString remVer = item.value(QStringLiteral("version")).toString();
            item.insert(QStringLiteral("installedVersion"), instVer);
            item.insert(QStringLiteral("updateAvailable"), isVersionNewer(remVer, instVer));
        } else {
            item.insert(QStringLiteral("installedVersion"), QString());
            item.insert(QStringLiteral("updateAvailable"), false);
        }
        result.append(item);
    }

    // 4. Append any local-only presets not listed in remote catalog
    for (auto it = localMap.constBegin(); it != localMap.constEnd(); ++it) {
        if (!seen.contains(it.key()))
            result.append(it.value());
    }

    m_presets = result;
    emit presetsChanged();
}

void ThemeStoreService::refreshCatalog()
{
    if (m_workerBusy.load())
        return;
    joinWorkerIfFinished();

    m_workerBusy.store(true);
    m_refreshing = true;
    m_errorMessage.clear();
    m_statusMessage = QStringLiteral("Fetching theme catalog...");
    emit stateChanged();

#ifdef Q_OS_WIN
    const QString url = m_registryUrl;
    QPointer<ThemeStoreService> guard(this);
    m_worker = std::thread([this, guard, url]() {
        QByteArray bytes;
        QString err;
        const bool ok = storeHttpGetBytes(url, bytes, err, m_destroyed);

        if (m_destroyed.load())
            return;

        QVariantList parsed;
        if (ok) {
            const QJsonDocument doc = QJsonDocument::fromJson(bytes);
            if (doc.isObject()) {
                const QJsonArray arr = doc.object().value(QStringLiteral("themes")).toArray();
                for (const QJsonValue& val : arr) {
                    const QJsonObject o = val.toObject();
                    const QString id = sanitizePresetId(o.value(QStringLiteral("id")).toString());
                    if (id.isEmpty() || id == QLatin1String("pjsk"))
                        continue;
                    QVariantMap m;
                    m.insert(QStringLiteral("id"), id);
                    m.insert(QStringLiteral("name"), o.value(QStringLiteral("name")).toString(id));
                    m.insert(QStringLiteral("author"), o.value(QStringLiteral("author")).toString(QStringLiteral("Yuukitake")));
                    m.insert(QStringLiteral("version"), o.value(QStringLiteral("version")).toString(QStringLiteral("1.0.0")));
                    m.insert(QStringLiteral("description"), o.value(QStringLiteral("description")).toString());
                    m.insert(QStringLiteral("accent"), o.value(QStringLiteral("accent")).toString(QStringLiteral("#04FEEE")));
                    m.insert(QStringLiteral("previewColorA"), o.value(QStringLiteral("previewColorA")).toString(QStringLiteral("#04FEEE")));
                    m.insert(QStringLiteral("previewColorB"), o.value(QStringLiteral("previewColorB")).toString(QStringLiteral("#1E293B")));
                    m.insert(QStringLiteral("license"), o.value(QStringLiteral("license")).toString(QStringLiteral("MIT")));
                    m.insert(QStringLiteral("downloadUrl"), o.value(QStringLiteral("downloadUrl")).toString());
                    m.insert(QStringLiteral("sizeKb"), o.value(QStringLiteral("sizeKb")).toInt(0));
                    QStringList tags;
                    for (const QJsonValue& tv : o.value(QStringLiteral("tags")).toArray()) {
                        const QString ts = tv.toString().trimmed();
                        if (!ts.isEmpty())
                            tags.append(ts);
                    }
                    m.insert(QStringLiteral("tags"), tags);
                    parsed.append(m);
                }
            } else {
                err = QStringLiteral("Invalid registry.json format");
            }
        }

        QMetaObject::invokeMethod(qApp, [guard, parsed, err]() {
            if (!guard)
                return;
            guard->m_workerBusy.store(false);
            guard->m_refreshing = false;
            if (!err.isEmpty()) {
                guard->m_errorMessage = err;
                guard->m_statusMessage = QStringLiteral("Offline / catalog unavailable (%1)").arg(err);
            } else {
                guard->m_remoteCatalog = parsed;
                guard->m_errorMessage.clear();
                guard->m_statusMessage = QStringLiteral("Store synced · %1 downloadable preset(s)").arg(parsed.size());
                guard->rescanAndRebuild();
                guard->maybeAutoUpdatePresets();
            }
            emit guard->stateChanged();
        }, Qt::QueuedConnection);
    });
#else
    m_workerBusy.store(false);
    m_refreshing = false;
    emit stateChanged();
#endif
}

void ThemeStoreService::installPreset(const QString& rawId)
{
    const QString id = sanitizePresetId(rawId);
    if (id.isEmpty() || id == QLatin1String("pjsk"))
        return;
    if (m_workerBusy.load())
        return;
    joinWorkerIfFinished();

    QString downloadUrl;
    QString presetName = id;
    for (const QVariant& itemVar : m_presets) {
        const QVariantMap item = itemVar.toMap();
        if (item.value(QStringLiteral("id")).toString() == id) {
            downloadUrl = item.value(QStringLiteral("downloadUrl")).toString().trimmed();
            const QString nm = item.value(QStringLiteral("name")).toString().trimmed();
            if (!nm.isEmpty())
                presetName = nm;
            break;
        }
    }
    if (downloadUrl.isEmpty()) {
        m_errorMessage = QStringLiteral("No download URL available for '%1'").arg(presetName);
        emit stateChanged();
        return;
    }

    m_workerBusy.store(true);
    m_busyPresetId = id;
    m_downloadProgress = 0.0;
    m_errorMessage.clear();
    m_statusMessage = QStringLiteral("Downloading %1...").arg(presetName);
    emit stateChanged();
    emit progressChanged();

#ifdef Q_OS_WIN
    const QString themesDir = m_themesDir;
    QPointer<ThemeStoreService> guard(this);
    m_worker = std::thread([this, guard, id, presetName, downloadUrl, themesDir]() {
        const QString tmpZip = QDir(themesDir).absoluteFilePath(QStringLiteral("_tmp_") + id + QStringLiteral(".zip"));
        const QString stageDir = QDir(themesDir).absoluteFilePath(QStringLiteral("_stage_") + id);
        const QString destDir = QDir(themesDir).absoluteFilePath(id);

        QFile::remove(tmpZip);
        QDir(stageDir).removeRecursively();

        QString err;
        auto onProg = [this, guard](qint64 got, qint64 total) {
            if (m_destroyed.load())
                return;
            const double p = (total > 0) ? qBound(0.0, static_cast<double>(got) / static_cast<double>(total), 0.95) : 0.35;
            QMetaObject::invokeMethod(qApp, [guard, p]() {
                if (!guard)
                    return;
                guard->m_downloadProgress = p;
                emit guard->progressChanged();
            }, Qt::QueuedConnection);
        };

        bool ok = storeHttpDownloadFile(downloadUrl, tmpZip, onProg, err, m_destroyed);

        if (ok && !m_destroyed.load()) {
            QMetaObject::invokeMethod(qApp, [guard, presetName]() {
                if (!guard)
                    return;
                guard->m_downloadProgress = 0.96;
                guard->m_statusMessage = QStringLiteral("Extracting %1...").arg(presetName);
                emit guard->progressChanged();
                emit guard->stateChanged();
            }, Qt::QueuedConnection);

            ok = extractZipSilentWin32(tmpZip, stageDir, err);
        }

        if (ok && !m_destroyed.load()) {
            // Locate PresetShell.qml (at root or inside single wrapper subdir)
            QString sourceRoot = stageDir;
            if (!QFileInfo::exists(QDir(sourceRoot).absoluteFilePath(QStringLiteral("PresetShell.qml")))) {
                const QFileInfoList subDirs = QDir(stageDir).entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot);
                QString found;
                for (const QFileInfo& sub : subDirs) {
                    if (QFileInfo::exists(QDir(sub.absoluteFilePath()).absoluteFilePath(QStringLiteral("PresetShell.qml")))) {
                        found = sub.absoluteFilePath();
                        break;
                    }
                }
                if (found.isEmpty()) {
                    ok = false;
                    err = QStringLiteral("Invalid preset pack: missing PresetShell.qml");
                } else {
                    sourceRoot = found;
                }
            }

            if (ok) {
                QDir(destDir).removeRecursively();
                QDir().mkpath(QDir(destDir).absolutePath());
                if (!QDir().rename(sourceRoot, destDir)) {
                    // Fallback copy if rename across subdirectories hits any lock
                    QDir().mkpath(destDir);
                    auto copyRecursive = [&](auto& self, const QString& src, const QString& dst) -> bool {
                        QDir d(src);
                        QDir().mkpath(dst);
                        for (const QFileInfo& fi : d.entryInfoList(QDir::Files | QDir::NoDotAndDotDot)) {
                            const QString dstFile = QDir(dst).absoluteFilePath(fi.fileName());
                            QFile::remove(dstFile);
                            if (!QFile::copy(fi.absoluteFilePath(), dstFile))
                                return false;
                        }
                        for (const QFileInfo& sub : d.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot)) {
                            if (!self(self, sub.absoluteFilePath(), QDir(dst).absoluteFilePath(sub.fileName())))
                                return false;
                        }
                        return true;
                    };
                    if (!copyRecursive(copyRecursive, sourceRoot, destDir)) {
                        ok = false;
                        err = QStringLiteral("Failed to move staged preset into themes folder");
                    }
                }
            }
        }

        QFile::remove(tmpZip);
        QDir(stageDir).removeRecursively();

        if (m_destroyed.load())
            return;

        QMetaObject::invokeMethod(qApp, [guard, id, presetName, ok, err]() {
            if (!guard)
                return;
            guard->m_workerBusy.store(false);
            guard->m_busyPresetId.clear();
            guard->m_downloadProgress = ok ? 1.0 : 0.0;
            if (!ok) {
                guard->m_errorMessage = err;
                guard->m_statusMessage = QStringLiteral("Install failed: %1").arg(err);
            } else {
                guard->m_errorMessage.clear();
                guard->m_statusMessage = QStringLiteral("%1 installed! Click Apply to switch.").arg(presetName);
                guard->rescanAndRebuild();
                if (guard->m_activePreset == id)
                    emit guard->activePresetChanged();
                emit guard->presetInstalled(id);
            }
            emit guard->progressChanged();
            emit guard->stateChanged();
        }, Qt::QueuedConnection);
    });
#else
    m_workerBusy.store(false);
    m_busyPresetId.clear();
    emit stateChanged();
#endif
}

bool ThemeStoreService::applyPreset(const QString& rawId)
{
    const QString id = sanitizePresetId(rawId);
    if (id.isEmpty())
        return false;

    if (id != QLatin1String("pjsk")) {
        const QString entryQml = QDir(m_themesDir).absoluteFilePath(id + QStringLiteral("/PresetShell.qml"));
        if (!QFileInfo::exists(entryQml)) {
            m_errorMessage = QStringLiteral("Preset '%1' is not installed or missing PresetShell.qml").arg(id);
            emit stateChanged();
            return false;
        }
    }

    const QString prev = m_activePreset;
    m_activePreset = id;
    if (m_settings)
        m_settings->set(QStringLiteral("theme.activePreset"), m_activePreset);

    m_errorMessage.clear();
    m_statusMessage = (id == QLatin1String("pjsk"))
        ? QStringLiteral("Switched to built-in PJSK preset")
        : QStringLiteral("Applied preset: %1").arg(id);

    if (prev != m_activePreset)
        emit activePresetChanged();
    else
        emit activePresetChanged();
    emit presetsChanged();
    emit stateChanged();
    return true;
}

bool ThemeStoreService::removePreset(const QString& rawId)
{
    const QString id = sanitizePresetId(rawId);
    if (id.isEmpty() || id == QLatin1String("pjsk"))
        return false;

    if (m_activePreset == id)
        applyPreset(QStringLiteral("pjsk"));

    const QString dirPath = QDir(m_themesDir).absoluteFilePath(id);
    const bool removed = QDir(dirPath).removeRecursively();
    if (!removed) {
        m_errorMessage = QStringLiteral("Could not remove folder %1").arg(dirPath);
        emit stateChanged();
        return false;
    }

    m_errorMessage.clear();
    m_statusMessage = QStringLiteral("Removed preset '%1'").arg(id);
    rescanAndRebuild();
    emit stateChanged();
    return true;
}

void ThemeStoreService::openThemesFolder()
{
    QDir().mkpath(m_themesDir);
    QDesktopServices::openUrl(QUrl::fromLocalFile(m_themesDir));
}

void ThemeStoreService::reportPresetLoadError(const QString& rawId, const QString& error)
{
    const QString id = sanitizePresetId(rawId);
    qWarning("ThemeStoreService: preset '%s' failed to load (%s); reverting to pjsk.",
             qPrintable(id), qPrintable(error));
    m_errorMessage = QStringLiteral("Preset '%1' failed to load: %2. Reverted to PJSK.").arg(id, error);
    m_statusMessage = m_errorMessage;
    m_activePreset = QStringLiteral("pjsk");
    if (m_settings)
        m_settings->set(QStringLiteral("theme.activePreset"), m_activePreset);
    emit activePresetChanged();
    emit presetsChanged();
    emit stateChanged();
}
