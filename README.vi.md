<div align="center">

<a href="README.md"><img src="https://img.shields.io/badge/🇺🇸_English-Switch-06B6D4?style=for-the-badge" alt="English"></a>
<a href="README.vi.md"><img src="https://img.shields.io/badge/🇻🇳_Tiếng_Việt-ĐANG_XEM-F43F5E?style=for-the-badge" alt="Tiếng Việt"></a>

# ✨ SekaiDesk

**Dành cho mấy ní thích giao diện Linux nhưng lười cài Linux — và vẫn muốn bấm file `.exe` chơi game bình thường 💀**

[![OS](https://img.shields.io/badge/OS-Win10%2F11_%28Khum_Ph%E1%BA%A3i_Arch%29-0078D6?style=for-the-badge)](#cài-đặt-bình-tĩnh-không-phải-virus-đâu)
[![Engine](https://img.shields.io/badge/Electron-0%25_%28Thu%E1%BA%A7n_Qt_6.8_%2B_C%2B%2B20%29-41CD52?style=for-the-badge&logo=qt&logoColor=white)](#mấy-ní-được-gì-trong-app-này)
[![Cert](https://img.shields.io/badge/Ch%E1%BB%AF_K%C3%BD_S%E1%BB%91-0%C4%91_%28Dev_Ngh%C3%A8o%29-EC4899?style=for-the-badge)](#cài-đặt-bình-tĩnh-không-phải-virus-đâu)
[![Vibe](https://img.shields.io/badge/%C4%90%E1%BB%99_Ng%E1%BB%B1a-Max_C%C3%A2y-F59E0B?style=for-the-badge)](#tại-sao-mấy-ní-cần-cái-app-này)

<img src="assets/shot-desktop-hero.png" alt="SekaiDesk trên Windows" width="100%">

<sub>Vẫn là Windows đó, khỏi phải ngồi gõ config Wayland lúc 3 giờ sáng đâu mấy ní 🚬</sub>

</div>

<img src="assets/divider.svg" alt="" width="100%">

## 🤔 Tại Sao Mấy Ní Cần Cái App Này?

Tại vì:
1. **Thích rice kiểu Linux nhưng khum bỏ được `.exe`:** Lướt `r/unixporn` thấy tụi Linux chạy Hyprland / Material You đẹp phát khóc, cài thử 3 bữa thì kẹt anti-cheat, thèm game nên lủi thủi về lại Windows 🐸.
2. **Rainmeter setup lâu như cái déi:** Đi lượm từng cục `.rmskin` rách việc trên mạng xong ngồi sửa file `.ini` từng pixel một, ghép 7749 cái skin lại mới thành cái desktop — mệt ngang đi làm thêm.
3. **Bê mấy bản port Linux/II thẳng sang Windows thì ối dồi ôi:** Tụi port wrapper từ Wayland/Quickshell ép qua Win thường đẻ ra nhiều thư mục phụ, dễ bị Defender nhốt nhầm lẫn dính lỗi hiển thị/glyph vặt. SekaiDesk build thuần **C++20 Win32 + Qt 6.8** cho Windows từ đầu nên gọn nhẹ thành một khối.
4. **`n g h è o` 💀:** Đéo có tiền mua MacBook lấy thanh Dock xịn, cũng chẳng tốn tiền mua MyDockFinder / Start11. Cài cái này 0 đồng mà đẹp hơn hẳn taskbar gốc.

<img src="assets/divider.svg" alt="" width="100%">

## 📸 Coi Hình Trước Cho Dễ Hình Dung

<table>
<tr>
<td width="50%" valign="top">
<img src="assets/shot-quick-panel.png" width="100%">
<b>Quick Panel điện thoại 2.5D (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>A</kbd>)</b> — Kéo Wi-Fi, Bluetooth, độ sáng, âm lượng, nhạc &amp; thông báo ngay trên màn hình.
</td>
<td width="50%" valign="top">
<img src="assets/shot-settings-phone.png" width="100%">
<b>Xoay ngang thành bảng Settings</b> — Chỉnh theme, bar/dock 4 cạnh, phím tắt, khay hệ thống Win11 &amp; tải Preset.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="assets/shot-m3-desktop.jpg" width="100%">
<b>2 Vibe: SekaiPop (PJSK) hoặc Material You</b> — Tự hút màu từ ảnh nền tĩnh lẫn Wallpaper Engine / Lively.
</td>
<td width="50%" valign="top">
<img src="assets/shot-spotlight.png" width="100%">
<b>Spotlight (<kbd>Alt</kbd>+<kbd>Space</kbd>)</b> — Tìm app, tính toán, lấy mã màu, gõ lệnh nhanh — bật đè được cả lên game fullscreen.
</td>
</tr>
</table>

<details>
<summary>🖼️ Bấm vô đây coi thêm ảnh (Edit Widget, xoay góc -180°..+180°, System Specs, Cảnh báo pin yếu)</summary>
<br>
<img src="assets/shot-edit-desktop.png" width="100%">
<sub>Kéo thả, resize mọi widget đa màn hình (Clock, Thời tiết, Lịch, To-Do, Notes, Profile Card, Khung ảnh, Lyrics song ngữ EN/VI tự chạy theo YouTube/Spotify).</sub><br><br>
<img src="assets/shot-m3-control-center.jpg" width="49%"> <img src="assets/shot-m3-widget-style.jpg" width="49%">
<sub>Control Center trượt theo cạnh Bar + tùy biến màu từng widget, xoay tự do, Lock Position &amp; Click-Through kiểu Rainmeter.</sub><br><br>
<img src="assets/shot-system-specs.png" width="49%"> <img src="assets/shot-low-battery.png" width="49%">
<sub>Đọc thẳng cấu hình Win32 không chạy shell ngầm + thông báo pin yếu kiểu SekaiPop.</sub>
</details>

<img src="assets/divider.svg" alt="" width="100%">

## ⚡ Mấy Ní Được Gì Trong App Này?

- **Thuần Qt 6.8 (D3D11) + C++20 Win32 Hook:** Nói không với Electron ngốn RAM vô tội vạ.
- **Bar + Dock gộp Unified (4 cạnh Top/Bottom/Left/Right):** Hỗ trợ Floating Islands trong suốt, Blur kính mờ hoặc Solid; danh sách app cuộn mượt trong bar khỏi sợ đè nhau trên laptop.
- **Custom `Alt+Tab` chém xéo &amp; Chuột phải Desktop riêng:** Xem trước cửa sổ live + menu chuột phải SekaiPop (cần menu Windows gốc cứ giữ `Shift + Chuột phải`).
- **Hốt trọn System Tray cả Win 10 &amp; Win 11:** `SekaiTrayHook.dll` bắt khay hệ thống êm ru không sập Explorer (có sẵn cờ `--restore` cứu hộ).
- **Kèm sẵn Alacritty Terminal (<kbd>Ctrl</kbd>+<kbd>Alt</kbd>+<kbd>Enter</kbd>):** Tự co giãn theo DPI màn hình, đổi màu theo wallpaper, gõ `fetch` ra luôn bé Miku 8-bit.
- **Visualizer 11 kiểu shader + Auto Update + Dọn RAM không khựng game.**

<img src="assets/divider.svg" alt="" width="100%">

## 🎮 Có Tụt FPS Không?

<table>
<tr>
<td width="33%" align="center" valign="top">
<b>Ngoài Desktop (Idle)</b><br>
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

> *Trong lúc **CS2** (`5.1 GB · 81.5% GPU`) và **Elden Ring Nightreign** (`4.7 GB · 69.1% CPU`) đang chạy, Game Mode tự đưa `SekaiDesk` tụt xuống **dưới cả `Task Manager` (`25.8 MB`) &amp; `Start` (`23.5 MB`)** — nhẹ hơn tới **33 lần so với `Wallpaper Engine` (`635.2 MB`)** 💀.*

> **Game đã test sống nhăn:** CS2 · Valorant · Elden Ring · Elden Ring Nightreign · Ghost of Tsushima · Genshin Impact · Zenless Zone Zero · osu! · Geometry Dash

<details>
<summary>📊 Benchmark trên máy cổ i5-4590 + GTX 1060 &amp; script PowerShell tự đo</summary>

| Trạng thái (`i5-4590` · `16 GB DDR3` · `GTX 1060 6GB`) | RAM (PrivWS) | CPU | GPU |
|---|---|---|---|
| **Ngoài Desktop · Full Widget + Visualizer + Spotify** | `417.1 MB` | `17.34%` | `8.38%` |
| **Ngoài Desktop · Widget gọn nhẹ** | `415.6 MB` | `4.14%` | `3.87%` |
| **Trong Game · Genshin Impact Max (Hibernate)** | **`48.9 MB`** | **`2.42%`** | **`0%`** |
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

<h2 id="cài-đặt-bình-tĩnh-không-phải-virus-đâu">🚀 Cài Đặt (Bình Tĩnh, Không Phải Virus Đâu)</h2>

### Cách 1: File Setup (`SekaiDesk-Setup.exe` — Khuyên dùng, khỏi đòi quyền Admin)
1. Tải **`SekaiDesk-Setup.exe`** ở mục [Releases](https://github.com/Yuukitake/SekaiDesk/releases/latest).
2. Mở lên Windows Defender SmartScreen **CHẮC CHẮN SẼ HÉT LÊN** vì dev nghèo khum có tiền mua chữ ký số mấy trăm đô/năm 💀. Mấy ní làm đúng 2 bước như con hồng hồng bên dưới là vô:

<table>
<tr>
<td width="50%" align="center">
<img src="assets/smartscreen-more-info.png" width="100%">
<br><b>Bước 1: Bấm <code>More info</code></b>
</td>
<td width="50%" align="center">
<img src="assets/smartscreen-run-anyway.png" width="100%">
<br><b>Bước 2: Phang thẳng <code>Run anyway</code></b>
</td>
</tr>
</table>

### Cách 2: Bản Portable ZIP
Tải **`SekaiDesk-win64.zip`**, giải nén ra đâu cũng được (nhớ giữ `SekaiTrayHook.dll` nằm chung thư mục với `SekaiDesk.exe`), bấm `SekaiDesk.exe` là quẩy.

### 🛡️ VirusTotal Scans (`v0.4.0`)
- **Installer (`SekaiDesk-Setup.exe`)**: [Xem kết quả VirusTotal](https://www.virustotal.com/gui/file/292452c10990c097fd8d6ea8b4577d4226b0d796fa1caf8f2a35e29963448b4b?nocache=1) *(3/63 — bộ cài NSIS `/SOLID lzma` không chữ ký số dính báo nhầm ML heuristic từ Google/Trapmine/Ikarus; BitDefender, Avast, AVG, Avira cùng 59 hãng khác sạch)*
- **Portable ZIP (`SekaiDesk-win64.zip`)**: [Xem kết quả VirusTotal](https://www.virustotal.com/gui/file/73ce8e9f98690bfb5592521f550e9667458dc954bbf08d6b432fd5667ce90692?nocache=1) *(1/53 — CrowdStrike Falcon, Bkav Pro cùng 50 hãng khác sạch bong)*

<details>
<summary>🛠️ Tự build từ source &amp; cờ cứu hộ khẩn cấp</summary>

* `SekaiDesk.exe --restore` — Hiện lại ngay lập tức Taskbar gốc của Windows rồi thoát.
* `SekaiDesk.exe --instance <tag>` — Chạy instance riêng để test.
* `SekaiDesk.exe --fake-battery=<percent>` — Test cảnh báo pin yếu trên PC bàn.

```powershell
git clone https://github.com/Yuukitake/SekaiDesk.git SekaiDesk
cd SekaiDesk
cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build build -j
```
*(Cần Windows 10/11 x64, Qt 6.8+ `Core/Gui/Qml/Quick/Network/Svg/QuickControls2/ShaderEffect`, MinGW-w64 / LLVM-MinGW và `windeployqt`.)*

</details>

<img src="assets/divider.svg" alt="" width="100%">

## ⌨️ Phím Tắt Cần Nhớ

| Phím | Chức năng |
|---|---|
| <kbd>Alt</kbd> + <kbd>Space</kbd> | **Spotlight** tìm app, máy tính, gõ lệnh nhanh |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>A</kbd> | **Quick Panel** điện thoại |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>Enter</kbd> | **Terminal** (Alacritty / Windows Terminal) |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>V</kbd> | **Clipboard History** |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>G</kbd> | Bật/tắt **Game Mode** bằng tay |
| <kbd>Ctrl</kbd> + <kbd>Alt</kbd> + <kbd>T</kbd> | Hiện/ẩn tạm **Taskbar gốc của Windows** |
| <kbd>Shift</kbd> + <kbd>Chuột phải</kbd> *(Desktop)* | Gọi lại menu chuột phải gốc của Windows |

<img src="assets/divider.svg" alt="" width="100%">

## 🎸 Credits

Đứng trên vai các dự án mã nguồn mở xịn sò: [SekaiPop](https://github.com/Blapples/SekaiPop) (GPL-3.0, cảm hứng giao diện) · [Flow Launcher](https://github.com/Flow-Launcher/Flow.Launcher) · [Alacritty](https://github.com/alacritty/alacritty) (Apache-2.0) · [end4-pC](https://github.com/pctrade/end4-pC) (GPL-3.0 bảng màu M3) · [Qt 6](https://www.qt.io/) · [Open-Meteo](https://open-meteo.com/) · [LRCLIB](https://lrclib.net/) · Pixel Miku bởi [love_iota](https://www.picmix.com/stamp/pixel-hatsune-miku-8-bit-2816914).

<sub>Dự án fan-made Project SEKAI — không liên kết chính thức với SEGA, Colorful Palette hay Crypton Future Media.</sub>
