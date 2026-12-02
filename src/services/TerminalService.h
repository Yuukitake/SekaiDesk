#pragma once
// TerminalService — Bundled portable Alacritty launcher + live theme color
// sync for both Alacritty (TOML hot-reload) and Windows Terminal (settings.json).

#include <QObject>
#include <QString>

class SettingsStore;

class TerminalService : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool hasBundledAlacritty READ hasBundledAlacritty NOTIFY stateChanged)
    Q_PROPERTY(bool hasWindowsTerminal READ hasWindowsTerminal NOTIFY stateChanged)
    Q_PROPERTY(QString preferredTerminal READ preferredTerminal WRITE setPreferredTerminal NOTIFY prefsChanged)
    Q_PROPERTY(bool syncColorsEnabled READ syncColorsEnabled WRITE setSyncColorsEnabled NOTIFY prefsChanged)
    Q_PROPERTY(bool syncWindowsTerminal READ syncWindowsTerminal WRITE setSyncWindowsTerminal NOTIFY prefsChanged)
    Q_PROPERTY(QString lastSyncedHex READ lastSyncedHex NOTIFY syncedChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)

public:
    explicit TerminalService(SettingsStore* settings, QObject* parent = nullptr);

    bool hasBundledAlacritty() const { return m_hasBundledAlacritty; }
    bool hasWindowsTerminal() const { return m_hasWindowsTerminal; }
    QString preferredTerminal() const { return m_preferredTerminal; }
    bool syncColorsEnabled() const { return m_syncColorsEnabled; }
    bool syncWindowsTerminal() const { return m_syncWindowsTerminal; }
    QString lastSyncedHex() const { return m_lastSyncedHex; }
    QString statusText() const { return m_statusText; }

    Q_INVOKABLE void refreshEnvironment();
    Q_INVOKABLE void launchTerminal(const QString& overrideApp = QString());
    Q_INVOKABLE void syncPalette(const QString& accentHex, bool darkMode = true);
    Q_INVOKABLE void setPreferredTerminal(const QString& app);
    Q_INVOKABLE void setSyncColorsEnabled(bool on);
    Q_INVOKABLE void setSyncWindowsTerminal(bool on);
    Q_INVOKABLE void openConfigFolder();

signals:
    void stateChanged();
    void prefsChanged();
    void syncedChanged();

private:
    QString terminalConfigDir() const;
    QString alacrittyExePath() const;
    QString alacrittyTomlPath() const;
    QString alacrittyColorsTomlPath() const;
    QString windowsTerminalExePath() const;
    QString windowsTerminalSettingsPath() const;
    QString preferredShellProgram() const;
    QString preferredFontFamily() const;

    void ensureAlacrittyConfig();
    void writeAlacrittyColors(const QString& accentHex, bool darkMode);
    void syncWindowsTerminalScheme(const QString& accentHex, bool darkMode);
    void restoreWindowsTerminalScheme();
    void updateStatusText();

    SettingsStore* m_settings = nullptr;
    bool m_hasBundledAlacritty = false;
    bool m_hasWindowsTerminal = false;
    QString m_preferredTerminal;
    bool m_syncColorsEnabled = true;
    bool m_syncWindowsTerminal = true;
    QString m_lastSyncedHex = QStringLiteral("#7AE0B8");
    bool m_lastDarkMode = true;
    QString m_statusText;
};
