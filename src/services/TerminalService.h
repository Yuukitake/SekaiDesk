#pragma once
// TerminalService — Bundled portable Alacritty launcher + live theme color
// sync for both Alacritty (TOML hot-reload) and Windows Terminal (settings.json).

#include <QColor>
#include <QImage>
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
    Q_PROPERTY(bool borderless READ borderless WRITE setBorderless NOTIFY prefsChanged)
    Q_PROPERTY(bool linuxStyle READ linuxStyle WRITE setLinuxStyle NOTIFY prefsChanged)
    Q_PROPERTY(QString lastSyncedHex READ lastSyncedHex NOTIFY syncedChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY stateChanged)

public:
    explicit TerminalService(SettingsStore* settings, QObject* parent = nullptr);

    bool hasBundledAlacritty() const { return m_hasBundledAlacritty; }
    bool hasWindowsTerminal() const { return m_hasWindowsTerminal; }
    QString preferredTerminal() const { return m_preferredTerminal; }
    bool syncColorsEnabled() const { return m_syncColorsEnabled; }
    bool syncWindowsTerminal() const { return m_syncWindowsTerminal; }
    bool borderless() const { return m_borderless; }
    bool linuxStyle() const { return m_linuxStyle; }
    QString lastSyncedHex() const { return m_lastSyncedHex; }
    QString statusText() const { return m_statusText; }

    Q_INVOKABLE void refreshEnvironment();
    Q_INVOKABLE void launchTerminal(const QString& overrideApp = QString());
    Q_INVOKABLE void launchTerminalInDir(const QString& dirPath, const QString& overrideApp = QString());
    Q_INVOKABLE void syncPalette(const QString& accentHex, bool darkMode = true);
    Q_INVOKABLE void setPreferredTerminal(const QString& app);
    Q_INVOKABLE void setSyncColorsEnabled(bool on);
    Q_INVOKABLE void setSyncWindowsTerminal(bool on);
    Q_INVOKABLE void setBorderless(bool on);
    Q_INVOKABLE void setLinuxStyle(bool on);
    Q_INVOKABLE void openConfigFolder();

    static QImage renderTerminalIcon(int size, const QColor& accent = QColor(0x7A, 0xE0, 0xB8));

signals:
    void stateChanged();
    void prefsChanged();
    void syncedChanged();

private:
    QString terminalConfigDir() const;
    QString alacrittyExePath() const;
    QString alacrittyTomlPath() const;
    QString alacrittyLinuxTomlPath() const;
    QString alacrittyColorsTomlPath() const;
    QString shellInitScriptPath() const;
    QString windowsTerminalExePath() const;
    QString windowsTerminalSettingsPath() const;
    QString preferredShellProgram() const;
    QString preferredFontFamily() const;

    void ensureAlacrittyConfig();
    void writeAlacrittyLinuxConfig();
    void ensureShellInitScript();
    void writeAlacrittyColors(const QString& accentHex, bool darkMode);
    void applyLaunchedTerminalStyling(qint64 pid);
    void syncWindowsTerminalScheme(const QString& accentHex, bool darkMode);
    void restoreWindowsTerminalScheme();
    void updateStatusText();

    SettingsStore* m_settings = nullptr;
    bool m_hasBundledAlacritty = false;
    bool m_hasWindowsTerminal = false;
    QString m_preferredTerminal;
    bool m_syncColorsEnabled = true;
    bool m_syncWindowsTerminal = true;
    bool m_borderless = false;
    bool m_linuxStyle = true;
    QString m_lastSyncedHex = QStringLiteral("#7AE0B8");
    bool m_lastDarkMode = true;
    QString m_statusText;
};
