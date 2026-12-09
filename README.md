<div align="center">

<a href="README.md"><img src="https://img.shields.io/badge/🇺🇸_English-ACTIVE-06B6D4?style=for-the-badge" alt="English"></a>
<a href="README.vi.md"><img src="https://img.shields.io/badge/🇻🇳_Tiếng_Việt-Switch-F43F5E?style=for-the-badge" alt="Tiếng Việt"></a>

# ✨ SekaiDesk

**Desktop ricing for Windows 10 & 11 people who want Linux vibes without actually installing Linux.**

[![OS](https://img.shields.io/badge/OS-Win10_%2F_11_%28not_Arch_btw%29-0078D6?style=for-the-badge)](#requirements)
[![Engine](https://img.shields.io/badge/Electron-0%25_%28Qt_6.8_%2B_C%2B%2B20%29-41CD52?style=for-the-badge&logo=qt&logoColor=white)](#what-you-actually-get)
[![Cert](https://img.shields.io/badge/Code_Signing-%240_%28In_This_Economy%3F%29-EC4899?style=for-the-badge)](#installation)
[![Sanity](https://img.shields.io/badge/Sanity-Not_Included-F59E0B?style=for-the-badge)](#why-do-you-need-this)

<img src="assets/shot-desktop-hero.png" alt="SekaiDesk Desktop Hero" width="100%">

<sub>Look, it's Windows. You didn't have to compile a single Wayland compositor at 3 AM.</sub>

</div>

<img src="assets/divider.svg" alt="" width="100%">

## 🤔 Why Do You Need This?

Because:
1. **You love Linux rices, but need `.exe`s to live:** You saw Hyprland / Material You setups on `r/unixporn`, installed Linux for 3 days, hit kernel anti-cheat walls, missed double-clicking `.exe` files, and crawled right back to Windows.
2. **Rainmeter setup takes forever:** Hunting 12 separate `.rmskin` packs on DeviantArt and editing `.ini` pixel coordinates by hand feels like unpaid sysadmin work.
3. **Direct Linux dotfile ports on Windows feel scuffed:** Trying to force Wayland/Quickshell configs (`ii` forks) through compatibility wrappers can turn into multi-folder setups, random Defender quarantines, and glyph glitches — SekaiDesk is written natively for **Windows Win32 + Qt 6.8** from day one, shipped as one cohesive shell.
4. **B r o k e 💀:** No MacBook money, no paid Dock apps, `$0` budget. Free and open-source.

<img src="assets/divider.svg" alt="" width="100%">

## 📸 Okay Show Me First

<table>
<tr>
<td width="50%" valign="top">
<img src="assets/shot-quick-panel.png" width="100%">
<b>2.5D Smartphone Control Center (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>A</kbd>)</b> — Wi-Fi, Bluetooth, Brightness, Volume sliders, Media controls &amp; notifications in one pop-up phone.
</td>
<td width="50%" valign="top">
<img src="assets/shot-settings-phone.png" width="100%">
<b>Flip It Sideways for Settings</b> — Rotate the phone landscape for themes, bar/dock layout, hotkeys, Win11 tray hook &amp; presets.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="assets/shot-m3-desktop.jpg" width="100%">
<b>SekaiPop (PJSK) or Material You</b> — Anime Pop-Comic or clean M3 Expressive synced to your wallpaper (yes, even Wallpaper Engine &amp; Lively).
</td>
<td width="50%" valign="top">
<img src="assets/shot-spotlight.png" width="100%">
<b><kbd>Alt</kbd>+<kbd>Space</kbd> Spotlight</b> — App launcher, calculator, hex picker &amp; quick commands (works even over fullscreen games).
</td>
</tr>
</table>

<details>
<summary>🖼️ More screenshots (Edit Mode, Widget Rotation &amp; Colors, System Specs, Battery Toasts)</summary>
<br>
<img src="assets/shot-edit-desktop.png" width="100%">
<sub>Drag &amp; resize widgets across monitors (Clock, Weather, Calendar, To-Do, Notes, Profile Card, Photo Frames, Live EN/VI Lyrics).</sub><br><br>
<img src="assets/shot-m3-control-center.jpg" width="49%"> <img src="assets/shot-m3-widget-style.jpg" width="49%">
<sub>Material You Control Center + per-widget HSL colors, rotation (-180°..+180°), Lock Position &amp; Click-Through.</sub><br><br>
<img src="assets/shot-system-specs.png" width="49%"> <img src="assets/shot-low-battery.png" width="49%">
<sub>Native Win32 Hardware Readout + Low/Critical Battery alerts.</sub>
</details>

<img src="assets/divider.svg" alt="" width="100%">

## ⚡ What You Actually Get

- **Zero Electron Tax:** Native **Qt 6.8 (D3D11) + C++20 Win32 hooks**.
- **Top / Bottom / Left / Right Bar + Unified Dock:** Floating islands, frosted Blur, or Solid edge — scroll your pinned apps smoothly inside the bar on compact laptop screens.
- **Custom Slanted `Alt+Tab` &amp; Desktop Right-Click Menu:** Live DWM window preview blades + custom desktop right-click (`Shift + RMB` brings back the classic Windows menu anytime).
- **Real Win10 &amp; Win11 System Tray:** `SekaiTrayHook.dll` grabs tray icons passively without bricking Explorer (`--restore` failsafe included).
- **Bundled Alacritty Terminal (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Enter</kbd>):** Auto-scales to your screen DPI, pulls colors from your wallpaper, and comes with an 8-bit Miku `fetch`.
- **11-Mode Audio Visualizer + Auto Updater + Smart RAM Cleaner:** Priority-0 Standby List cleaning so it doesn't stutter mid-match.

<img src="assets/divider.svg" alt="" width="100%">

## 🎮 Does It Tank FPS?

<table>
<tr>
<td width="33%" align="center" valign="top">
<b>Desktop Idle</b><br>
<code>113.8 MB · 4.3% CPU</code><br><br>
<img src="assets/bench-idle.png" width="100%">
</td>
<td width="33%" align="center" valign="top">
<b>CS2 (5.1 GB · 81.5% GPU)</b><br>
<code>15.4 MB · 0.2% CPU · 0% GPU</code><br><br>
<img src="assets/bench-cs2.png" width="100%">
</td>
<td width="33%" align="center" valign="top">
<b>Elden Ring Nightreign (4.7 GB)</b><br>
<code>19.1 MB · 0.6% CPU · 0% GPU</code><br><br>
<img src="assets/bench-nightreign.jpg" width="100%">
</td>
</tr>
</table>

> *While **CS2** (`5.1 GB · 81.5% GPU`) and **Elden Ring Nightreign** (`4.7 GB · 69.1% CPU`) run live, Hibernate drops SekaiDesk **below Windows Task Manager (`25.8 MB`) &amp; Start (`23.5 MB`)** — and up to **33× lighter than Wallpaper Engine (`635.2 MB`)** 💀.*

> **Games survived:** CS2 · Valorant · Elden Ring · Elden Ring Nightreign · Ghost of Tsushima · Genshin Impact · Zenless Zone Zero · osu! · Geometry Dash

<details>
<summary>📊 Legacy 2014 i5-4590 + GTX 1060 benchmarks &amp; PowerShell script</summary>

| Scenario (`i5-4590` · `16 GB DDR3` · `GTX 1060 6GB`) | RAM (PrivWS) | CPU | GPU |
|---|---|---|---|
| **Desktop · Full Widgets + Visualizer + Spotify** | `417.1 MB` | `17.34%` | `8.38%` |
| **Desktop · Light Widgets** | `415.6 MB` | `4.14%` | `3.87%` |
| **In-Game · Genshin Impact Max (Hibernate)** | **`48.9 MB`** | **`2.42%`** | **`0%`** |
| **Zero-Footprint Watchdog (`--wait-game`)** | **`~2 MB`** | `~0%` | **`0%`** |

```powershell
$p = Get-Process -Name "SekaiDesk" | Select-Object -First 1
$cpu1 = $p.TotalProcessorTime; $samples = 5; $gpuSum = 0.0
for ($i = 0; $i -lt $samples; $i++) {
    $g = (Get-Counter "\GPU Engine(pid_$($p.Id)_*)\Utilization Percentage" -ErrorAction SilentlyContinue).CounterSamples | Measure-Object CookedValue -Sum
    if ($g.Sum) { $gpuSum += $g.Sum }; Start-Sleep -Seconds 1
}
$p.Refresh(); $cpu2 = $p.TotalProcessorTime
$cpuPct = [math]::Round((($cpu2 - $cpu1).TotalMilliseconds / ($samples * 1000 * [Environment]::ProcessorCount)) * 100, 2)
$privWS = [math]::Round(((Get-Counter "\Process(SekaiDesk*)\Working Set - Private").CounterSamples | Measure-Object CookedValue -Sum).Sum / 1MB, 1)
$vramMB = [math]::Round(((Get-Counter "\GPU Process Memory(pid_$($p.Id)_*)\Dedicated Usage").CounterSamples | Measure-Object CookedValue -Sum).Sum / 1MB, 1)
"RAM(PrivWS)=${privWS}MB | VRAM=${vramMB}MB | CPU=${cpuPct}% | GPU=$([math]::Round($gpuSum / $samples, 2))%"
```

</details>

<img src="assets/divider.svg" alt="" width="100%">

<h2 id="installation">🚀 Installation (No, It's Not A Virus)</h2>

### Option 1: Installer (Easiest — No Admin UAC)
1. Grab **`SekaiDesk-Setup.exe`** from [Releases](https://github.com/Yuukitake/SekaiDesk/releases/latest).
2. Windows SmartScreen **WILL** panic because indie devs don't pay hundreds a year for a code-signing cert. Follow the pink gremlin below:

<table>
<tr>
<td width="50%" align="center">
<img src="assets/smartscreen-more-info.png" width="100%">
<br><b>1. Click <code>More info</code></b>
</td>
<td width="50%" align="center">
<img src="assets/smartscreen-run-anyway.png" width="100%">
<br><b>2. Slam <code>Run anyway</code></b>
</td>
</tr>
</table>

### Option 2: Portable ZIP
Download **`SekaiDesk-win64.zip`**, unzip anywhere (keep `SekaiTrayHook.dll` next to `SekaiDesk.exe`), double-click `SekaiDesk.exe`. Done.

### 🛡️ VirusTotal Scans (`v0.4.0`)
- **Installer (`SekaiDesk-Setup.exe`)**: [View VirusTotal report](https://www.virustotal.com/gui/file/292452c10990c097fd8d6ea8b4577d4226b0d796fa1caf8f2a35e29963448b4b?nocache=1) *(3/63 — unsigned NSIS `/SOLID lzma` self-extractor triggers heuristic ML from Google/Trapmine/Ikarus; BitDefender, Avast, AVG, Avira &amp; 59 others clean)*
- **Portable ZIP (`SekaiDesk-win64.zip`)**: [View VirusTotal report](https://www.virustotal.com/gui/file/73ce8e9f98690bfb5592521f550e9667458dc954bbf08d6b432fd5667ce90692?nocache=1) *(1/53 — CrowdStrike Falcon, Bkav Pro &amp; 50 others clean)*

<details id="requirements">
<summary>🛠️ Requirements, build from source &amp; CLI failsafe flags</summary>

* `SekaiDesk.exe --restore` — Un-hides the native Windows taskbar immediately and exits.
* `SekaiDesk.exe --instance <tag>` — Launch a separate test instance.
* `SekaiDesk.exe --fake-battery=<percent>` — Test low-battery alerts on desktop PCs.

```powershell
git clone https://github.com/Yuukitake/SekaiDesk.git SekaiDesk
cd SekaiDesk
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
```
*(Requires Windows 10/11 x64, Qt 6.8+ `Core/Gui/Qml/Quick/Network/Svg/QuickControls2/ShaderEffect`, MinGW-w64 / LLVM-MinGW, and `windeployqt`.)*

</details>

<img src="assets/divider.svg" alt="" width="100%">

## ⌨️ Hotkeys Worth Remembering

| Shortcut | What Happens |
|---|---|
| <kbd>Alt</kbd> + <kbd>Space</kbd> | **Spotlight** launcher, calculator &amp; quick commands |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>A</kbd> | **Quick Panel** smartphone overlay |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>Enter</kbd> | **Terminal** (bundled Alacritty / WT) |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>V</kbd> | **Clipboard History** |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>G</kbd> | Toggle **Game Mode** manually |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>T</kbd> | Show / Hide native **Windows Taskbar** |
| <kbd>Shift</kbd> + <kbd>Right-Click</kbd> *(Desktop)* | Bypass custom menu -> classic Windows desktop menu |

<img src="assets/divider.svg" alt="" width="100%">

## 🎸 Credits

Built on open-source legends: [SekaiPop](https://github.com/Blapples/SekaiPop) (GPL-3.0 UI inspiration) · [Flow Launcher](https://github.com/Flow-Launcher/Flow.Launcher) · [Alacritty](https://github.com/alacritty/alacritty) (Apache-2.0) · [end4-pC](https://github.com/pctrade/end4-pC) (GPL-3.0 M3 palette) · [Qt 6](https://www.qt.io/) · [Open-Meteo](https://open-meteo.com/) · [LRCLIB](https://lrclib.net/) · Pixel Miku by [love_iota](https://www.picmix.com/stamp/pixel-hatsune-miku-8-bit-2816914).

<sub>Unofficial Project SEKAI fan project — not affiliated with SEGA, Colorful Palette, or Crypton Future Media.</sub>
