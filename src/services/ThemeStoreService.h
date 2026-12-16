#pragma once

#include <QObject>
#include <QString>
#include <QVariantList>
#include <atomic>
#include <thread>

class SettingsStore;

// ===========================================================================
// ThemeStoreService — Dynamic UI Preset Engine & Theme Store
//
// Manages built-in ("pjsk") and downloadable external UI presets stored in
// %LOCALAPPDATA%/SekaiDesk/themes/<id>/. Fetches remote registry.json and
// downloads preset archives via native WinHTTP (zero OpenSSL dependency),
// extracts safely to staging dirs via Windows tar.exe, and exposes live QML
// hot-swap URLs with automatic safe fallback to "pjsk" on load error.
// ===========================================================================

class ThemeStoreService : public QObject
{
    Q_OBJECT

    Q_PROPERTY(QString activePreset READ activePreset NOTIFY activePresetChanged)
    Q_PROPERTY(QString activePresetQmlUrl READ activePresetQmlUrl NOTIFY activePresetChanged)
    Q_PROPERTY(QString activePresetDirUrl READ activePresetDirUrl NOTIFY activePresetChanged)
    Q_PROPERTY(QVariantList presets READ presets NOTIFY presetsChanged)
    Q_PROPERTY(bool refreshing READ refreshing NOTIFY stateChanged)
    Q_PROPERTY(QString busyPresetId READ busyPresetId NOTIFY stateChanged)
    Q_PROPERTY(double downloadProgress READ downloadProgress NOTIFY progressChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY stateChanged)
    Q_PROPERTY(QString errorMessage READ errorMessage NOTIFY stateChanged)
    Q_PROPERTY(QString themesDir READ themesDir CONSTANT)

public:
    explicit ThemeStoreService(SettingsStore* settings, QObject* parent = nullptr);
    ~ThemeStoreService() override;

    QString activePreset() const { return m_activePreset; }
    QString activePresetQmlUrl() const;
    QString activePresetDirUrl() const;
    QVariantList presets() const { return m_presets; }
    bool refreshing() const { return m_refreshing; }
    QString busyPresetId() const { return m_busyPresetId; }
    double downloadProgress() const { return m_downloadProgress; }
    QString statusMessage() const { return m_statusMessage; }
    QString errorMessage() const { return m_errorMessage; }
    QString themesDir() const { return m_themesDir; }

    Q_INVOKABLE void refreshCatalog();
    Q_INVOKABLE void installPreset(const QString& id);
    Q_INVOKABLE bool applyPreset(const QString& id);
    Q_INVOKABLE bool removePreset(const QString& id);
    Q_INVOKABLE void openThemesFolder();
    Q_INVOKABLE void reportPresetLoadError(const QString& id, const QString& error);

signals:
    void activePresetChanged();
    void presetsChanged();
    void stateChanged();
    void progressChanged();
    void presetInstalled(const QString& id);

private:
    void joinWorkerIfFinished();
    void applyPendingUpdates();
    void seedBundledPresets();
    void maybeAutoUpdatePresets();
    void startRefreshCatalog(bool silent);
    void startInstallPreset(const QString& rawId, bool silent);
    void rescanAndRebuild();
    QVariantMap scanLocalPreset(const QString& dirPath, const QString& folderId) const;
    static QString sanitizePresetId(const QString& id);

    SettingsStore* m_settings = nullptr;
    QString m_themesDir;
    QString m_registryUrl;
    QString m_activePreset = QStringLiteral("pjsk");

    QVariantList m_remoteCatalog;
    QVariantList m_presets;

    bool m_refreshing = false;
    bool m_autoUpdateAttempted = false;
    QString m_busyPresetId;
    double m_downloadProgress = 0.0;
    QString m_statusMessage = QStringLiteral("Đang dùng PJSK mặc định · Sẵn sàng");
    QString m_errorMessage;

    std::atomic<bool> m_workerBusy{false};
    std::atomic<bool> m_destroyed{false};
    std::thread m_worker;
};
