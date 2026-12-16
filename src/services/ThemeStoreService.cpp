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
        outError = QStringLiteral("URL Kho giao diện không hợp lệ");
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
        outError = QStringLiteral("Lỗi khởi tạo HTTP (%1)").arg(GetLastError());
        return false;
    }

    WinHttpSetTimeouts(out.hSession, timeoutMs, timeoutMs, timeoutMs, timeoutMs);
    DWORD redirPolicy = WINHTTP_OPTION_REDIRECT_POLICY_ALWAYS;
    WinHttpSetOption(out.hSession, WINHTTP_OPTION_REDIRECT_POLICY, &redirPolicy, sizeof(redirPolicy));

    const std::wstring hostW = url.host().toStdWString();
    out.hConnect = WinHttpConnect(out.hSession, hostW.c_str(), port, 0);
    if (!out.hConnect) {
        outError = QStringLiteral("Kết nối thất bại (%1)").arg(GetLastError());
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
        outError = QStringLiteral("Khởi tạo yêu cầu thất bại (%1)").arg(GetLastError());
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
        outError = QStringLiteral("Lỗi mạng (%1)").arg(GetLastError());
        return false;
    }

    if (!WinHttpReceiveResponse(out.hRequest, nullptr)) {
        outError = QStringLiteral("Máy chủ không phản hồi (%1)").arg(GetLastError());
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
            outError = QStringLiteral("Đã hủy");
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
            outError = QStringLiteral("Dữ liệu danh mục quá lớn");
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
        outError = QStringLiteral("Không thể ghi tệp nén preset tạm thời");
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
            outError = QStringLiteral("Đã hủy");
            return false;
        }
        const DWORD toRead = qMin<DWORD>(avail, 65536);
        QByteArray buf(static_cast<int>(toRead), Qt::Uninitialized);
        DWORD readBytes = 0;
        if (!WinHttpReadData(http.hRequest, buf.data(), toRead, &readBytes)) {
            outError = QStringLiteral("Luồng tải xuống bị gián đoạn (%1)").arg(GetLastError());
            outFile.close();
            QFile::remove(destPath);
            return false;
        }
        if (readBytes == 0)
            break;

        const qint64 written = outFile.write(buf.constData(), static_cast<qint64>(readBytes));
        if (written != static_cast<qint64>(readBytes)) {
            outError = QStringLiteral("Lỗi ghi ổ đĩa khi đang tải preset");
            outFile.close();
            QFile::remove(destPath);
            return false;
        }
        downloaded += static_cast<qint64>(readBytes);
        if (downloaded > 128 * 1024 * 1024) {
            outError = QStringLiteral("Gói preset vượt quá giới hạn an toàn 128 MB");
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

    outError = QStringLiteral("Giải nén gói giao diện thất bại (tar=%1, ps=%2)").arg(exitCode).arg(psExit);
    return false;
}
#endif

bool copyDirRecursive(const QString& srcDir, const QString& dstDir)
{
    QDir root(srcDir);
    if (!root.exists())
        return false;
    QDir().mkpath(dstDir);
    QDirIterator it(srcDir, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        const QString src = it.next();
        const QString rel = root.relativeFilePath(src);
        const QString dst = QDir(dstDir).absoluteFilePath(rel);
        QDir().mkpath(QFileInfo(dst).absolutePath());
        QFile::remove(dst);
        if (!QFile::copy(src, dst))
            return false;
    }
    return true;
}

// Atomically replaces destDir with stagedDir via a sibling backup folder so a
// locked file or partial write never leaves destDir half-deleted/corrupted.
bool replaceDirSafely(const QString& stagedDir, const QString& destDir)
{
    if (!QFileInfo::exists(QDir(stagedDir).absoluteFilePath(QStringLiteral("PresetShell.qml"))))
        return false;

    const QFileInfo destInfo(destDir);
    const QString parentDir = destInfo.absolutePath();
    QDir().mkpath(parentDir);

    const QString bakDir = QDir(parentDir).absoluteFilePath(
        QStringLiteral("_bak_") + destInfo.fileName());
    QDir(bakDir).removeRecursively();

    const bool hadDest = QFileInfo::exists(destDir);
    if (hadDest) {
        if (!QDir().rename(destDir, bakDir))
            return false;
    }

    if (QDir().rename(stagedDir, destDir)) {
        if (hadDest)
            QDir(bakDir).removeRecursively();
        return true;
    }

    // Fallback copy across directories, restoring backup on failure.
    QDir(destDir).removeRecursively();
    if (copyDirRecursive(stagedDir, destDir)) {
        if (hadDest)
            QDir(bakDir).removeRecursively();
        return true;
    }

    QDir(destDir).removeRecursively();
    if (hadDest)
        QDir().rename(bakDir, destDir);
    return false;
}

} // namespace

ThemeStoreService::ThemeStoreService(SettingsStore* settings, QObject* parent)
    : QObject(parent)
    , m_settings(settings)
{
    const QString genericData = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const QString baseDir = genericData.isEmpty() ? QCoreApplication::applicationDirPath() : genericData;
    m_themesDir = QDir(baseDir).absoluteFilePath(QStringLiteral("SekaiDesk/themes"));
    QDir().mkpath(m_themesDir);
    applyPendingUpdates();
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
        ? QStringLiteral("Đang dùng PJSK mặc định")
        : QStringLiteral("Preset đang dùng: %1").arg(m_activePreset);

    // Background catalog check so a bundled preset can self-update to the
    // latest pack from the registry without the user opening the store.
    if (QFileInfo::exists(QDir(m_themesDir).absoluteFilePath(QStringLiteral("material-you/PresetShell.qml"))))
        startRefreshCatalog(true);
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
    out.insert(QStringLiteral("author"), QStringLiteral("Cộng đồng"));
    out.insert(QStringLiteral("version"), QStringLiteral("1.0.0"));
    out.insert(QStringLiteral("installedVersion"), QStringLiteral("1.0.0"));
    out.insert(QStringLiteral("description"), QStringLiteral("Gói preset cài đặt cục bộ."));
    out.insert(QStringLiteral("tags"), QStringList{QStringLiteral("Cục bộ")});
    out.insert(QStringLiteral("accent"), QStringLiteral("#04FEEE"));
    out.insert(QStringLiteral("previewColorA"), QStringLiteral("#04FEEE"));
    out.insert(QStringLiteral("previewColorB"), QStringLiteral("#1E293B"));
    out.insert(QStringLiteral("license"), QStringLiteral("Tùy chỉnh"));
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

void ThemeStoreService::applyPendingUpdates()
{
    QDir root(m_themesDir);
    const QFileInfoList dirs = root.entryInfoList(QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QFileInfo& fi : dirs) {
        const QString name = fi.fileName();
        if (!name.startsWith(QLatin1String("_pending_")))
            continue;
        const QString id = sanitizePresetId(name.mid(9));
        const QString pendingDir = fi.absoluteFilePath();
        if (id.isEmpty() || id == QLatin1String("pjsk")
            || !QFileInfo::exists(QDir(pendingDir).absoluteFilePath(QStringLiteral("PresetShell.qml")))) {
            QDir(pendingDir).removeRecursively();
            continue;
        }
        const QString destDir = QDir(m_themesDir).absoluteFilePath(id);
        const bool ok = replaceDirSafely(pendingDir, destDir);
        QDir(pendingDir).removeRecursively();
        qInfo("ThemeStoreService: %s staged update for %s", ok ? "applied" : "FAILED applying", qPrintable(id));
    }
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
        if (QFileInfo::exists(destEntry)) {
            const QString installedVer = scanLocalPreset(destDir, id)
                                             .value(QStringLiteral("installedVersion")).toString();
            if (!isVersionNewer(bundledVer, installedVer))
                continue;
        }

        const QString seedDir = QDir(m_themesDir).absoluteFilePath(QStringLiteral("_seed_") + id);
        QDir(seedDir).removeRecursively();
        bool ok = copyDirRecursive(fi.absoluteFilePath(), seedDir);
        if (ok)
            ok = replaceDirSafely(seedDir, destDir);
        QDir(seedDir).removeRecursively();

        qInfo("ThemeStoreService: %s bundled preset %s v%s -> %s",
              ok ? "seeded" : "FAILED seeding", qPrintable(id),
              qPrintable(bundledVer), qPrintable(destDir));
    }
}

void ThemeStoreService::maybeAutoUpdatePresets()
{
    // Called on the GUI thread after a successful registry sync. Downloads
    // the first installed preset that has a newer registry version; updates to
    // the active preset are staged to _pending_<id> and swapped on next launch
    // so live QML/DirectWrite font handles are never disrupted mid-session.
    if (m_autoUpdateAttempted || m_workerBusy.load())
        return;
    m_autoUpdateAttempted = true;
    for (const QVariant& itemVar : m_presets) {
        const QVariantMap item = itemVar.toMap();
        if (item.value(QStringLiteral("installed")).toBool()
            && item.value(QStringLiteral("updateAvailable")).toBool()) {
            const QString id = item.value(QStringLiteral("id")).toString();
            qInfo("ThemeStoreService: auto-update available for %s, downloading", qPrintable(id));
            startInstallPreset(id, true);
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
                QStringLiteral("Giao diện desktop pop-comic tích hợp sẵn với thanh trên động, Dock phím bấm, Bảng điều khiển nhanh dạng điện thoại 2.5D & nhãn dán."));
    pjsk.insert(QStringLiteral("tags"), QStringList{QStringLiteral("Tích hợp sẵn"), QStringLiteral("Pop-Comic"), QStringLiteral("Mặc định")});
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
    startRefreshCatalog(false);
}

void ThemeStoreService::startRefreshCatalog(bool silent)
{
    if (m_workerBusy.load())
        return;
    joinWorkerIfFinished();

    m_workerBusy.store(true);
    m_refreshing = true;
    if (!silent) {
        m_errorMessage.clear();
        m_statusMessage = QStringLiteral("Đang tải danh mục giao diện...");
    }
    emit stateChanged();

#ifdef Q_OS_WIN
    const QString url = m_registryUrl;
    QPointer<ThemeStoreService> guard(this);
    m_worker = std::thread([this, guard, url, silent]() {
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
                err = QStringLiteral("Định dạng registry.json không hợp lệ");
            }
        }

        QMetaObject::invokeMethod(qApp, [guard, parsed, err, silent]() {
            if (!guard)
                return;
            guard->m_workerBusy.store(false);
            guard->m_refreshing = false;
            if (!err.isEmpty()) {
                if (!silent) {
                    guard->m_errorMessage = err;
                    guard->m_statusMessage = QStringLiteral("Ngoại tuyến / không tải được danh mục (%1)").arg(err);
                }
            } else {
                guard->m_remoteCatalog = parsed;
                guard->m_errorMessage.clear();
                guard->m_statusMessage = QStringLiteral("Đã đồng bộ kho · %1 preset có thể tải").arg(parsed.size());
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
    startInstallPreset(rawId, false);
}

void ThemeStoreService::startInstallPreset(const QString& rawId, bool silent)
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
        if (!silent) {
            m_errorMessage = QStringLiteral("Không có URL tải xuống cho '%1'").arg(presetName);
            emit stateChanged();
        }
        return;
    }

    const bool stageForNextLaunch = (m_activePreset == id);

    m_workerBusy.store(true);
    m_busyPresetId = id;
    m_downloadProgress = 0.0;
    if (!silent) {
        m_errorMessage.clear();
        m_statusMessage = QStringLiteral("Đang tải xuống %1...").arg(presetName);
    }
    emit stateChanged();
    emit progressChanged();

#ifdef Q_OS_WIN
    const QString themesDir = m_themesDir;
    QPointer<ThemeStoreService> guard(this);
    m_worker = std::thread([this, guard, id, presetName, downloadUrl, themesDir, stageForNextLaunch, silent]() {
        const QString tmpZip = QDir(themesDir).absoluteFilePath(QStringLiteral("_tmp_") + id + QStringLiteral(".zip"));
        const QString stageDir = QDir(themesDir).absoluteFilePath(QStringLiteral("_stage_") + id);
        const QString pendingDir = QDir(themesDir).absoluteFilePath(QStringLiteral("_pending_") + id);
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
            QMetaObject::invokeMethod(qApp, [guard, presetName, silent]() {
                if (!guard)
                    return;
                guard->m_downloadProgress = 0.96;
                if (!silent)
                    guard->m_statusMessage = QStringLiteral("Đang giải nén %1...").arg(presetName);
                emit guard->progressChanged();
                emit guard->stateChanged();
            }, Qt::QueuedConnection);

            ok = extractZipSilentWin32(tmpZip, stageDir, err);
        }

        bool stagedOnly = false;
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
                    err = QStringLiteral("Gói preset không hợp lệ: thiếu PresetShell.qml");
                } else {
                    sourceRoot = found;
                }
            }

            if (ok) {
                if (stageForNextLaunch) {
                    // Active theme fonts/QML may be locked on Windows; stage cleanly for next launch.
                    QDir(pendingDir).removeRecursively();
                    if (QDir().rename(sourceRoot, pendingDir) || copyDirRecursive(sourceRoot, pendingDir)) {
                        stagedOnly = true;
                    } else {
                        ok = false;
                        err = QStringLiteral("Không thể chuẩn bị bản cập nhật preset chờ áp dụng");
                    }
                } else if (!replaceDirSafely(sourceRoot, destDir)) {
                    ok = false;
                    err = QStringLiteral("Không thể chuyển preset vào thư mục giao diện");
                }
            }
        }

        QFile::remove(tmpZip);
        QDir(stageDir).removeRecursively();

        if (m_destroyed.load())
            return;

        QMetaObject::invokeMethod(qApp, [guard, id, presetName, ok, err, stagedOnly, silent]() {
            if (!guard)
                return;
            guard->m_workerBusy.store(false);
            guard->m_busyPresetId.clear();
            guard->m_downloadProgress = ok ? 1.0 : 0.0;
            if (!ok) {
                if (!silent) {
                    guard->m_errorMessage = err;
                    guard->m_statusMessage = QStringLiteral("Cài đặt thất bại: %1").arg(err);
                }
            } else if (stagedOnly) {
                if (!silent)
                    guard->m_errorMessage.clear();
                guard->m_statusMessage = QStringLiteral("Bản cập nhật %1 đã sẵn sàng — khởi động lại SekaiDesk để áp dụng.").arg(presetName);
                emit guard->presetInstalled(id);
            } else {
                guard->m_errorMessage.clear();
                guard->m_statusMessage = QStringLiteral("Đã cài %1! Nhấn Áp dụng để chuyển giao diện.").arg(presetName);
                guard->rescanAndRebuild();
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
            m_errorMessage = QStringLiteral("Preset '%1' chưa được cài đặt hoặc thiếu PresetShell.qml").arg(id);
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
        ? QStringLiteral("Đã chuyển sang preset PJSK mặc định")
        : QStringLiteral("Đã áp dụng preset: %1").arg(id);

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
        m_errorMessage = QStringLiteral("Không thể xóa thư mục %1").arg(dirPath);
        emit stateChanged();
        return false;
    }

    m_errorMessage.clear();
    m_statusMessage = QStringLiteral("Đã gỡ preset '%1'").arg(id);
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
    m_errorMessage = QStringLiteral("Không thể tải preset '%1': %2. Đã hoàn nguyên về PJSK.").arg(id, error);
    m_statusMessage = m_errorMessage;
    m_activePreset = QStringLiteral("pjsk");
    if (m_settings)
        m_settings->set(QStringLiteral("theme.activePreset"), m_activePreset);
    emit activePresetChanged();
    emit presetsChanged();
    emit stateChanged();
}
