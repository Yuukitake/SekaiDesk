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
#include <QLinearGradient>
#include <QPainter>
#include <QPainterPath>
#include <QPen>
#include <QPointF>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTimer>
#include <QUrl>

#include <algorithm>
#include <cmath>
#include <cstring>

#ifdef Q_OS_WIN
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <dwmapi.h>
#endif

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
    m_borderless = m_settings
        ? m_settings->boolValue(QStringLiteral("terminal.borderless"), false)
        : false;
    m_linuxStyle = m_settings
        ? m_settings->boolValue(QStringLiteral("terminal.linuxStyle"), true)
        : true;

    updateStatusText();
}

QImage TerminalService::renderTerminalIcon(int size, const QColor& accent)
{
    const int dim = qBound(16, size, 256);
    QImage img(dim, dim, QImage::Format_ARGB32_Premultiplied);
    img.fill(Qt::transparent);

    QPainter p(&img);
    p.setRenderHint(QPainter::Antialiasing, true);

    const qreal s = static_cast<qreal>(dim);
    const qreal pad = s * 0.08;
    const QRectF card(pad, pad, s - 2.0 * pad, s - 2.0 * pad);
    const qreal rad = s * 0.24;

    QLinearGradient bgGrad(card.topLeft(), card.bottomRight());
    bgGrad.setColorAt(0.0, QColor(0x18, 0x1C, 0x26));
    bgGrad.setColorAt(1.0, QColor(0x0C, 0x0F, 0x16));
    p.setBrush(bgGrad);
    QColor rim = accent.isValid() ? accent : QColor(0x7A, 0xE0, 0xB8);
    rim.setAlpha(155);
    p.setPen(QPen(rim, qMax(1.2, s * 0.042)));
    p.drawRoundedRect(card, rad, rad);

    // Subtle Linux window control dots at top-left
    const qreal dotY = card.top() + card.height() * 0.19;
    const qreal dotR = qMax(1.0, s * 0.036);
    const QColor dotCols[3] = {
        QColor(0xF3, 0x8B, 0xA8),
        QColor(0xF9, 0xE2, 0xAF),
        QColor(0xA6, 0xE3, 0xA1)
    };
    p.setPen(Qt::NoPen);
    for (int i = 0; i < 3; ++i) {
        p.setBrush(dotCols[i]);
        const qreal dx = card.left() + card.width() * (0.20 + i * 0.11);
        p.drawEllipse(QPointF(dx, dotY), dotR, dotR);
    }

    // Crisp `>_` prompt glyph
    const QColor glow = accent.isValid() ? accent : QColor(0x7A, 0xE0, 0xB8);
    QPen chevPen(glow, qMax(1.8, s * 0.095), Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin);
    p.setPen(chevPen);
    p.setBrush(Qt::NoBrush);

    const qreal cx0 = card.left() + card.width() * 0.24;
    const qreal cx1 = card.left() + card.width() * 0.48;
    const qreal cyTop = card.top() + card.height() * 0.44;
    const qreal cyMid = card.top() + card.height() * 0.57;
    const qreal cyBot = card.top() + card.height() * 0.70;
    QPainterPath chev;
    chev.moveTo(cx0, cyTop);
    chev.lineTo(cx1, cyMid);
    chev.lineTo(cx0, cyBot);
    p.drawPath(chev);

    QPen barPen(QColor(0xE8, 0xEF, 0xFA), qMax(1.8, s * 0.09), Qt::SolidLine, Qt::RoundCap);
    p.setPen(barPen);
    p.drawLine(QPointF(card.left() + card.width() * 0.56, cyBot + s * 0.02),
               QPointF(card.left() + card.width() * 0.77, cyBot + s * 0.02));
    return img;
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

QString TerminalService::alacrittyLinuxTomlPath() const
{
    return QDir(terminalConfigDir()).absoluteFilePath(QStringLiteral("sekaidesk-linux.toml"));
}

QString TerminalService::alacrittyColorsTomlPath() const
{
    return QDir(terminalConfigDir()).absoluteFilePath(QStringLiteral("sekaidesk-colors.toml"));
}

QString TerminalService::shellInitScriptPath() const
{
    return QDir(terminalConfigDir()).absoluteFilePath(QStringLiteral("sekai-init.ps1"));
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

void TerminalService::ensureShellInitScript()
{
    QDir().mkpath(terminalConfigDir());
    const QString path = shellInitScriptPath();

    // Pure ASCII script using [char] escapes so Windows PowerShell 5.1 & pwsh 7
    // both render Unicode arrows and ANSI colors cleanly without BOM issues.
    QString ps;
    ps += QStringLiteral("# Auto-generated by SekaiDesk (Linux Clean shell setup)\n");
    ps += QStringLiteral("try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}\n");
    ps += QStringLiteral("$esc = [char]27\n");
    ps += QStringLiteral("$Host.UI.RawUI.WindowTitle = ' '\n");
    ps += QStringLiteral("function global:_SekaiGitBranch {\n");
    ps += QStringLiteral("    try {\n");
    ps += QStringLiteral("        $d = $PWD.ProviderPath\n");
    ps += QStringLiteral("        for ($i = 0; $i -lt 12 -and $d; $i++) {\n");
    ps += QStringLiteral("            $h = Join-Path $d '.git\\HEAD'\n");
    ps += QStringLiteral("            if (Test-Path -LiteralPath $h) {\n");
    ps += QStringLiteral("                $line = [System.IO.File]::ReadAllText($h).Trim()\n");
    ps += QStringLiteral("                if ($line -match '^ref: refs/heads/(.+)$') { return $Matches[1] }\n");
    ps += QStringLiteral("                if ($line.Length -ge 7) { return $line.Substring(0, 7) }\n");
    ps += QStringLiteral("                return ''\n");
    ps += QStringLiteral("            }\n");
    ps += QStringLiteral("            $d = Split-Path -Parent $d\n");
    ps += QStringLiteral("        }\n");
    ps += QStringLiteral("    } catch {}\n");
    ps += QStringLiteral("    return ''\n");
    ps += QStringLiteral("}\n");
    ps += QStringLiteral("function global:prompt {\n");
    ps += QStringLiteral("    $ok = $?\n");
    ps += QStringLiteral("    $e = [char]27\n");
    ps += QStringLiteral("    $p = $PWD.ProviderPath\n");
    ps += QStringLiteral("    if ($HOME -and $p.StartsWith($HOME, [System.StringComparison]::OrdinalIgnoreCase)) {\n");
    ps += QStringLiteral("        $p = '~' + $p.Substring($HOME.Length)\n");
    ps += QStringLiteral("    }\n");
    ps += QStringLiteral("    $p = $p.Replace('\\', '/')\n");
    ps += QStringLiteral("    $br = _SekaiGitBranch\n");
    ps += QStringLiteral("    $brPart = if ($br) { \"$e[38;2;180;190;254m ($br)$e[0m\" } else { '' }\n");
    ps += QStringLiteral("    $arrowCol = if ($ok) { \"$e[38;2;122;224;184m\" } else { \"$e[38;2;243;139;168m\" }\n");
    ps += QStringLiteral("    $chev = [char]0x276F\n");
    ps += QStringLiteral("    return \"$e[38;2;137;180;250m$p$e[0m$brPart $arrowCol$chev$e[0m \"\n");
    ps += QStringLiteral("}\n");
    ps += QStringLiteral("function global:ll { Get-ChildItem -Force @args | Format-Table Mode, LastWriteTime, Length, Name -AutoSize }\n");
    ps += QStringLiteral("function global:la { Get-ChildItem -Force @args | Select-Object -ExpandProperty Name }\n");
    ps += QStringLiteral("function global:which([string]$cmd) { (Get-Command $cmd -ErrorAction SilentlyContinue).Source }\n");
    ps += QStringLiteral("function global:touch([string]$f) { if (Test-Path -LiteralPath $f) { (Get-Item -LiteralPath $f).LastWriteTime = Get-Date } else { New-Item -ItemType File -Path $f | Out-Null } }\n");
    ps += QStringLiteral("function global:.. { Set-Location .. }\n");
    ps += QStringLiteral("function global:... { Set-Location ../.. }\n");
    ps += QStringLiteral("function global:open([string]$p = '.') { Invoke-Item -LiteralPath $p }\n");
    ps += QStringLiteral("function global:export([string]$kv) { if ($kv -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') { Set-Item -Path ('env:' + $Matches[1]) -Value $Matches[2] } }\n");
    ps += QStringLiteral("function global:uname { param([switch]$a) $os = [System.Environment]::OSVersion.VersionString; if ($a) { \"$os $env:COMPUTERNAME $env:PROCESSOR_ARCHITECTURE\" } else { 'Windows_NT' } }\n");
    ps += QStringLiteral("function global:uptime { $b = (Get-CimInstance Win32_OperatingSystem).LastBootUpTime; $d = (Get-Date) - $b; Write-Host ('up {0}d {1}h {2}m (since {3})' -f $d.Days, $d.Hours, $d.Minutes, $b.ToString('yyyy-MM-dd HH:mm')) }\n");
    ps += QStringLiteral("function global:df { Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Used -ne $null -or $_.Free -ne $null } | ForEach-Object { $u=[math]::Round($_.Used/1GB,1); $f=[math]::Round($_.Free/1GB,1); $t=[math]::Round(($_.Used+$_.Free)/1GB,1); $p=if($t -gt 0){[math]::Round(100*$u/$t,0)}else{0}; [pscustomobject]@{Filesystem=$_.Name+':';'Size(G)'=$t;'Used(G)'=$u;'Avail(G)'=$f;'Use%'=\"$p%\";Mounted=$_.Root} } | Format-Table -AutoSize }\n");
    ps += QStringLiteral("function global:free { $os = Get-CimInstance Win32_OperatingSystem; $tot=[math]::Round($os.TotalVisibleMemorySize/1048576,2); $fre=[math]::Round($os.FreePhysicalMemory/1048576,2); $usd=[math]::Round($tot-$fre,2); [pscustomobject]@{Type='Mem';'Total(GB)'=$tot;'Used(GB)'=$usd;'Free(GB)'=$fre} | Format-Table -AutoSize }\n");
    ps += QStringLiteral("function global:head { $n=10; $files=@(); for($i=0;$i -lt $args.Count;$i++){ if($args[$i] -eq '-n' -and $i+1 -lt $args.Count){ $n=[int]$args[++$i] } elseif($args[$i] -match '^-(\\d+)$'){ $n=[int]$Matches[1] } else { $files+=$args[$i] } }; if($files.Count -gt 0){ Get-Content -LiteralPath $files[0] -TotalCount $n } else { @($input) | Select-Object -First $n } }\n");
    ps += QStringLiteral("function global:tail { $n=10; $files=@(); for($i=0;$i -lt $args.Count;$i++){ if($args[$i] -eq '-n' -and $i+1 -lt $args.Count){ $n=[int]$args[++$i] } elseif($args[$i] -match '^-(\\d+)$'){ $n=[int]$Matches[1] } else { $files+=$args[$i] } }; if($files.Count -gt 0){ Get-Content -LiteralPath $files[0] -Tail $n } else { @($input) | Select-Object -Last $n } }\n");
    ps += QStringLiteral("function global:wc { $l=$false;$w=$false;$c=$false;$files=@(); foreach($a in $args){ if($a -match '^-([lwc]+)$'){ if($a -match 'l'){$l=$true}; if($a -match 'w'){$w=$true}; if($a -match 'c'){$c=$true} } else { $files+=$a } }; if(-not($l -or $w -or $c)){ $l=$true;$w=$true;$c=$true }; $txt = if($files.Count -gt 0){ Get-Content -LiteralPath $files[0] -Raw } else { ($input | Out-String) }; if(-not $txt){ $txt='' }; $nl=($txt -split \"`n\").Count; $nw=([regex]::Matches($txt,'\\S+')).Count; $nc=$txt.Length; $out=@(); if($l){$out+=$nl}; if($w){$out+=$nw}; if($c){$out+=$nc}; $out -join '  ' }\n");
    ps += QStringLiteral("function global:grep { $ic=$false;$ln=$false;$rec=$false;$pos=@(); foreach($a in $args){ if($a -match '^-([inr]+)$'){ if($a -match 'i'){$ic=$true}; if($a -match 'n'){$ln=$true}; if($a -match 'r'){$rec=$true} } else { $pos+=$a } }; if($pos.Count -eq 0){ return }; $pat=$pos[0]; $p=@{Pattern=$pat;CaseSensitive=(-not $ic)}; if($pos.Count -gt 1){ $t=$pos[1]; $files=if($rec){Get-ChildItem -Path $t -Recurse -File -ErrorAction SilentlyContinue}else{Get-Item -Path $t -ErrorAction SilentlyContinue}; $res=$files | Select-String @p } else { $res=@($input) | Select-String @p }; if($ln){ $res | ForEach-Object { \"$($_.Filename):$($_.LineNumber):$($_.Line)\" } } else { $res | ForEach-Object { $_.Line } } }\n");
    ps += QStringLiteral("function global:find { $root='.'; $name='*'; for($i=0;$i -lt $args.Count;$i++){ if(($args[$i] -eq '-name' -or $args[$i] -eq '-iname') -and $i+1 -lt $args.Count){ $name=$args[++$i] } elseif($args[$i] -notmatch '^-'){ $root=$args[$i] } }; Get-ChildItem -Path $root -Filter $name -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName } }\n");
    ps += QStringLiteral("function global:fetch {\n");
    ps += QStringLiteral("    $e = [char]27\n");
    ps += QStringLiteral("    $u = [char]0x2580\n");
    ps += QStringLiteral("    $d = [char]0x2584\n");
    ps += QStringLiteral("    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue\n");
    ps += QStringLiteral("    $cpuRaw = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Name\n");
    ps += QStringLiteral("    $cpu = if ($cpuRaw) { $cpuRaw.Trim() } else { 'Unknown' }\n");
    ps += QStringLiteral("    $gpu = (Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'Basic|Virtual' } | Select-Object -First 1 -ExpandProperty Name)\n");
    ps += QStringLiteral("    $usedGb = if ($os) { [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory)/1048576, 1) } else { '?' }\n");
    ps += QStringLiteral("    $totGb  = if ($os) { [math]::Round($os.TotalVisibleMemorySize/1048576, 1) } else { '?' }\n");
    ps += QStringLiteral("    $osName = if ($os) { $os.Caption } else { 'Windows' }\n");
    ps += QStringLiteral("    $up = if ($os -and $os.LastBootUpTime) { $ts = (Get-Date) - $os.LastBootUpTime; \"$($ts.Days)d $($ts.Hours)h $($ts.Minutes)m\" } else { '?' }\n");
    ps += QStringLiteral("    $art = @(\n");
    ps += QStringLiteral("        \"         $e[38;2;62;71;71m$d$e[38;2;60;60;61m$e[48;2;58;96;92m$u$e[38;2;51;59;58m$e[48;2;59;136;126m$u$e[38;2;51;89;85m$e[48;2;65;158;146m$u$e[38;2;58;104;96m$e[48;2;73;166;153m$u$e[38;2;53;98;90m$e[48;2;73;166;152m$u$e[38;2;63;111;100m$e[48;2;78;174;158m$u$e[49m$e[38;2;75;169;154m$d$e[38;2;74;159;145m$d$e[38;2;69;138;125m$d$e[0m           \",\n");
    ps += QStringLiteral("        \"       $e[38;2;93;149;137m$d$e[38;2;73;131;118m$e[48;2;111;202;180m$u$e[38;2;82;161;144m$e[48;2;108;216;189m$u$e[38;2;91;195;172m$e[48;2;100;213;185m$u$e[38;2;91;201;176m$u$e[38;2;77;184;165m$e[48;2;99;212;184m$u$e[38;2;85;175;157m$e[48;2;99;210;183m$u$e[38;2;74;129;120m$e[48;2;92;188;165m$u$e[38;2;74;139;130m$e[48;2;75;111;104m$u$e[38;2;79;178;161m$e[48;2;72;107;103m$u$e[38;2;92;203;178m$e[48;2;80;175;158m$u$e[38;2;88;194;171m$e[48;2;78;166;151m$u$e[38;2;54;119;112m$e[48;2;60;84;82m$u$e[38;2;53;55;56m$e[48;2;56;66;69m$u$e[38;2;55;54;55m$e[48;2;45;56;57m$u$e[49m$e[38;2;46;52;51m$d$e[0m       \",\n");
    ps += QStringLiteral("        \"      $e[38;2;78;148;132m$d$e[38;2;120;199;180m$e[48;2;110;212;188m$u$e[38;2;139;229;208m$e[48;2;136;227;207m$u$e[38;2;125;223;200m$e[48;2;116;213;191m$u$e[38;2;97;209;182m$e[48;2;114;170;157m$u$e[38;2;107;214;189m$e[48;2;120;209;190m$u$e[38;2;100;212;185m$e[48;2;99;199;179m$u$e[38;2;108;216;190m$e[48;2;108;204;185m$u$e[38;2;105;215;188m$e[48;2;137;228;208m$u$e[38;2;108;196;176m$e[48;2;140;229;209m$u$e[38;2;73;102;97m$e[48;2;112;189;172m$u$e[38;2;66;100;97m$e[48;2;52;70;67m$u$e[38;2;56;86;83m$e[48;2;43;62;63m$u$e[38;2;51;57;59m$e[48;2;43;47;48m$u$e[38;2;44;93;99m$e[48;2;44;91;95m$u$e[38;2;60;141;131m$e[48;2;82;185;166m$u$e[38;2;64;143;137m$e[48;2;81;193;179m$u$e[49m$e[38;2;48;121;129m$d$e[0m      \",\n");
    ps += QStringLiteral("        \"      $e[38;2;76;163;145m$e[48;2;66;155;141m$u$e[38;2;90;196;174m$e[48;2;76;181;162m$u$e[38;2;109;214;189m$e[48;2;94;201;176m$u$e[38;2;111;174;158m$e[48;2;136;138;130m$u$e[38;2;196;164;158m$e[48;2;218;183;170m$u$e[38;2;126;206;186m$e[48;2;138;201;181m$u$e[38;2;118;186;169m$e[48;2;126;184;168m$u$e[38;2;162;174;164m$e[48;2;227;178;170m$u$e[38;2;138;217;198m$e[48;2;172;182;167m$u$e[38;2;116;219;194m$e[48;2;97;183;161m$u$e[38;2;107;212;187m$e[48;2;94;202;176m$u$e[38;2;66;119;107m$e[48;2;82;170;151m$u$e[38;2;43;68;68m$e[48;2;45;67;66m$u$e[38;2;43;58;57m$e[48;2;42;73;75m$u$e[38;2;47;66;67m$e[48;2;48;61;59m$u$e[38;2;87;185;165m$e[48;2;88;182;160m$u$e[38;2;86;197;179m$e[48;2;83;194;177m$u$e[38;2;55;143;149m$e[48;2;55;146;153m$u$e[0m      \",\n");
    ps += QStringLiteral("        \"      $e[38;2;53;130;123m$e[48;2;51;80;77m$u$e[38;2;74;177;158m$e[48;2;80;167;148m$u$e[38;2;98;189;168m$e[48;2;78;173;154m$u$e[38;2;150;122;117m$e[48;2;59;92;81m$u$e[38;2;207;156;147m$e[48;2;98;105;91m$u$e[38;2;181;197;180m$e[48;2;225;201;185m$u$e[38;2;123;176;163m$e[48;2;164;177;165m$u$e[38;2;216;164;158m$e[48;2;147;118;110m$u$e[38;2;198;166;154m$e[48;2;103;103;90m$u$e[38;2;153;170;155m$e[48;2;114;130;115m$u$e[38;2;99;207;180m$e[48;2;96;192;169m$u$e[38;2;92;197;172m$e[48;2;90;198;174m$u$e[38;2;57;84;80m$e[48;2;57;86;82m$u$e[38;2;51;70;75m$e[48;2;44;57;61m$u$e[38;2;51;103;104m$e[48;2;52;119;123m$u$e[38;2;93;200;175m$e[48;2;94;204;179m$u$e[38;2;87;199;180m$e[48;2;93;206;183m$u$e[38;2;57;159;163m$e[48;2;65;165;161m$u$e[0m      \",\n");
    ps += QStringLiteral("        \"       $e[38;2;76;154;137m$e[48;2;61;122;113m$u$e[38;2;78;170;155m$e[48;2;84;167;160m$u$e[38;2;113;141;133m$e[48;2;200;184;177m$u$e[38;2;77;108;94m$e[48;2;176;155;146m$u$e[38;2;234;193;180m$e[48;2;244;184;174m$u$e[38;2;238;198;185m$e[48;2;252;191;181m$u$e[38;2;96;109;95m$e[48;2;174;158;149m$u$e[38;2;21;63;50m$e[48;2;50;92;77m$u$e[38;2;52;85;74m$e[48;2;100;126;116m$u$e[38;2;86;163;151m$e[48;2;118;186;183m$u$e[38;2;72;179;169m$e[48;2;51;158;167m$u$e[38;2;50;81;78m$e[48;2;44;68;69m$u$e[38;2;42;56;59m$e[48;2;42;61;66m$u$e[38;2;61;138;136m$e[48;2;67;146;139m$u$e[38;2;97;209;182m$e[48;2;99;211;183m$u$e[38;2;96;209;182m$e[48;2;96;209;182m$u$e[38;2;74;170;155m$e[48;2;76;172;156m$u$e[0m      \",\n");
    ps += QStringLiteral("        \"        $e[38;2;63;143;151m$e[48;2;48;119;130m$u$e[38;2;185;156;153m$e[48;2;65;92;97m$u$e[38;2;247;193;183m$e[48;2;139;133;134m$u$e[38;2;250;203;189m$e[48;2;191;155;152m$u$e[38;2;248;200;187m$e[48;2;196;146;141m$u$e[38;2;234;189;177m$e[48;2;229;171;163m$u$e[38;2;196;161;151m$e[48;2;218;141;141m$u$e[38;2;208;163;156m$e[48;2;169;118;119m$u$e[38;2;121;173;173m$e[48;2;78;146;150m$u$e[38;2;45;139;155m$e[48;2;42;116;130m$u$e[38;2;40;81;92m$e[48;2;42;80;90m$u$e[49m$e[38;2;42;71;79m$u$e[38;2;77;153;136m$e[48;2;80;167;148m$u$e[38;2;99;212;184m$e[48;2;99;212;184m$u$e[38;2;96;209;182m$e[48;2;96;209;182m$u$e[38;2;78;181;165m$e[48;2;79;184;166m$u$e[38;2;60;115;109m$e[48;2;62;117;110m$u$e[0m     \",\n");
    ps += QStringLiteral("        \"         $e[38;2;41;112;117m$e[48;2;49;135;136m$u$e[38;2;45;98;107m$e[48;2;49;119;126m$u$e[38;2;85;117;127m$e[48;2;95;142;142m$u$e[38;2;114;117;125m$e[48;2;87;173;164m$u$e[38;2;136;96;99m$e[48;2;82;164;154m$u$e[38;2;125;100;110m$e[48;2;105;150;150m$u$e[38;2;85;92;104m$e[48;2;114;137;137m$u$e[49m$e[38;2;55;112;115m$u$e[38;2;45;76;85m$u$e[0m  $e[38;2;88;181;160m$e[48;2;90;192;167m$u$e[38;2;99;212;184m$e[48;2;99;212;184m$u$e[38;2;96;208;182m$e[48;2;96;208;182m$u$e[38;2;79;184;166m$e[48;2;79;183;167m$u$e[38;2;62;119;110m$e[48;2;62;119;110m$u$e[0m     \",\n");
    ps += QStringLiteral("        \"        $e[38;2;68;121;111m$e[48;2;78;150;134m$u$e[38;2;73;170;156m$e[48;2;77;174;158m$u$e[38;2;71;139;136m$e[48;2;72;97;102m$u$e[38;2;146;155;154m$e[48;2;118;151;153m$u$e[38;2;90;178;163m$e[48;2;95;194;174m$u$e[38;2;98;144;137m$e[48;2;124;150;147m$u$e[38;2;146;135;131m$e[48;2;170;152;148m$u$e[38;2;210;165;157m$e[48;2;186;173;164m$u$e[38;2;145;96;96m$e[48;2;105;122;116m$u$e[0m  $e[38;2;69;126;113m$e[48;2;62;128;117m$u$e[38;2;96;202;176m$e[48;2;96;206;179m$u$e[38;2;99;212;184m$e[48;2;99;212;184m$u$e[38;2;93;204;179m$e[48;2;91;202;178m$u$e[38;2;77;181;165m$e[48;2;76;181;166m$u$e[38;2;62;119;110m$e[48;2;60;133;123m$u$e[0m     \",\n");
    ps += QStringLiteral("        \"       $e[38;2;76;150;134m$d$e[38;2;83;171;152m$e[48;2;77;151;140m$u$e[38;2;69;131;126m$e[48;2;93;103;110m$u$e[38;2;90;92;102m$e[48;2;119;140;139m$u$e[38;2;105;179;168m$e[48;2;103;205;181m$u$e[38;2;93;191;171m$e[48;2;95;181;167m$u$e[38;2;103;121;135m$e[48;2;136;140;152m$u$e[38;2;113;120;134m$e[48;2;126;122;132m$u$e[38;2;91;111;110m$e[48;2;100;93;91m$u$e[38;2;67;70;73m$e[48;2;88;78;80m$u$e[49m$e[38;2;62;54;60m$d$e[0m $e[38;2;61;127;118m$e[48;2;58;124;116m$u$e[38;2;99;209;183m$e[48;2;95;202;179m$u$e[38;2;107;215;189m$e[48;2;118;219;195m$u$e[38;2;88;198;177m$e[48;2;96;205;182m$u$e[38;2;68;172;164m$e[48;2;57;158;159m$u$e[38;2;66;143;133m$e[48;2;52;128;129m$u$e[0m     \",\n");
    ps += QStringLiteral("        \"    $e[38;2;69;123;113m$d$e[38;2;77;160;145m$d$e[38;2;74;144;130m$e[48;2;70;147;144m$u$e[38;2;76;155;147m$e[48;2;104;178;166m$u$e[38;2;95;141;136m$e[48;2;86;102;100m$u$e[38;2;114;129;131m$e[48;2;91;141;132m$u$e[38;2;90;160;147m$e[48;2;96;202;177m$u$e[38;2;97;207;180m$e[48;2;91;200;176m$u$e[38;2;89;164;156m$e[48;2;81;137;136m$u$e[38;2;157;154;160m$e[48;2;144;140;148m$u$e[38;2;128;121;128m$e[48;2;114;109;122m$u$e[38;2;102;94;92m$e[48;2;102;94;92m$u$e[38;2;99;91;89m$e[48;2;102;94;91m$u$e[38;2;75;67;70m$e[48;2;93;84;84m$u$e[49m$e[38;2;64;55;61m$d$e[38;2;53;119;112m$e[48;2;53;102;101m$u$e[38;2;87;193;173m$e[48;2;79;181;167m$u$e[38;2;138;227;207m$e[48;2;133;224;204m$u$e[38;2;118;219;195m$e[48;2;129;225;203m$u$e[38;2;65;169;164m$e[48;2;88;197;178m$u$e[38;2;38;126;138m$e[48;2;43;140;151m$u$e[49m$e[38;2;37;106;119m$d$e[0m    \",\n");
    ps += QStringLiteral("        \"  $e[38;2;76;70;75m$e[48;2;73;66;72m$u$e[38;2;92;87;87m$e[48;2;88;78;82m$u$e[38;2;93;103;99m$e[48;2;96;87;87m$u$e[38;2;89;107;105m$u$e[38;2;79;89;93m$e[48;2;93;85;86m$u$e[38;2;92;146;140m$e[48;2;93;112;112m$u$e[38;2;89;119;113m$e[48;2;101;156;145m$u$e[38;2;90;126;121m$e[48;2;86;115;111m$u$e[38;2;87;160;150m$e[48;2;88;101;99m$u$e[38;2;68;124;120m$e[48;2;91;86;89m$u$e[38;2;67;104;106m$e[48;2;78;79;84m$u$e[38;2;115;146;149m$e[48;2;68;93;97m$u$e[38;2;106;119;128m$e[48;2;67;108;111m$u$e[38;2;99;92;91m$e[48;2;93;90;91m$u$e[38;2;102;94;91m$e[48;2;102;94;91m$u$e[38;2;97;88;87m$e[48;2;101;92;90m$u$e[38;2;72;60;68m$e[48;2;84;75;80m$u$e[38;2;62;66;76m$e[48;2;82;72;76m$u$e[38;2;64;122;123m$e[48;2;65;59;69m$u$e[38;2;91;182;169m$e[48;2;65;103;106m$u$e[38;2;110;213;190m$e[48;2;79;177;162m$u$e[38;2;97;207;182m$e[48;2;91;201;177m$u$e[38;2;78;186;172m$e[48;2;90;201;177m$u$e[38;2;51;147;150m$e[48;2;92;203;180m$u$e[38;2;41;111;120m$e[48;2;78;180;165m$u$e[49m$e[38;2;71;147;133m$d$e[0m  \",\n");
    ps += QStringLiteral("        \"  $e[38;2;74;68;71m$e[48;2;67;63;63m$u$e[38;2;74;62;70m$e[48;2;60;53;59m$u$e[38;2;69;56;67m$e[48;2;57;48;56m$u$e[38;2;68;56;66m$e[48;2;55;49;53m$u$e[49m$e[38;2;67;55;65m$u$e[38;2;68;55;63m$u$e[38;2;93;71;76m$u$e[38;2;85;122;118m$u$e[38;2;100;114;110m$e[48;2;90;84;81m$u$e[38;2;103;96;93m$e[48;2;102;94;91m$u$e[38;2;97;92;91m$e[48;2;97;89;88m$u$e[38;2;64;78;85m$e[48;2;75;66;72m$u$e[38;2;57;79;87m$e[48;2;79;70;76m$u$e[38;2;86;86;88m$e[48;2;80;80;83m$u$e[38;2;98;90;88m$e[48;2;96;89;88m$u$e[38;2;100;92;90m$e[48;2;99;92;90m$u$e[38;2;95;87;87m$e[48;2;102;94;91m$u$e[38;2;98;89;88m$e[48;2;95;87;86m$u$e[38;2;73;60;69m$e[48;2;78;75;79m$u$e[38;2;68;87;93m$e[48;2;69;109;111m$u$e[38;2;64;154;147m$e[48;2;51;118;117m$u$e[38;2;78;184;169m$e[48;2;64;154;143m$u$e[38;2;78;185;169m$e[48;2;69;159;146m$u$e[38;2;82;190;171m$e[48;2;67;140;130m$u$e[38;2;88;196;175m$e[48;2;68;130;121m$u$e[38;2;89;195;172m$u$e[38;2;83;175;155m$e[48;2;71;142;130m$u$e[49m$e[38;2;65;135;124m$d$e[0m\",\n");
    ps += QStringLiteral("        \"          $e[38;2;89;84;80m$e[48;2;76;72;72m$u$e[38;2;98;90;89m$e[48;2;82;76;76m$u$e[38;2;88;79;83m$e[48;2;74;67;69m$u$e[38;2;70;58;66m$e[48;2;60;54;58m$u$e[49m$e[38;2;66;51;56m$u$e[38;2;75;115;108m$u$e[38;2;89;110;105m$e[48;2;72;115;105m$u$e[38;2;97;104;100m$e[48;2;73;108;100m$u$e[38;2;95;100;99m$e[48;2;63;97;93m$u$e[38;2;78;94;97m$e[48;2;57;96;96m$u$e[49m$e[38;2;60;103;107m$u$e[38;2;55;107;111m$u$e[0m       $e[38;2;52;85;83m$u$e[0m\"\n");
    ps += QStringLiteral("    )\n");
    ps += QStringLiteral("    $info = @(\n");
    ps += QStringLiteral("        \"\",\n");
    ps += QStringLiteral("        \"$e[38;2;57;197;187m$env:USERNAME@$env:COMPUTERNAME$e[0m\",\n");
    ps += QStringLiteral("        \"$e[38;2;108;112;134m--------------------$e[0m\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mos   $e[0m$osName\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250msh   $e[0mps $($PSVersionTable.PSVersion)\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mup   $e[0m$up\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mcpu  $e[0m$cpu\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mgpu  $e[0m$gpu\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mram  $e[0m$usedGb / $totGb GB\",\n");
    ps += QStringLiteral("        \"\",\n");
    ps += QStringLiteral("        \"$e[48;2;49;50;68m   $e[48;2;243;139;168m   $e[48;2;166;227;161m   $e[48;2;249;226;175m   $e[48;2;137;180;250m   $e[48;2;203;166;247m   $e[48;2;57;197;187m   $e[48;2;205;214;244m   $e[0m\"\n");
    ps += QStringLiteral("    )\n");
    ps += QStringLiteral("    Write-Host ''\n");
    ps += QStringLiteral("    for ($i = 0; $i -lt $art.Count; $i++) {\n");
    ps += QStringLiteral("        $r = if ($i -lt $info.Count) { $info[$i] } else { '' }\n");
    ps += QStringLiteral("        Write-Host \"  $($art[$i])   $r\"\n");
    ps += QStringLiteral("    }\n");
    ps += QStringLiteral("    Write-Host ''\n");
    ps += QStringLiteral("}\n");
    ps += QStringLiteral("Set-Alias -Name sysfetch -Value fetch -Scope Global -ErrorAction SilentlyContinue\n");

    QSaveFile f(path);
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(ps.toUtf8());
        f.commit();
    }
}

void TerminalService::writeAlacrittyLinuxConfig()
{
    QDir().mkpath(terminalConfigDir());
    ensureShellInitScript();

    const QString shell = preferredShellProgram();
    const QString fontFam = preferredFontFamily();
    QString initPath = shellInitScriptPath();
    initPath.replace(QLatin1Char('\\'), QLatin1Char('/'));

    QString toml;
    toml += QStringLiteral("# Auto-generated by SekaiDesk (Linux Clean defaults)\n");
    toml += QStringLiteral("# Override any setting inside alacritty.toml\n\n");
    toml += QStringLiteral("[window]\n");
    toml += QStringLiteral("decorations = \"%1\"\n").arg(m_borderless ? QStringLiteral("None") : QStringLiteral("Full"));
    toml += QStringLiteral("opacity = 0.88\n");
    toml += QStringLiteral("blur = true\n");
    toml += QStringLiteral("padding = { x = 18, y = 14 }\n");
    toml += QStringLiteral("dynamic_padding = true\n");
    toml += QStringLiteral("title = \" \"\n");
    toml += QStringLiteral("dynamic_title = false\n\n");
    toml += QStringLiteral("[font]\n");
    toml += QStringLiteral("size = 10.5\n\n");
    toml += QStringLiteral("[font.normal]\n");
    toml += QStringLiteral("family = \"%1\"\n\n").arg(fontFam);
    toml += QStringLiteral("[scrolling]\n");
    toml += QStringLiteral("history = 10000\n\n");
    toml += QStringLiteral("[cursor]\n");
    toml += QStringLiteral("style = { shape = \"Beam\", blinking = \"On\" }\n");
    toml += QStringLiteral("vi_mode_style = { shape = \"Block\", blinking = \"Off\" }\n\n");
    toml += QStringLiteral("[terminal.shell]\n");
    toml += QStringLiteral("program = \"%1\"\n").arg(shell);
    if (m_linuxStyle) {
        toml += QStringLiteral("args = [\"-NoLogo\", \"-NoExit\", \"-ExecutionPolicy\", \"Bypass\", \"-File\", \"%1\"]\n")
                    .arg(initPath);
    } else {
        toml += QStringLiteral("args = [\"-NoLogo\"]\n");
    }

    QFile f(alacrittyLinuxTomlPath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text))
        f.write(toml.toUtf8());
}

void TerminalService::ensureAlacrittyConfig()
{
    const QString cfgDir = terminalConfigDir();
    QDir().mkpath(cfgDir);

    if (!QFileInfo::exists(alacrittyColorsTomlPath()))
        writeAlacrittyColors(m_lastSyncedHex, m_lastDarkMode);
    writeAlacrittyLinuxConfig();

    const QString mainCfg = alacrittyTomlPath();
    bool needWriteMain = !QFileInfo::exists(mainCfg);
    if (!needWriteMain) {
        QFile rf(mainCfg);
        if (rf.open(QIODevice::ReadOnly | QIODevice::Text)) {
            const QByteArray existing = rf.readAll();
            // Auto-migrate legacy untouched v1 auto-generated alacritty.toml cleanly.
            if (existing.size() < 900
                && existing.contains("# SekaiDesk Portable Alacritty Configuration")
                && existing.contains("title = \"SekaiDesk Terminal\"")
                && !existing.contains("sekaidesk-linux.toml")) {
                needWriteMain = true;
            }
        }
    }
    if (!needWriteMain)
        return;

    QString colorImport = alacrittyColorsTomlPath();
    colorImport.replace(QLatin1Char('\\'), QLatin1Char('/'));
    QString linuxImport = alacrittyLinuxTomlPath();
    linuxImport.replace(QLatin1Char('\\'), QLatin1Char('/'));

    QString toml;
    toml += QStringLiteral("# SekaiDesk Portable Alacritty Configuration (v2 · Linux Clean)\n");
    toml += QStringLiteral("# Managed defaults live in sekaidesk-colors.toml and sekaidesk-linux.toml.\n");
    toml += QStringLiteral("# Add any custom overrides below — they take priority over imports.\n\n");
    toml += QStringLiteral("[general]\n");
    toml += QStringLiteral("live_config_reload = true\n");
    toml += QStringLiteral("import = [\n  \"%1\",\n  \"%2\"\n]\n").arg(colorImport, linuxImport);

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

#ifdef Q_OS_WIN
namespace {
HICON qimageToWinHIcon(const QImage& src)
{
    QImage img = src.convertToFormat(QImage::Format_ARGB32);
    const int w = img.width();
    const int h = img.height();
    if (w <= 0 || h <= 0)
        return nullptr;

    BITMAPV5HEADER bi{};
    bi.bV5Size = sizeof(BITMAPV5HEADER);
    bi.bV5Width = w;
    bi.bV5Height = -h;
    bi.bV5Planes = 1;
    bi.bV5BitCount = 32;
    bi.bV5Compression = BI_BITFIELDS;
    bi.bV5RedMask   = 0x00FF0000;
    bi.bV5GreenMask = 0x0000FF00;
    bi.bV5BlueMask  = 0x000000FF;
    bi.bV5AlphaMask = 0xFF000000;

    HDC hdc = GetDC(nullptr);
    void* bits = nullptr;
    HBITMAP hColor = CreateDIBSection(hdc, reinterpret_cast<BITMAPINFO*>(&bi),
                                      DIB_RGB_COLORS, &bits, nullptr, 0);
    ReleaseDC(nullptr, hdc);
    if (!hColor || !bits) {
        if (hColor) DeleteObject(hColor);
        return nullptr;
    }

    for (int y = 0; y < h; ++y)
        std::memcpy(static_cast<uchar*>(bits) + y * w * 4, img.constScanLine(y), static_cast<size_t>(w) * 4U);

    HBITMAP hMask = CreateBitmap(w, h, 1, 1, nullptr);
    ICONINFO ii{};
    ii.fIcon = TRUE;
    ii.hbmColor = hColor;
    ii.hbmMask = hMask;
    HICON hIcon = CreateIconIndirect(&ii);
    DeleteObject(hColor);
    if (hMask)
        DeleteObject(hMask);
    return hIcon;
}
} // namespace
#endif

void TerminalService::applyLaunchedTerminalStyling(qint64 pid)
{
#ifdef Q_OS_WIN
    if (pid <= 0)
        return;
    static HICON s_termBig = qimageToWinHIcon(renderTerminalIcon(64));

    auto* attempts = new int(0);
    auto* timer = new QTimer(this);
    timer->setInterval(50);
    connect(timer, &QTimer::timeout, this, [this, timer, attempts, pid]() {
        if (++(*attempts) > 60) {
            timer->stop();
            timer->deleteLater();
            delete attempts;
            return;
        }
        struct FindCtx {
            DWORD targetPid = 0;
            HWND found = nullptr;
        } ctx{ static_cast<DWORD>(pid), nullptr };

        EnumWindows([](HWND h, LPARAM lp) -> BOOL {
            auto* c = reinterpret_cast<FindCtx*>(lp);
            DWORD wpid = 0;
            GetWindowThreadProcessId(h, &wpid);
            if (wpid == c->targetPid && IsWindowVisible(h) && GetWindow(h, GW_OWNER) == nullptr) {
                c->found = h;
                return FALSE;
            }
            return TRUE;
        }, reinterpret_cast<LPARAM>(&ctx));

        if (!ctx.found)
            return;

        HWND hwnd = ctx.found;
        auto applyCleanFrame = [hwnd]() {
            if (!IsWindow(hwnd))
                return;
            LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
            if ((exStyle & WS_EX_DLGMODALFRAME) == 0)
                SetWindowLongPtrW(hwnd, GWL_EXSTYLE, exStyle | WS_EX_DLGMODALFRAME);
            SendMessageW(hwnd, WM_SETICON, ICON_SMALL, 0);
            if (s_termBig)
                SendMessageW(hwnd, WM_SETICON, ICON_BIG, reinterpret_cast<LPARAM>(s_termBig));
            SetWindowTextW(hwnd, L" ");
            SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                         SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
        };
        applyCleanFrame();
        QTimer::singleShot(350, this, applyCleanFrame);

        BOOL dark = TRUE;
        DwmSetWindowAttribute(ctx.found, 20, &dark, sizeof(dark));
        DWORD roundPref = 2; // DWMWCP_ROUND on Win11
        DwmSetWindowAttribute(ctx.found, 33, &roundPref, sizeof(roundPref));

        timer->stop();
        timer->deleteLater();
        delete attempts;
    });
    timer->start();
#else
    Q_UNUSED(pid);
#endif
}

void TerminalService::launchTerminal(const QString& overrideApp)
{
    launchTerminalInDir(QDir::homePath(), overrideApp);
}

void TerminalService::launchTerminalInDir(const QString& dirPath, const QString& overrideApp)
{
    refreshEnvironment();
    ensureAlacrittyConfig();
    if (m_syncColorsEnabled)
        writeAlacrittyColors(m_lastSyncedHex, m_lastDarkMode);

    const QString choice = overrideApp.trimmed().toLower().isEmpty()
        ? m_preferredTerminal
        : overrideApp.trimmed().toLower();
    QString workDir = dirPath.trimmed();
    if (workDir.isEmpty() || !QDir(workDir).exists())
        workDir = QDir::homePath();

    if (choice == QLatin1String("wt") && m_hasWindowsTerminal) {
        const QString wt = windowsTerminalExePath();
        if (!wt.isEmpty() && QProcess::startDetached(wt, { QStringLiteral("-d"), QDir::toNativeSeparators(workDir) }, workDir))
            return;
    }

    if (m_hasBundledAlacritty) {
        qint64 pid = 0;
        if (QProcess::startDetached(alacrittyExePath(),
                                    { QStringLiteral("--config-file"), alacrittyTomlPath(),
                                      QStringLiteral("--working-directory"), QDir::toNativeSeparators(workDir) },
                                    workDir, &pid)) {
            applyLaunchedTerminalStyling(pid);
            return;
        }
    }

    if (m_hasWindowsTerminal) {
        const QString wt = windowsTerminalExePath();
        if (!wt.isEmpty() && QProcess::startDetached(wt, { QStringLiteral("-d"), QDir::toNativeSeparators(workDir) }, workDir))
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

void TerminalService::setBorderless(bool on)
{
    if (m_borderless == on)
        return;
    m_borderless = on;
    if (m_settings)
        m_settings->set(QStringLiteral("terminal.borderless"), on);
    writeAlacrittyLinuxConfig();
    emit prefsChanged();
}

void TerminalService::setLinuxStyle(bool on)
{
    if (m_linuxStyle == on)
        return;
    m_linuxStyle = on;
    if (m_settings)
        m_settings->set(QStringLiteral("terminal.linuxStyle"), on);
    writeAlacrittyLinuxConfig();
    emit prefsChanged();
}

void TerminalService::openConfigFolder()
{
    ensureAlacrittyConfig();
    QDesktopServices::openUrl(QUrl::fromLocalFile(terminalConfigDir()));
}
