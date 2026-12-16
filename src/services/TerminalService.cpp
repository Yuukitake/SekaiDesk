#include "TerminalService.h"
#include "core/SettingsStore.h"

#include <QColor>
#include <QCoreApplication>
#include <QCursor>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLinearGradient>
#include <QPainter>
#include <QPainterPath>
#include <QPen>
#include <QPointF>
#include <QProcess>
#include <QRect>
#include <QSaveFile>
#include <QScreen>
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
    QTimer::singleShot(0, this, &TerminalService::ensureAlacrittyConfig);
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
    parts << (m_hasBundledAlacritty ? QStringLiteral("Có sẵn Alacritty") : QStringLiteral("Thiếu Alacritty"));
    if (m_hasWindowsTerminal)
        parts << QStringLiteral("WT sẵn sàng");
    if (m_syncColorsEnabled)
        parts << QStringLiteral("Đồng bộ %1").arg(m_lastSyncedHex);
    else
        parts << QStringLiteral("Tắt đồng bộ màu");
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
    ps += QStringLiteral("function global:free { $os = Get-CimInstance Win32_OperatingSystem; $tot=[math]::Round($os.TotalVisibleMemorySize/1048576,0); $fre=[math]::Round($os.FreePhysicalMemory/1048576,2); $usd=[math]::Round(([math]::Round($os.TotalVisibleMemorySize/1048576,2))-$fre,2); [pscustomobject]@{Type='Mem';'Total(GB)'=$tot;'Used(GB)'=$usd;'Free(GB)'=$fre} | Format-Table -AutoSize }\n");
    ps += QStringLiteral("function global:head { $n=10; $files=@(); for($i=0;$i -lt $args.Count;$i++){ if($args[$i] -eq '-n' -and $i+1 -lt $args.Count){ $n=[int]$args[++$i] } elseif($args[$i] -match '^-(\\d+)$'){ $n=[int]$Matches[1] } else { $files+=$args[$i] } }; if($files.Count -gt 0){ Get-Content -LiteralPath $files[0] -TotalCount $n } else { @($input) | Select-Object -First $n } }\n");
    ps += QStringLiteral("function global:tail { $n=10; $files=@(); for($i=0;$i -lt $args.Count;$i++){ if($args[$i] -eq '-n' -and $i+1 -lt $args.Count){ $n=[int]$args[++$i] } elseif($args[$i] -match '^-(\\d+)$'){ $n=[int]$Matches[1] } else { $files+=$args[$i] } }; if($files.Count -gt 0){ Get-Content -LiteralPath $files[0] -Tail $n } else { @($input) | Select-Object -Last $n } }\n");
    ps += QStringLiteral("function global:wc { $l=$false;$w=$false;$c=$false;$files=@(); foreach($a in $args){ if($a -match '^-([lwc]+)$'){ if($a -match 'l'){$l=$true}; if($a -match 'w'){$w=$true}; if($a -match 'c'){$c=$true} } else { $files+=$a } }; if(-not($l -or $w -or $c)){ $l=$true;$w=$true;$c=$true }; $txt = if($files.Count -gt 0){ Get-Content -LiteralPath $files[0] -Raw } else { ($input | Out-String) }; if(-not $txt){ $txt='' }; $nl=($txt -split \"`n\").Count; $nw=([regex]::Matches($txt,'\\S+')).Count; $nc=$txt.Length; $out=@(); if($l){$out+=$nl}; if($w){$out+=$nw}; if($c){$out+=$nc}; $out -join '  ' }\n");
    ps += QStringLiteral("function global:grep { $ic=$false;$ln=$false;$rec=$false;$pos=@(); foreach($a in $args){ if($a -match '^-([inr]+)$'){ if($a -match 'i'){$ic=$true}; if($a -match 'n'){$ln=$true}; if($a -match 'r'){$rec=$true} } else { $pos+=$a } }; if($pos.Count -eq 0){ return }; $pat=$pos[0]; $p=@{Pattern=$pat;CaseSensitive=(-not $ic)}; if($pos.Count -gt 1){ $t=$pos[1]; $files=if($rec){Get-ChildItem -Path $t -Recurse -File -ErrorAction SilentlyContinue}else{Get-Item -Path $t -ErrorAction SilentlyContinue}; $res=$files | Select-String @p } else { $res=@($input) | Select-String @p }; if($ln){ $res | ForEach-Object { \"$($_.Filename):$($_.LineNumber):$($_.Line)\" } } else { $res | ForEach-Object { $_.Line } } }\n");
    ps += QStringLiteral("function global:find { $root='.'; $name='*'; for($i=0;$i -lt $args.Count;$i++){ if(($args[$i] -eq '-name' -or $args[$i] -eq '-iname') -and $i+1 -lt $args.Count){ $name=$args[++$i] } elseif($args[$i] -notmatch '^-'){ $root=$args[$i] } }; Get-ChildItem -Path $root -Filter $name -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName } }\n");
    ps += QStringLiteral("function global:fetch {\n");
    ps += QStringLiteral("    $e = [char]27\n");
    ps += QStringLiteral("    $f = [char]0x2588\n");
    ps += QStringLiteral("    $u = [char]0x2580\n");
    ps += QStringLiteral("    $d = [char]0x2584\n");
    ps += QStringLiteral("    $winW = 80\n");
    ps += QStringLiteral("    try {\n");
    ps += QStringLiteral("        if ($Host -and $Host.UI -and $Host.UI.RawUI -and $Host.UI.RawUI.WindowSize.Width -gt 0) {\n");
    ps += QStringLiteral("            $winW = [int]$Host.UI.RawUI.WindowSize.Width\n");
    ps += QStringLiteral("        } elseif ($env:COLUMNS -match '^\\d+$') {\n");
    ps += QStringLiteral("            $winW = [int]$env:COLUMNS\n");
    ps += QStringLiteral("        }\n");
    ps += QStringLiteral("    } catch {}\n");
    ps += QStringLiteral("    $clipText = {\n");
    ps += QStringLiteral("        param([string]$s, [int]$maxLen)\n");
    ps += QStringLiteral("        if (-not $s -or $maxLen -le 0) { return '' }\n");
    ps += QStringLiteral("        if ($s.Length -le $maxLen) { return $s }\n");
    ps += QStringLiteral("        if ($maxLen -le 3) { return $s.Substring(0, $maxLen) }\n");
    ps += QStringLiteral("        return $s.Substring(0, $maxLen - 3) + '...'\n");
    ps += QStringLiteral("    }\n");
    ps += QStringLiteral("    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue\n");
    ps += QStringLiteral("    $cpuRaw = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty Name\n");
    ps += QStringLiteral("    $cpuFull = if ($cpuRaw) { ($cpuRaw -replace '\\(R\\)|\\(TM\\)|\\bCPU\\b', '' -replace '\\s+', ' ').Trim() } else { 'Unknown' }\n");
    ps += QStringLiteral("    $gpuRaw = (Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'Basic|Virtual' } | Select-Object -First 1 -ExpandProperty Name)\n");
    ps += QStringLiteral("    $gpuFull = if ($gpuRaw) { ($gpuRaw -replace '\\s+', ' ').Trim() } else { 'Unknown' }\n");
    ps += QStringLiteral("    $usedGb = if ($os) { [math]::Round(($os.TotalVisibleMemorySize - $os.FreePhysicalMemory)/1048576, 1) } else { '?' }\n");
    ps += QStringLiteral("    $totGb  = if ($os) { $g = [math]::Round($os.TotalVisibleMemorySize/1048576, 0); if ($g -ge 1) { $g } else { [math]::Round($os.TotalVisibleMemorySize/1048576, 1) } } else { '?' }\n");
    ps += QStringLiteral("    $osFull = if ($os) { ($os.Caption -replace '^Microsoft\\s+', '').Trim() } else { 'Windows' }\n");
    ps += QStringLiteral("    $upFull = if ($os -and $os.LastBootUpTime) { $ts = (Get-Date) - $os.LastBootUpTime; \"$($ts.Days)d $($ts.Hours)h $($ts.Minutes)m\" } else { '?' }\n");
    ps += QStringLiteral("    $shFull = \"ps $($PSVersionTable.PSVersion)\"\n");
    ps += QStringLiteral("    $hdrFull = \"$env:USERNAME@$env:COMPUTERNAME\"\n");
    ps += QStringLiteral("    $ramFull = \"$usedGb / $totGb GB\"\n");
    ps += QStringLiteral("    $art = @(\n");
    ps += QStringLiteral("        \"          $e[38;2;40;40;40m$d$e[38;2;32;32;32;48;2;68;72;68m$u$e[38;2;84;84;84;48;2;48;44;40m$u$e[38;2;32;32;32;48;2;32;124;112m$u$e[49;38;2;80;180;164m$d$e[38;2;80;184;168m$d$e[38;2;28;128;112m$d$e[38;2;96;204;180m$d$e[38;2;96;204;176m$d$e[38;2;72;180;160m$d$e[38;2;32;44;44m$d$e[38;2;32;36;36m$d$e[39m                \",\n");
    ps += QStringLiteral("        \"         $e[38;2;60;144;128m$d$e[38;2;72;64;64;48;2;100;212;184m$u$e[38;2;32;128;116;48;2;96;208;184m$u$e[38;2;84;196;168;48;2;100;216;188m$u$e[38;2;36;128;124;48;2;88;196;172m$u$e[38;2;76;176;164;48;2;84;196;176m$u$e[38;2;72;176;164;48;2;104;196;176m$u$e[38;2;68;180;164;48;2;48;60;60m$u$e[38;2;76;180;168;48;2;84;76;80m$u$e[38;2;72;180;164;48;2;76;144;132m$u$e[38;2;72;176;160;48;2;84;196;172m$u$e[38;2;72;180;164;48;2;100;212;184m$u$e[38;2;72;180;160m$u$e[38;2;52;160;140;48;2;100;216;184m$u$e[38;2;32;32;40;48;2;40;136;132m$u$e[49;38;2;56;60;64m$d$e[38;2;64;64;64m$d$e[38;2;60;60;64m$d$e[39m           \",\n");
    ps += QStringLiteral("        \"       $e[38;2;108;208;180m$d$e[38;2;120;204;184;48;2;148;232;212m$u$e[38;2;96;212;184;48;2;120;216;196m$u$e[48;2;100;204;180m$u$e[38;2;96;208;180;48;2;96;208;180m$u$e[38;2;100;212;184;48;2;96;212;184m$u$e[38;2;96;212;184;48;2;100;212;184m$u$e[38;2;96;208;180;48;2;96;208;180m$u$e[38;2;100;212;184;48;2;100;208;184m$u$e[38;2;96;208;180;48;2;96;208;180m$u$e[38;2;116;200;176m$u$e[38;2;76;76;76;48;2;120;204;184m$u$e[38;2;68;64;72;48;2;72;68;72m$u$e[38;2;96;204;180;48;2;64;72;80m$u$e[38;2;72;180;160;48;2;80;176;168m$u$e[38;2;76;184;168;48;2;64;120;108m$u$e[38;2;52;72;76;48;2;36;36;40m$u$e[38;2;32;32;32;48;2;72;72;72m$u$e[38;2;52;52;56;48;2;48;96;116m$u$e[38;2;36;36;36;48;2;32;40;48m$u$e[49;38;2;40;36;40m$f$e[39m          \",\n");
    ps += QStringLiteral("        \"      $e[38;2;20;52;40;48;2;116;216;192m$u$e[38;2;144;232;212;48;2;96;208;180m$u$e[38;2;152;232;216;48;2;148;236;216m$u$e[48;2;124;216;196m$u$e[38;2;96;208;180;48;2;92;204;176m$u$e[38;2;96;204;180;48;2;48;128;124m$u$e[38;2;84;192;168;48;2;80;196;172m$u$e[38;2;100;204;180;48;2;152;232;216m$u$e[38;2;96;208;184;48;2;80;180;168m$u$e[38;2;116;216;192;48;2;84;196;172m$u$e[38;2;96;208;180;48;2;148;232;216m$u$e[38;2;100;204;180;48;2;152;236;216m$u$e[38;2;104;204;180;48;2;148;232;212m$u$e[38;2;0;40;32;48;2;156;232;216m$u$e[38;2;76;76;76;48;2;52;40;48m$u$e[38;2;60;72;80;48;2;36;40;40m$u$e[38;2;48;52;48;48;2;44;64;76m$u$e[38;2;40;40;40;48;2;44;44;44m$u$e[38;2;44;88;96;48;2;40;40;48m$u$e[38;2;40;128;128;48;2;44;104;116m$u$e[38;2;100;208;184;48;2;104;212;188m$u$e[38;2;92;208;188;48;2;100;212;184m$u$e[49;38;2;28;132;144m$f$e[39m         \",\n");
    ps += QStringLiteral("        \"     $e[38;2;32;44;44m$d$e[38;2;100;208;184;48;2;32;132;120m$u$e[38;2;96;204;180;48;2;100;208;188m$u$e[38;2;144;236;216;48;2;96;212;180m$u$e[38;2;100;212;184;48;2;80;180;156m$u$e[38;2;64;188;156;48;2;200;108;112m$u$e[38;2;212;92;108;48;2;252;208;196m$u$e[38;2;80;192;168;48;2;192;192;184m$u$e[38;2;104;204;180;48;2;96;212;184m$u$e[38;2;80;180;160;48;2;80;180;164m$u$e[38;2;60;152;148;48;2;244;192;176m$u$e[38;2;152;236;216;48;2;128;156;136m$u$e[38;2;148;232;212;48;2;144;232;216m$u$e[38;2;144;236;216;48;2;96;208;180m$u$e[38;2;148;236;212;48;2;100;208;180m$u$e[38;2;92;208;180;48;2;100;208;184m$u$e[38;2;44;36;36;48;2;20;48;44m$u$e[38;2;64;104;108;48;2;52;48;48m$u$e[38;2;36;36;36;48;2;16;44;44m$u$e[38;2;36;40;40;48;2;40;40;40m$u$e[38;2;48;80;88;48;2;56;52;56m$u$e[38;2;100;204;180;48;2;96;208;180m$u$e[38;2;72;180;156;48;2;72;180;164m$u$e[38;2;72;184;176;48;2;64;184;180m$u$e[49;38;2;32;40;48m$f$e[39m        \",\n");
    ps += QStringLiteral("        \"     $e[38;2;40;44;48;48;2;32;40;44m$u$e[38;2;40;132;128;48;2;36;132;128m$u$e[38;2;100;208;184;48;2;96;208;184m$u$e[38;2;96;216;184;48;2;92;208;172m$u$e[38;2;72;172;160;48;2;148;148;148m$u$e[38;2;244;180;180;48;2;252;168;164m$u$e[38;2;132;116;104;48;2;252;172;168m$u$e[38;2;196;220;204;48;2;252;208;192m$u$e[38;2;100;208;180;48;2;68;184;160m$u$e[38;2;84;180;164;48;2;80;180;164m$u$e[38;2;248;200;188;48;2;240;196;188m$u$e[38;2;248;208;192;48;2;236;212;196m$u$e[38;2;208;188;176;48;2;248;212;200m$u$e[38;2;4;72;52;48;2;184;112;120m$u$e[38;2;104;212;188;48;2;92;208;180m$u$e[38;2;96;212;180;48;2;96;208;180m$u$e[38;2;116;204;184;48;2;96;204;184m$u$e[38;2;48;52;48;48;2;48;52;48m$u$e[38;2;32;100;108;48;2;68;72;72m$u$e[38;2;44;44;44;48;2;40;84;100m$u$e[38;2;48;44;40;48;2;76;156;148m$u$e[38;2;96;208;184;48;2;96;208;180m$u$e[38;2;100;208;188;48;2;100;208;184m$u$e[38;2;64;184;180;48;2;60;180;180m$u$e[49;38;2;52;112;112m$f$e[39m        \",\n");
    ps += QStringLiteral("        \"     $e[38;2;32;40;44;48;2;52;52;52m$u$e[49;38;2;44;44;44m$u$e[38;2;92;208;180;48;2;104;212;176m$u$e[38;2;96;208;184;48;2;100;208;188m$u$e[38;2;60;116;104;48;2;48;120;112m$u$e[38;2;20;52;44;48;2;20;56;44m$u$e[38;2;60;64;44;48;2;20;64;52m$u$e[38;2;252;212;196;48;2;252;216;200m$u$e[38;2;92;164;140;48;2;252;212;196m$u$e[38;2;80;176;164;48;2;164;176;160m$u$e[38;2;240;172;164;48;2;68;80;68m$u$e[38;2;236;176;168;48;2;20;64;48m$u$e[38;2;236;176;172;48;2;20;60;48m$u$e[38;2;228;224;212;48;2;28;60;48m$u$e[38;2;96;208;180;48;2;88;184;160m$u$e[48;2;88;200;180m$u$e[38;2;100;208;184;48;2;104;216;192m$u$e[38;2;72;68;68;48;2;56;56;60m$u$e[38;2;40;40;40;48;2;48;48;48m$u$e[38;2;32;88;104;48;2;40;96;112m$u$e[38;2;72;156;152;48;2;84;168;164m$u$e[38;2;96;208;180;48;2;104;212;184m$u$e[48;2;100;216;188m$u$e[38;2;64;180;180;48;2;76;188;172m$u$e[49;38;2;76;184;176m$f$e[39m        \",\n");
    ps += QStringLiteral("        \"       $e[38;2;76;180;152;48;2;28;44;36m$u$e[38;2;96;212;184;48;2;76;180;164m$u$e[38;2;56;112;104;48;2;116;144;136m$u$e[38;2;16;48;40;48;2;252;248;248m$u$e[38;2;8;60;44;48;2;76;64;56m$u$e[38;2;252;192;180;48;2;252;180;172m$u$e[38;2;248;192;180;48;2;248;176;168m$u$e[38;2;252;212;196;48;2;248;172;168m$u$e[38;2;176;180;164;48;2;236;208;200m$u$e[38;2;12;56;44;48;2;20;48;44m$u$e[38;2;12;52;40;48;2;12;56;40m$u$e[38;2;12;48;40;48;2;8;40;36m$u$e[38;2;88;176;160;48;2;80;168;152m$u$e[38;2;76;180;172;48;2;44;168;184m$u$e[38;2;72;184;172;48;2;48;164;180m$u$e[38;2;44;44;44;48;2;48;48;48m$u$e[38;2;40;40;40;48;2;40;40;40m$u$e[38;2;36;88;104;48;2;36;88;104m$u$e[38;2;92;204;180;48;2;92;204;180m$u$e[38;2;96;212;184;48;2;96;208;180m$u$e[38;2;100;212;184;48;2;96;212;184m$u$e[38;2;84;196;172;48;2;80;192;168m$u$e[49;38;2;72;180;164m$f$e[39m        \",\n");
    ps += QStringLiteral("        \"       $e[38;2;28;32;28m$u$e[38;2;44;164;180;48;2;12;68;76m$u$e[38;2;132;136;136;48;2;64;136;144m$u$e[38;2;252;176;168;48;2;216;124;132m$u$e[38;2;252;192;180;48;2;252;204;192m$u$e[38;2;244;192;180;48;2;252;212;196m$u$e[48;2;152;76;80m$u$e[38;2;248;192;184;48;2;248;216;192m$u$e[38;2;252;192;184;48;2;252;208;192m$u$e[38;2;32;40;28;48;2;252;188;176m$u$e[38;2;32;40;24;48;2;252;224;212m$u$e[38;2;40;32;16;48;2;252;172;164m$u$e[38;2;100;168;156;48;2;104;168;156m$u$e[38;2;40;164;180;48;2;52;168;192m$u$e[38;2;84;160;176;48;2;44;96;116m$u$e[38;2;32;52;56;48;2;44;100;116m$u$e[49;38;2;28;88;108m$u$e[38;2;32;28;28m$u$e[38;2;92;204;176;48;2;100;212;184m$u$e[38;2;96;208;180;48;2;96;208;180m$u$e[38;2;100;212;184;48;2;100;212;184m$u$e[38;2;84;192;168;48;2;84;196;172m$u$e[38;2;72;180;164;48;2;72;180;168m$u$e[49;38;2;40;40;44m$f$e[39m       \",\n");
    ps += QStringLiteral("        \"        $e[38;2;24;36;44m$u$e[38;2;56;148;160;48;2;40;64;72m$u$e[38;2;32;40;32;48;2;32;132;140m$u$e[38;2;32;88;100;48;2;36;36;48m$u$e[38;2;224;128;136;48;2;40;96;108m$u$e[38;2;208;100;104;48;2;104;116;136m$u$e[38;2;252;216;200;48;2;92;76;92m$u$e[38;2;252;204;192;48;2;168;52;60m$u$e[38;2;216;100;104;48;2;160;48;60m$u$e[38;2;228;96;104;48;2;80;80;96m$u$e[38;2;44;36;36;48;2;32;24;32m$u$e[38;2;80;184;176;48;2;96;176;164m$u$e[38;2;40;164;176;48;2;40;40;44m$u$e[38;2;36;84;104;48;2;24;24;24m$u$e[49m$e[39m  $e[38;2;24;40;44;48;2;16;40;40m$u$e[38;2;100;212;184;48;2;96;212;180m$u$e[38;2;96;208;180;48;2;96;208;184m$u$e[48;2;96;208;180m$u$e[38;2;84;192;168;48;2;84;196;172m$u$e[38;2;72;180;164;48;2;72;180;164m$u$e[49;38;2;40;36;36m$f$e[39m       \",\n");
    ps += QStringLiteral("        \"         $e[38;2;36;80;80;48;2;52;96;88m$u$e[38;2;32;132;136;48;2;84;188;184m$u$e[38;2;40;96;112;48;2;36;88;104m$u$e[38;2;32;104;112;48;2;108;92;108m$u$e[38;2;160;168;172;48;2;32;124;124m$u$e[38;2;88;204;196;48;2;92;208;180m$u$e[38;2;84;192;164;48;2;84;192;172m$u$e[38;2;116;208;188;48;2;104;108;128m$u$e[38;2;84;120;128;48;2;108;204;180m$u$e[38;2;104;124;144;48;2;236;196;192m$u$e[49m$e[39m     $e[38;2;28;44;44;48;2;76;180;160m$u$e[38;2;100;216;188;48;2;96;212;184m$u$e[38;2;100;212;184;48;2;96;208;180m$u$e[48;2;96;212;184m$u$e[38;2;84;196;172;48;2;84;192;172m$u$e[38;2;76;184;168;48;2;72;180;164m$u$e[49;38;2;44;40;40m$f$e[39m       \",\n");
    ps += QStringLiteral("        \"         $e[38;2;48;100;88;48;2;100;212;184m$u$e[38;2;76;184;164;48;2;76;184;164m$u$e[38;2;32;124;116;48;2;64;48;56m$u$e[38;2;208;128;136;48;2;140;136;152m$u$e[38;2;176;172;168;48;2;116;196;176m$u$e[38;2;72;180;164;48;2;76;180;160m$u$e[38;2;72;124;132;48;2;100;132;132m$u$e[38;2;180;168;164;48;2;180;172;176m$u$e[38;2;156;52;56;48;2;168;44;56m$u$e[38;2;248;220;200;48;2;252;188;176m$u$e[38;2;48;24;24;48;2;24;28;20m$u$e[49m$e[39m    $e[38;2;92;208;180;48;2;96;208;180m$u$e[38;2;100;212;184;48;2;100;212;184m$u$e[38;2;100;208;180;48;2;96;208;180m$u$e[38;2;100;212;184m$u$e[38;2;80;188;172;48;2;76;180;168m$u$e[38;2;72;180;168;48;2;72;176;164m$u$e[49;38;2;20;40;36m$f$e[39m       \",\n");
    ps += QStringLiteral("        \"        $e[38;2;48;48;48;48;2;100;200;172m$u$e[38;2;104;216;188;48;2;84;184;168m$u$e[38;2;36;136;132;48;2;44;48;60m$u$e[38;2;64;56;64;48;2;52;44;52m$u$e[38;2;124;124;148;48;2;100;152;148m$u$e[38;2;104;216;184;48;2;96;212;184m$u$e[38;2;100;212;188;48;2;100;208;180m$u$e[38;2;108;104;124;48;2;116;120;140m$u$e[38;2;128;124;140;48;2;116;116;136m$u$e[38;2;56;160;140;48;2;76;68;76m$u$e[38;2;100;196;184;48;2;104;88;88m$u$e[38;2;60;80;88;48;2;56;44;52m$u$e[49;38;2;40;36;36m$d$e[39m  $e[38;2;44;52;52;48;2;32;40;40m$u$e[38;2;100;212;184;48;2;96;208;180m$u$e[38;2;104;216;188;48;2;100;212;184m$u$e[38;2;100;212;184;48;2;96;208;180m$u$e[48;2;96;208;184m$u$e[38;2;60;164;160;48;2;48;152;148m$u$e[38;2;72;184;168;48;2;72;180;164m$u$e[49;38;2;80;180;164m$f$e[39m       \",\n");
    ps += QStringLiteral("        \"      $e[38;2;32;68;56m$d$e[38;2;28;48;44;48;2;108;196;184m$u$e[38;2;96;204;180;48;2;32;132;116m$u$e[38;2;64;104;104;48;2;104;100;96m$u$e[38;2;64;52;56;48;2;124;116;140m$u$e[38;2;172;172;168;48;2;16;56;52m$u$e[38;2;100;212;184;48;2;96;212;184m$u$e[48;2;100;212;184m$u$e[38;2;104;208;192;48;2;44;132;128m$u$e[38;2;136;132;148;48;2;144;140;140m$u$e[38;2;116;112;124;48;2;188;176;176m$u$e[38;2;96;88;88;48;2;96;92;88m$u$e[38;2;100;92;88;48;2;100;92;92m$u$e[48;2;100;92;88m$u$e[38;2;60;48;56;48;2;84;72;80m$u$e[49;38;2;36;32;36m$d$e[39m $e[38;2;32;40;40;48;2;40;44;48m$u$e[38;2;100;212;184;48;2;76;188;164m$u$e[38;2;96;204;180;48;2;100;208;184m$u$e[38;2;104;204;180;48;2;152;232;216m$u$e[38;2;100;212;184;48;2;148;240;220m$u$e[38;2;52;160;152;48;2;100;216;188m$u$e[38;2;76;180;168;48;2;32;128;152m$u$e[38;2;88;180;172;48;2;76;180;184m$u$e[49;38;2;44;44;44m$d$e[39m      \",\n");
    ps += QStringLiteral("        \"$e[38;2;32;28;32m$d$e[38;2;36;36;36m$d$e[39m $e[38;2;104;172;160m$d$e[38;2;24;24;24;48;2;100;208;180m$u$e[38;2;108;216;184;48;2;72;180;172m$u$e[38;2;20;100;96;48;2;40;52;64m$u$e[38;2;164;232;224;48;2;92;212;184m$u$e[38;2;40;56;60;48;2;100;84;84m$u$e[38;2;52;56;68;48;2;92;84;88m$u$e[38;2;32;40;40;48;2;100;204;176m$u$e[38;2;96;212;184;48;2;96;208;180m$u$e[48;2;96;212;180m$u$e[38;2;100;212;184;48;2;24;132;116m$u$e[38;2;68;88;96;48;2;76;84;100m$u$e[38;2;184;176;172;48;2;152;156;156m$u$e[38;2;88;80;92;48;2;108;104;116m$u$e[38;2;96;88;88;48;2;92;88;84m$u$e[38;2;100;92;88;48;2;100;92;88m$u$u$u$e[38;2;80;72;76;48;2;100;88;88m$u$e[49;38;2;68;56;64m$d$e[38;2;36;44;44;48;2;60;44;56m$u$e[38;2;76;180;168;48;2;28;128;120m$u$e[38;2;96;208;180;48;2;76;184;168m$u$e[38;2;144;232;212;48;2;148;232;212m$u$e[38;2;148;236;216m$u$e[38;2;100;212;184;48;2;92;212;180m$u$e[38;2;28;132;140;48;2;96;208;180m$u$e[38;2;32;128;148;48;2;28;124;140m$u$e[49;38;2;44;128;144m$f$e[39m      \",\n");
    ps += QStringLiteral("        \"$e[38;2;80;76;80;48;2;80;76;80m$u$e[38;2;124;120;120;48;2;80;68;76m$u$e[38;2;104;100;92;48;2;100;92;88m$u$e[38;2;92;80;80;48;2;104;96;92m$u$e[38;2;84;76;76;48;2;96;88;88m$u$e[38;2;80;72;76;48;2;104;96;92m$u$e[38;2;84;76;80;48;2;100;96;88m$u$e[38;2;32;104;100;48;2;36;92;88m$u$e[38;2;36;68;64;48;2;88;212;184m$u$e[38;2;108;96;96;48;2;108;156;144m$u$e[38;2;148;224;216;48;2;100;88;88m$u$e[38;2;140;228;216;48;2;104;92;96m$u$e[38;2;88;184;176;48;2;84;80;84m$u$e[38;2;64;56;72;48;2;64;48;60m$u$e[38;2;72;116;120;48;2;60;52;64m$u$e[38;2;120;156;160;48;2;52;52;60m$u$e[38;2;112;112;144;48;2;80;180;164m$u$e[38;2;80;76;80;48;2;80;68;76m$u$e[38;2;100;92;92;48;2;100;92;92m$u$e[48;2;100;92;88m$u$u$e[38;2;104;92;92;48;2;96;88;84m$u$e[38;2;72;60;68;48;2;80;72;80m$u$e[38;2;64;52;60;48;2;104;100;100m$u$e[38;2;52;84;100;48;2;64;48;60m$u$e[38;2;88;188;176;48;2;60;64;68m$u$e[38;2;76;184;168;48;2;84;180;164m$u$e[38;2;132;232;208;48;2;76;180;168m$u$e[38;2;100;212;184;48;2;100;212;184m$u$e[38;2;104;212;188;48;2;76;184;160m$u$e[38;2;96;208;184;48;2;96;212;184m$u$e[38;2;52;148;156;48;2;100;212;184m$u$e[38;2;32;132;148;48;2;104;212;196m$u$e[49;38;2;24;128;140m$d$e[38;2;24;32;28m$d$e[39m   \",\n");
    ps += QStringLiteral("        \"$e[38;2;80;72;80;48;2;80;76;80m$u$e[38;2;80;72;76;48;2;96;88;88m$u$e[38;2;64;48;60;48;2;64;48;60m$u$e[38;2;84;68;80;48;2;60;48;60m$u$e[38;2;80;68;76;48;2;56;44;56m$u$e[48;2;60;44;56m$u$e[38;2;84;72;80;48;2;60;48;60m$u$e[38;2;60;44;56;48;2;48;44;48m$u$e[38;2;148;52;72;48;2;32;28;32m$u$e[38;2;44;92;108;48;2;32;36;40m$u$e[38;2;100;204;180;48;2;32;32;32m$u$e[38;2;112;204;176;48;2;92;88;84m$u$e[38;2;104;96;96;48;2;104;96;92m$u$e[38;2;96;92;88;48;2;96;88;84m$u$e[38;2;96;92;92;48;2;96;88;88m$u$e[38;2;56;100;100;48;2;68;68;80m$u$e[38;2;64;48;60;48;2;24;60;68m$u$e[38;2;36;124;116;48;2;56;84;96m$u$e[38;2;96;88;88;48;2;76;68;72m$u$e[48;2;96;88;84m$u$e[38;2;96;88;84;48;2;100;92;96m$u$e[38;2;100;92;88;48;2;96;88;88m$u$e[38;2;84;76;84m$u$e[38;2;96;88;84m$u$e[38;2;84;72;80;48;2;100;88;92m$u$e[38;2;72;56;68;48;2;68;52;64m$u$e[38;2;60;48;60;48;2;56;44;56m$u$e[38;2;32;92;100;48;2;32;88;104m$u$e[38;2;80;184;168;48;2;76;184;168m$u$e[38;2;100;208;188;48;2;72;180;164m$u$e[38;2;72;180;164m$u$e[38;2;76;188;164;48;2;76;180;164m$u$e[38;2;92;204;180;48;2;72;180;164m$u$e[38;2;96;212;180;48;2;76;180;164m$u$e[38;2;92;212;184;48;2;100;212;188m$u$e[38;2;8;48;40;48;2;100;212;184m$u$e[49;38;2;72;176;156m$d$e[39m \",\n");
    ps += QStringLiteral("        \" $e[38;2;56;52;56m$u$e[38;2;60;52;56m$u$e[38;2;60;56;60m$u$e[39m       $e[38;2;104;92;92;48;2;96;88;84m$u$e[38;2;112;104;100;48;2;104;96;92m$u$e[38;2;104;96;92;48;2;96;88;84m$u$e[48;2;76;68;76m$u$e[38;2;80;64;80;48;2;68;56;64m$u$e[38;2;136;80;92;48;2;24;32;24m$u$e[49;38;2;52;76;80m$u$e[38;2;92;68;80;48;2;120;208;184m$u$e[38;2;100;92;92;48;2;100;92;88m$u$e[38;2;104;100;92;48;2;72;68;68m$u$e[38;2;104;96;96;48;2;120;116;112m$u$e[38;2;108;100;96;48;2;104;96;92m$u$e[38;2;104;96;92;48;2;100;92;88m$u$e[38;2;84;72;76;48;2;100;92;96m$u$e[38;2;96;96;88;48;2;84;148;132m$u$e[38;2;88;152;140;48;2;16;36;40m$u$e[49;38;2;40;100;112m$u$e[38;2;60;156;152m$u$e[38;2;72;184;164;48;2;40;40;44m$u$e[38;2;76;184;164;48;2;36;36;40m$u$e[49;38;2;80;184;172m$u$e[38;2;64;100;96m$u$e[38;2;64;96;96m$u$e[38;2;68;104;104m$u$e[38;2;68;104;100m$u$e[38;2;72;180;164;48;2;36;40;44m$u$e[49;38;2;64;108;100m$f$e[0m\",\n");
    ps += QStringLiteral("        \"           $e[38;2;100;88;88;48;2;28;28;32m$u$e[38;2;104;96;96;48;2;104;104;100m$u$e[38;2;100;92;92;48;2;100;96;92m$u$e[38;2;76;68;68;48;2;60;56;56m$u$e[49;38;2;68;56;64m$u$e[39m  $e[38;2;28;40;40m$u$e[38;2;92;208;176m$u$e[38;2;88;92;88;48;2;28;40;32m$u$e[38;2;52;52;60;48;2;32;36;36m$u$e[38;2;60;56;68;48;2;36;36;40m$u$e[38;2;56;52;68;48;2;36;36;36m$u$e[49;38;2;68;156;168m$u$e[38;2;48;48;44m$u$e[39m            \"\n");
    ps += QStringLiteral("    )\n");
    ps += QStringLiteral("    $sideBySide = ($winW -ge 70)\n");
    ps += QStringLiteral("    $leftPad = if ($winW -ge 88) { '  ' } else { ' ' }\n");
    ps += QStringLiteral("    $midGap = if ($winW -ge 84) { '   ' } else { '  ' }\n");
    ps += QStringLiteral("    $infoBudget = if ($sideBySide) { [math]::Max(18, $winW - $leftPad.Length - 38 - $midGap.Length - 1) } else { [math]::Max(16, $winW - 3) }\n");
    ps += QStringLiteral("    $valMax = [math]::Max(10, $infoBudget - 5)\n");
    ps += QStringLiteral("    $hdrTxt = & $clipText $hdrFull $infoBudget\n");
    ps += QStringLiteral("    $sepLen = [math]::Max(4, [math]::Min([math]::Min(20, $hdrTxt.Length), $infoBudget))\n");
    ps += QStringLiteral("    $sepTxt = '-' * $sepLen\n");
    ps += QStringLiteral("    $osTxt  = & $clipText $osFull $valMax\n");
    ps += QStringLiteral("    $shTxt  = & $clipText $shFull $valMax\n");
    ps += QStringLiteral("    $upTxt  = & $clipText $upFull $valMax\n");
    ps += QStringLiteral("    $cpuTxt = & $clipText $cpuFull $valMax\n");
    ps += QStringLiteral("    $gpuTxt = & $clipText $gpuFull $valMax\n");
    ps += QStringLiteral("    $ramTxt = & $clipText $ramFull $valMax\n");
    ps += QStringLiteral("    $swUnit = if ($infoBudget -ge 24) { \"$f$f\" } else { \"$f\" }\n");
    ps += QStringLiteral("    $swSep  = if ($infoBudget -ge 24) { ' ' } else { '' }\n");
    ps += QStringLiteral("    $swLine = \"$e[38;2;49;50;68m$swUnit$swSep$e[38;2;243;139;168m$swUnit$swSep$e[38;2;166;227;161m$swUnit$swSep$e[38;2;249;226;175m$swUnit$swSep$e[38;2;137;180;250m$swUnit$swSep$e[38;2;203;166;247m$swUnit$swSep$e[38;2;57;197;187m$swUnit$swSep$e[38;2;205;214;244m$swUnit$e[0m\"\n");
    ps += QStringLiteral("    $infoRows = @(\n");
    ps += QStringLiteral("        \"$e[38;2;57;197;187m$hdrTxt$e[0m\",\n");
    ps += QStringLiteral("        \"$e[38;2;108;112;134m$sepTxt$e[0m\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mos   $e[0m$osTxt\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250msh   $e[0m$shTxt\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mup   $e[0m$upTxt\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mcpu  $e[0m$cpuTxt\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mgpu  $e[0m$gpuTxt\",\n");
    ps += QStringLiteral("        \"$e[38;2;137;180;250mram  $e[0m$ramTxt\",\n");
    ps += QStringLiteral("        \"\",\n");
    ps += QStringLiteral("        $swLine\n");
    ps += QStringLiteral("    )\n");
    ps += QStringLiteral("    Write-Host ''\n");
    ps += QStringLiteral("    if ($sideBySide) {\n");
    ps += QStringLiteral("        $info = @(\"\", \"\", \"\", \"\") + $infoRows\n");
    ps += QStringLiteral("        for ($i = 0; $i -lt $art.Count; $i++) {\n");
    ps += QStringLiteral("            $r = if ($i -lt $info.Count) { $info[$i] } else { '' }\n");
    ps += QStringLiteral("            Write-Host \"$leftPad$($art[$i])$midGap$r\"\n");
    ps += QStringLiteral("        }\n");
    ps += QStringLiteral("    } else {\n");
    ps += QStringLiteral("        if ($winW -ge 40) {\n");
    ps += QStringLiteral("            $artPad = ' ' * [math]::Max(0, [math]::Floor(($winW - 38) / 2))\n");
    ps += QStringLiteral("            foreach ($a in $art) { Write-Host \"$artPad$a\" }\n");
    ps += QStringLiteral("            Write-Host ''\n");
    ps += QStringLiteral("        }\n");
    ps += QStringLiteral("        foreach ($r in $infoRows) { Write-Host \"  $r\" }\n");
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

    QScreen* screen = QGuiApplication::screenAt(QCursor::pos());
    if (!screen)
        screen = QGuiApplication::primaryScreen();
    const QRect avail = screen ? screen->availableGeometry() : QRect(0, 0, 1280, 720);
    const int scrW = std::max(640, avail.width());
    const int scrH = std::max(480, avail.height());

    // Scale font, padding & grid dimensions cleanly across laptop 768p/864p, 1080p, 2K & 4K.
    double fontPt = 11.0;
    int padX = 18;
    int padY = 14;
    int targetCols = 102;
    int targetLines = 28;
    if (scrW < 1160 || scrH < 680) {
        fontPt = 9.5;
        padX = 12;
        padY = 10;
        targetCols = 90;
        targetLines = 24;
    } else if (scrW < 1460 || scrH < 800) {
        fontPt = 10.0;
        padX = 14;
        padY = 11;
        targetCols = 94;
        targetLines = 26;
    } else if (scrW < 1800 || scrH < 960) {
        fontPt = 10.5;
        padX = 16;
        padY = 12;
        targetCols = 98;
        targetLines = 27;
    } else if (scrW >= 2250 && scrH >= 1200) {
        fontPt = 11.5;
        padX = 20;
        padY = 15;
        targetCols = 110;
        targetLines = 32;
    }

    const double cellW = fontPt * 1.3333 * 0.62;
    const double cellH = fontPt * 1.3333 * 1.48;
    const int maxFitCols = std::max(64, static_cast<int>(std::floor((scrW * 0.82 - padX * 2 - 28.0) / cellW)));
    const int maxFitLines = std::max(18, static_cast<int>(std::floor((scrH * 0.78 - padY * 2 - 58.0) / cellH)));
    const int cols = std::clamp(targetCols, 64, maxFitCols);
    const int rows = std::clamp(targetLines, 18, maxFitLines);

    QString toml;
    toml += QStringLiteral("# Auto-generated by SekaiDesk (Linux Clean defaults)\n");
    toml += QStringLiteral("# Override any setting inside alacritty.toml\n\n");
    toml += QStringLiteral("[window]\n");
    toml += QStringLiteral("decorations = \"%1\"\n").arg(m_borderless ? QStringLiteral("None") : QStringLiteral("Full"));
    toml += QStringLiteral("opacity = 0.88\n");
    toml += QStringLiteral("blur = true\n");
    toml += QStringLiteral("dimensions = { columns = %1, lines = %2 }\n").arg(cols).arg(rows);
    toml += QStringLiteral("padding = { x = %1, y = %2 }\n").arg(padX).arg(padY);
    toml += QStringLiteral("dynamic_padding = true\n");
    toml += QStringLiteral("title = \" \"\n");
    toml += QStringLiteral("dynamic_title = false\n\n");
    toml += QStringLiteral("[font]\n");
    toml += QStringLiteral("size = %1\n\n").arg(fontPt, 0, 'f', 1);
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
