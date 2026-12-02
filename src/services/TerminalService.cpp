#include "TerminalService.h"
#include "core/SettingsStore.h"

#include <QColor>
#include <QCoreApplication>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>

#include <algorithm>
#include <cmath>

namespace {

QString toHex6(const QColor& c)
{
    if (!c.isValid())
        return QStringLiteral("#7AE0B8");
    return c.name(QColor::HexRgb).toUpper();
}

// Blend base ANSI hue slightly toward the wallpaper accent hue while preserving
// clear color identity so git diffs and logs remain readable.
QColor harmonizeAnsi(double baseHueDeg, double sat, double light, double accentHueDeg, double pullStrength = 0.14)
{
    double diff = accentHueDeg - baseHueDeg;
    while (diff > 180.0) diff -= 360.0;
    while (diff < -180.0) diff += 360.0;
    double h = baseHueDeg + diff * pullStrength;
    while (h < 0.0) h += 360.0;
    while (h >= 360.0) h -= 360.0;
    QColor out;
    out.setHslF(static_cast<float>(h / 360.0),
                static_cast<float>(std::clamp(sat, 0.0, 1.0)),
                static_cast<float>(std::clamp(light, 0.0, 1.0)),
                1.0f);
    return out;
}

struct TermPalette {
    QColor bg;
    QColor fg;
    QColor cursor;
    QColor cursorText;
    QColor selectionBg;
    QColor selectionFg;
    QColor black;
    QColor red;
    QColor green;
    QColor yellow;
    QColor blue;
    QColor magenta;
    QColor cyan;
    QColor white;
    QColor brightBlack;
    QColor brightRed;
    QColor brightGreen;
    QColor brightYellow;
    QColor brightBlue;
    QColor brightMagenta;
    QColor brightCyan;
    QColor brightWhite;
};

TermPalette buildPalette(const QString& accentHex, bool darkMode)
{
    Q_UNUSED(darkMode);
    QColor seed(accentHex);
    if (!seed.isValid())
        seed = QColor(QStringLiteral("#7AE0B8"));

    float hF = seed.hslHueF();
    float sF = seed.hslSaturationF();
    const bool neutral = (hF < 0.0f || sF < 0.06f);
    const double hue = neutral ? 0.43 : static_cast<double>(hF);
    const double hueDeg = hue * 360.0;
    const double sat = neutral ? 0.05 : std::clamp(static_cast<double>(sF), 0.25, 0.72);

    TermPalette p;
    // Always keep a readable tinted dark terminal canvas with Material 3 accent highlight
    p.bg.setHslF(static_cast<float>(hue), static_cast<float>(sat * 0.26), 0.085f, 1.0f);
    p.fg.setHslF(static_cast<float>(hue), static_cast<float>(neutral ? 0.04 : 0.14), 0.92f, 1.0f);

    p.cursor.setHslF(static_cast<float>(hue), static_cast<float>(neutral ? 0.10 : std::min(0.80, sat * 1.15)), 0.76f, 1.0f);
    p.cursorText = p.bg;
    p.selectionBg.setHslF(static_cast<float>(hue), static_cast<float>(sat * 0.42), 0.24f, 1.0f);
    p.selectionFg = p.fg;

    p.black.setHslF(static_cast<float>(hue), static_cast<float>(sat * 0.22), 0.16f, 1.0f);
    p.brightBlack.setHslF(static_cast<float>(hue), static_cast<float>(sat * 0.16), 0.42f, 1.0f);
    p.white.setHslF(static_cast<float>(hue), static_cast<float>(neutral ? 0.04 : 0.12), 0.80f, 1.0f);
    p.brightWhite.setHslF(static_cast<float>(hue), static_cast<float>(neutral ? 0.03 : 0.08), 0.96f, 1.0f);

    const double pull = neutral ? 0.0 : 0.12;
    p.red          = harmonizeAnsi(352.0, 0.78, 0.68, hueDeg, pull);
    p.brightRed    = harmonizeAnsi(352.0, 0.84, 0.77, hueDeg, pull);
    p.green        = harmonizeAnsi(136.0, 0.56, 0.65, hueDeg, pull);
    p.brightGreen  = harmonizeAnsi(136.0, 0.64, 0.75, hueDeg, pull);
    p.yellow       = harmonizeAnsi( 40.0, 0.76, 0.68, hueDeg, pull);
    p.brightYellow = harmonizeAnsi( 42.0, 0.82, 0.78, hueDeg, pull);
    p.blue         = harmonizeAnsi(216.0, 0.78, 0.69, hueDeg, pull);
    p.brightBlue   = harmonizeAnsi(216.0, 0.84, 0.79, hueDeg, pull);
    p.magenta      = harmonizeAnsi(286.0, 0.70, 0.72, hueDeg, pull);
    p.brightMagenta= harmonizeAnsi(286.0, 0.78, 0.81, hueDeg, pull);
    p.cyan         = harmonizeAnsi(184.0, 0.66, 0.65, hueDeg, pull);
    p.brightCyan   = harmonizeAnsi(184.0, 0.74, 0.76, hueDeg, pull);
    return p;
}

// Strip // line comments, /* block comments */, and trailing commas from JSONC
// while preserving string literals untouched.
QByteArray cleanJsonc(const QByteArray& raw)
{
    QByteArray noComments;
    noComments.reserve(raw.size());
    bool inStr = false;
    bool escaped = false;
    const int n = raw.size();
    for (int i = 0; i < n; ++i) {
        const char ch = raw.at(i);
        const char next = (i + 1 < n) ? raw.at(i + 1) : '\0';
        if (inStr) {
            noComments.append(ch);
            if (escaped) {
                escaped = false;
            } else if (ch == '\\') {
                escaped = true;
            } else if (ch == '"') {
                inStr = false;
            }
            continue;
        }
        if (ch == '"') {
            inStr = true;
            noComments.append(ch);
            continue;
        }
        if (ch == '/' && next == '/') {
            i += 2;
            while (i < n && raw.at(i) != '\n')
                ++i;
            if (i < n)
                noComments.append('\n');
            continue;
        }
        if (ch == '/' && next == '*') {
            i += 2;
            while (i + 1 < n && !(raw.at(i) == '*' && raw.at(i + 1) == '/'))
                ++i;
            ++i;
            continue;
        }
        noComments.append(ch);
    }

    QByteArray clean;
    clean.reserve(noComments.size());
    inStr = false;
    escaped = false;
    const int m = noComments.size();
    for (int i = 0; i < m; ++i) {
        const char ch = noComments.at(i);
        if (inStr) {
            clean.append(ch);
            if (escaped) {
                escaped = false;
            } else if (ch == '\\') {
                escaped = true;
            } else if (ch == '"') {
                inStr = false;
            }
            continue;
        }
        if (ch == '"') {
            inStr = true;
            clean.append(ch);
            continue;
        }
        if (ch == ',') {
            int j = i + 1;
            while (j < m && (noComments.at(j) == ' ' || noComments.at(j) == '\t'
                             || noComments.at(j) == '\r' || noComments.at(j) == '\n')) {
                ++j;
            }
            if (j < m && (noComments.at(j) == '}' || noComments.at(j) == ']'))
                continue;
        }
        clean.append(ch);
    }
    return clean;
}

} // namespace

TerminalService::TerminalService(SettingsStore* settings, QObject* parent)
    : QObject(parent)
    , m_settings(settings)
{
    refreshEnvironment();

    const QString savedPref = m_settings
        ? m_settings->stringValue(QStringLiteral("terminal.preferred"), QString())
        : QString();
    if (savedPref == QLatin1String("alacritty") || savedPref == QLatin1String("wt"))
        m_preferredTerminal = savedPref;
    else
        m_preferredTerminal = m_hasBundledAlacritty ? QStringLiteral("alacritty") : QStringLiteral("wt");

    m_syncColorsEnabled = m_settings
        ? m_settings->boolValue(QStringLiteral("terminal.syncColors"), true)
        : true;
    m_syncWindowsTerminal = m_settings
        ? m_settings->boolValue(QStringLiteral("terminal.syncWindowsTerminal"), true)
        : true;

    updateStatusText();
}

QString TerminalService::terminalConfigDir() const
{
    const QString base = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    const QString root = base.isEmpty() ? QCoreApplication::applicationDirPath() : base;
    return QDir(root).absoluteFilePath(QStringLiteral("SekaiDesk/terminal"));
}

QString TerminalService::alacrittyExePath() const
{
    return QDir(QCoreApplication::applicationDirPath())
        .absoluteFilePath(QStringLiteral("tools/alacritty/alacritty.exe"));
}

QString TerminalService::alacrittyTomlPath() const
{
    return QDir(terminalConfigDir()).absoluteFilePath(QStringLiteral("alacritty.toml"));
}

QString TerminalService::alacrittyColorsTomlPath() const
{
    return QDir(terminalConfigDir()).absoluteFilePath(QStringLiteral("sekaidesk-colors.toml"));
}

QString TerminalService::windowsTerminalExePath() const
{
    const QString inPath = QStandardPaths::findExecutable(QStringLiteral("wt"));
    if (!inPath.isEmpty())
        return inPath;
    const QString local = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    if (!local.isEmpty()) {
        const QString alias = QDir(local).absoluteFilePath(QStringLiteral("Microsoft/WindowsApps/wt.exe"));
        if (QFileInfo::exists(alias))
            return alias;
    }
    return QString();
}

QString TerminalService::windowsTerminalSettingsPath() const
{
    const QString local = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    if (local.isEmpty())
        return QString();
    const QStringList candidates = {
        QDir(local).absoluteFilePath(QStringLiteral("Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json")),
        QDir(local).absoluteFilePath(QStringLiteral("Packages/Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe/LocalState/settings.json")),
        QDir(local).absoluteFilePath(QStringLiteral("Microsoft/Windows Terminal/settings.json"))
    };
    for (const QString& path : candidates) {
        if (QFileInfo::exists(path))
            return path;
    }
    return QString();
}

QString TerminalService::preferredShellProgram() const
{
    if (!QStandardPaths::findExecutable(QStringLiteral("pwsh")).isEmpty())
        return QStringLiteral("pwsh.exe");
    return QStringLiteral("powershell.exe");
}

QString TerminalService::preferredFontFamily() const
{
    const QStringList families = QFontDatabase::families();
    const QStringList preferred = {
        QStringLiteral("Cascadia Code"),
        QStringLiteral("Cascadia Mono"),
        QStringLiteral("JetBrains Mono"),
        QStringLiteral("CaskaydiaCove Nerd Font"),
        QStringLiteral("Consolas")
    };
    for (const QString& cand : preferred) {
        if (families.contains(cand, Qt::CaseInsensitive))
            return cand;
    }
    return QStringLiteral("Consolas");
}

void TerminalService::refreshEnvironment()
{
    const bool prevAla = m_hasBundledAlacritty;
    const bool prevWt = m_hasWindowsTerminal;
    m_hasBundledAlacritty = QFileInfo::exists(alacrittyExePath());
    m_hasWindowsTerminal = !windowsTerminalExePath().isEmpty() || !windowsTerminalSettingsPath().isEmpty();
    updateStatusText();
    if (prevAla != m_hasBundledAlacritty || prevWt != m_hasWindowsTerminal)
        emit stateChanged();
}

void TerminalService::updateStatusText()
{
    QStringList parts;
    parts << (m_hasBundledAlacritty ? QStringLiteral("Alacritty bundled") : QStringLiteral("Alacritty missing"));
    if (m_hasWindowsTerminal)
        parts << QStringLiteral("WT ready");
    if (m_syncColorsEnabled)
        parts << QStringLiteral("Sync %1").arg(m_lastSyncedHex);
    else
        parts << QStringLiteral("Color sync off");
    const QString next = parts.join(QStringLiteral(" · "));
    if (m_statusText != next) {
        m_statusText = next;
        emit stateChanged();
    }
}

void TerminalService::ensureAlacrittyConfig()
{
    const QString cfgDir = terminalConfigDir();
    QDir().mkpath(cfgDir);

    if (!QFileInfo::exists(alacrittyColorsTomlPath()))
        writeAlacrittyColors(m_lastSyncedHex, m_lastDarkMode);

    const QString mainCfg = alacrittyTomlPath();
    if (QFileInfo::exists(mainCfg))
        return;

    QString importPath = alacrittyColorsTomlPath();
    importPath.replace(QLatin1Char('\\'), QLatin1Char('/'));

    const QString shell = preferredShellProgram();
    const QString fontFam = preferredFontFamily();

    QString toml;
    toml += QStringLiteral("# SekaiDesk Portable Alacritty Configuration\n");
    toml += QStringLiteral("# Edit freely — live colors stay imported from sekaidesk-colors.toml\n\n");
    toml += QStringLiteral("[general]\n");
    toml += QStringLiteral("live_config_reload = true\n");
    toml += QStringLiteral("import = [\"%1\"]\n\n").arg(importPath);
    toml += QStringLiteral("[window]\n");
    toml += QStringLiteral("opacity = 0.90\n");
    toml += QStringLiteral("blur = true\n");
    toml += QStringLiteral("padding = { x = 12, y = 10 }\n");
    toml += QStringLiteral("title = \"SekaiDesk Terminal\"\n");
    toml += QStringLiteral("dynamic_title = true\n\n");
    toml += QStringLiteral("[font]\n");
    toml += QStringLiteral("size = 10.5\n\n");
    toml += QStringLiteral("[font.normal]\n");
    toml += QStringLiteral("family = \"%1\"\n\n").arg(fontFam);
    toml += QStringLiteral("[scrolling]\n");
    toml += QStringLiteral("history = 10000\n\n");
    toml += QStringLiteral("[cursor]\n");
    toml += QStringLiteral("style = { shape = \"Beam\", blinking = \"On\" }\n\n");
    toml += QStringLiteral("[terminal.shell]\n");
    toml += QStringLiteral("program = \"%1\"\n").arg(shell);
    toml += QStringLiteral("args = [\"-NoLogo\"]\n");

    QFile f(mainCfg);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
        f.write(toml.toUtf8());
}

void TerminalService::writeAlacrittyColors(const QString& accentHex, bool darkMode)
{
    QDir().mkpath(terminalConfigDir());
    const TermPalette p = buildPalette(accentHex, darkMode);

    QString toml;
    toml += QStringLiteral("# Auto-generated by SekaiDesk · Do not edit manually\n");
    toml += QStringLiteral("# Seed accent: %1\n\n").arg(accentHex);
    toml += QStringLiteral("[colors.primary]\n");
    toml += QStringLiteral("background = \"%1\"\n").arg(toHex6(p.bg));
    toml += QStringLiteral("foreground = \"%1\"\n\n").arg(toHex6(p.fg));
    toml += QStringLiteral("[colors.cursor]\n");
    toml += QStringLiteral("cursor = \"%1\"\n").arg(toHex6(p.cursor));
    toml += QStringLiteral("text = \"%1\"\n\n").arg(toHex6(p.cursorText));
    toml += QStringLiteral("[colors.selection]\n");
    toml += QStringLiteral("background = \"%1\"\n").arg(toHex6(p.selectionBg));
    toml += QStringLiteral("text = \"%1\"\n\n").arg(toHex6(p.selectionFg));
    toml += QStringLiteral("[colors.normal]\n");
    toml += QStringLiteral("black = \"%1\"\n").arg(toHex6(p.black));
    toml += QStringLiteral("red = \"%1\"\n").arg(toHex6(p.red));
    toml += QStringLiteral("green = \"%1\"\n").arg(toHex6(p.green));
    toml += QStringLiteral("yellow = \"%1\"\n").arg(toHex6(p.yellow));
    toml += QStringLiteral("blue = \"%1\"\n").arg(toHex6(p.blue));
    toml += QStringLiteral("magenta = \"%1\"\n").arg(toHex6(p.magenta));
    toml += QStringLiteral("cyan = \"%1\"\n").arg(toHex6(p.cyan));
    toml += QStringLiteral("white = \"%1\"\n\n").arg(toHex6(p.white));
    toml += QStringLiteral("[colors.bright]\n");
    toml += QStringLiteral("black = \"%1\"\n").arg(toHex6(p.brightBlack));
    toml += QStringLiteral("red = \"%1\"\n").arg(toHex6(p.brightRed));
    toml += QStringLiteral("green = \"%1\"\n").arg(toHex6(p.brightGreen));
    toml += QStringLiteral("yellow = \"%1\"\n").arg(toHex6(p.brightYellow));
    toml += QStringLiteral("blue = \"%1\"\n").arg(toHex6(p.brightBlue));
    toml += QStringLiteral("magenta = \"%1\"\n").arg(toHex6(p.brightMagenta));
    toml += QStringLiteral("cyan = \"%1\"\n").arg(toHex6(p.brightCyan));
    toml += QStringLiteral("white = \"%1\"\n").arg(toHex6(p.brightWhite));

    // Write directly in-place (WriteOnly | Truncate) so Alacritty's Windows
    // directory watcher reliably picks up the change without needing a restart.
    QFile f(alacrittyColorsTomlPath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
        f.write(toml.toUtf8());
}

void TerminalService::syncWindowsTerminalScheme(const QString& accentHex, bool darkMode)
{
    const QString path = windowsTerminalSettingsPath();
    if (path.isEmpty())
        return;

    QFile rf(path);
    if (!rf.open(QIODevice::ReadOnly))
        return;
    const QByteArray raw = rf.readAll();
    rf.close();

    QJsonParseError err{};
    QJsonDocument doc = QJsonDocument::fromJson(raw, &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        doc = QJsonDocument::fromJson(cleanJsonc(raw), &err);
    }
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        qWarning("TerminalService: aborted Windows Terminal sync (settings.json parse error: %s)",
                 qPrintable(err.errorString()));
        return;
    }

    QJsonObject root = doc.object();
    const TermPalette p = buildPalette(accentHex, darkMode);

    QJsonObject scheme;
    scheme.insert(QStringLiteral("name"), QStringLiteral("SekaiDesk"));
    scheme.insert(QStringLiteral("background"), toHex6(p.bg));
    scheme.insert(QStringLiteral("foreground"), toHex6(p.fg));
    scheme.insert(QStringLiteral("cursorColor"), toHex6(p.cursor));
    scheme.insert(QStringLiteral("selectionBackground"), toHex6(p.selectionBg));
    scheme.insert(QStringLiteral("black"), toHex6(p.black));
    scheme.insert(QStringLiteral("red"), toHex6(p.red));
    scheme.insert(QStringLiteral("green"), toHex6(p.green));
    scheme.insert(QStringLiteral("yellow"), toHex6(p.yellow));
    scheme.insert(QStringLiteral("blue"), toHex6(p.blue));
    scheme.insert(QStringLiteral("purple"), toHex6(p.magenta));
    scheme.insert(QStringLiteral("cyan"), toHex6(p.cyan));
    scheme.insert(QStringLiteral("white"), toHex6(p.white));
    scheme.insert(QStringLiteral("brightBlack"), toHex6(p.brightBlack));
    scheme.insert(QStringLiteral("brightRed"), toHex6(p.brightRed));
    scheme.insert(QStringLiteral("brightGreen"), toHex6(p.brightGreen));
    scheme.insert(QStringLiteral("brightYellow"), toHex6(p.brightYellow));
    scheme.insert(QStringLiteral("brightBlue"), toHex6(p.brightBlue));
    scheme.insert(QStringLiteral("brightPurple"), toHex6(p.brightMagenta));
    scheme.insert(QStringLiteral("brightCyan"), toHex6(p.brightCyan));
    scheme.insert(QStringLiteral("brightWhite"), toHex6(p.brightWhite));

    QJsonArray schemes = root.value(QStringLiteral("schemes")).toArray();
    int foundIdx = -1;
    for (int i = 0; i < schemes.size(); ++i) {
        if (schemes.at(i).toObject().value(QStringLiteral("name")).toString() == QLatin1String("SekaiDesk")) {
            foundIdx = i;
            break;
        }
    }
    if (foundIdx >= 0)
        schemes[foundIdx] = scheme;
    else
        schemes.append(scheme);
    root.insert(QStringLiteral("schemes"), schemes);

    QJsonObject profiles = root.value(QStringLiteral("profiles")).toObject();
    QJsonObject defaults = profiles.value(QStringLiteral("defaults")).toObject();
    const QString prevScheme = defaults.value(QStringLiteral("colorScheme")).toString();
    if (m_settings && prevScheme != QLatin1String("SekaiDesk"))
        m_settings->set(QStringLiteral("terminal.wtPrevScheme"), prevScheme);
    defaults.insert(QStringLiteral("colorScheme"), QStringLiteral("SekaiDesk"));
    profiles.insert(QStringLiteral("defaults"), defaults);
    root.insert(QStringLiteral("profiles"), profiles);

    QSaveFile wf(path);
    if (wf.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        wf.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
        wf.commit();
    }
}

void TerminalService::restoreWindowsTerminalScheme()
{
    const QString path = windowsTerminalSettingsPath();
    if (path.isEmpty())
        return;

    QFile rf(path);
    if (!rf.open(QIODevice::ReadOnly))
        return;
    const QByteArray raw = rf.readAll();
    rf.close();

    QJsonParseError err{};
    QJsonDocument doc = QJsonDocument::fromJson(cleanJsonc(raw), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return;

    QJsonObject root = doc.object();
    QJsonObject profiles = root.value(QStringLiteral("profiles")).toObject();
    QJsonObject defaults = profiles.value(QStringLiteral("defaults")).toObject();
    if (defaults.value(QStringLiteral("colorScheme")).toString() != QLatin1String("SekaiDesk"))
        return;

    const QString prev = m_settings
        ? m_settings->stringValue(QStringLiteral("terminal.wtPrevScheme"), QString())
        : QString();
    if (prev.isEmpty())
        defaults.remove(QStringLiteral("colorScheme"));
    else
        defaults.insert(QStringLiteral("colorScheme"), prev);
    profiles.insert(QStringLiteral("defaults"), defaults);
    root.insert(QStringLiteral("profiles"), profiles);

    QSaveFile wf(path);
    if (wf.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        wf.write(QJsonDocument(root).toJson(QJsonDocument::Indented));
        wf.commit();
    }
}

void TerminalService::syncPalette(const QString& accentHex, bool darkMode)
{
    QColor c(accentHex);
    const QString cleanHex = c.isValid() ? toHex6(c) : QStringLiteral("#7AE0B8");
    m_lastSyncedHex = cleanHex;
    m_lastDarkMode = darkMode;
    emit syncedChanged();

    if (!m_syncColorsEnabled) {
        updateStatusText();
        return;
    }

    ensureAlacrittyConfig();
    writeAlacrittyColors(cleanHex, darkMode);

    if (m_syncWindowsTerminal && m_hasWindowsTerminal)
        syncWindowsTerminalScheme(cleanHex, darkMode);

    updateStatusText();
}

void TerminalService::launchTerminal(const QString& overrideApp)
{
    refreshEnvironment();
    ensureAlacrittyConfig();
    if (m_syncColorsEnabled)
        writeAlacrittyColors(m_lastSyncedHex, m_lastDarkMode);

    const QString choice = overrideApp.trimmed().toLower().isEmpty()
        ? m_preferredTerminal
        : overrideApp.trimmed().toLower();
    const QString workDir = QDir::homePath();

    if (choice == QLatin1String("wt") && m_hasWindowsTerminal) {
        const QString wt = windowsTerminalExePath();
        if (!wt.isEmpty() && QProcess::startDetached(wt, {}, workDir))
            return;
    }

    if (m_hasBundledAlacritty) {
        if (QProcess::startDetached(alacrittyExePath(),
                                    { QStringLiteral("--config-file"), alacrittyTomlPath() },
                                    workDir)) {
            return;
        }
    }

    if (m_hasWindowsTerminal) {
        const QString wt = windowsTerminalExePath();
        if (!wt.isEmpty() && QProcess::startDetached(wt, {}, workDir))
            return;
    }

    if (!QProcess::startDetached(preferredShellProgram(), {}, workDir))
        QProcess::startDetached(QStringLiteral("cmd.exe"), {}, workDir);
}

void TerminalService::setPreferredTerminal(const QString& app)
{
    const QString norm = (app.trimmed().toLower() == QLatin1String("wt"))
        ? QStringLiteral("wt")
        : QStringLiteral("alacritty");
    if (m_preferredTerminal == norm)
        return;
    m_preferredTerminal = norm;
    if (m_settings)
        m_settings->set(QStringLiteral("terminal.preferred"), norm);
    emit prefsChanged();
}

void TerminalService::setSyncColorsEnabled(bool on)
{
    if (m_syncColorsEnabled == on)
        return;
    m_syncColorsEnabled = on;
    if (m_settings)
        m_settings->set(QStringLiteral("terminal.syncColors"), on);
    if (on)
        syncPalette(m_lastSyncedHex, m_lastDarkMode);
    else if (m_hasWindowsTerminal)
        restoreWindowsTerminalScheme();
    updateStatusText();
    emit prefsChanged();
}

void TerminalService::setSyncWindowsTerminal(bool on)
{
    if (m_syncWindowsTerminal == on)
        return;
    m_syncWindowsTerminal = on;
    if (m_settings)
        m_settings->set(QStringLiteral("terminal.syncWindowsTerminal"), on);
    if (on && m_syncColorsEnabled && m_hasWindowsTerminal)
        syncWindowsTerminalScheme(m_lastSyncedHex, m_lastDarkMode);
    else if (!on && m_hasWindowsTerminal)
        restoreWindowsTerminalScheme();
    updateStatusText();
    emit prefsChanged();
}

void TerminalService::openConfigFolder()
{
    ensureAlacrittyConfig();
    QDesktopServices::openUrl(QUrl::fromLocalFile(terminalConfigDir()));
}
