import QtQuick
import QtQuick.Effects
import Quickshell
import SekaiDesk
import "components"

Item {
    id: m3Root
    readonly property var shellRef: m3Root
    visible: false

    property var themeHub: null
    readonly property bool isVi: themeHub ? themeHub.isVi : (ConfigStore.stringValue("ui.language", "en") === "vi")
    function tr(enText, viText) {
        return isVi ? viText : enText
    }
    function setUiLanguage(lang) {
        const norm = (String(lang || "").toLowerCase() === "vi") ? "vi" : "en"
        if (themeHub && typeof themeHub.setUiLanguage === "function")
            themeHub.setUiLanguage(norm)
        else
            ConfigStore.set("ui.language", norm)
    }
    property bool fullscreenActive: false
    onFullscreenActiveChanged: {
        if (fullscreenActive) {
            widgetEditMode = false
            closeAllPopups()
        }
    }
    property string presetDirUrl: ""
    property bool quickPanelOpen: false

    // Tell SekaiDesk shell this preset owns QuickPanel, Launcher, OSD, Notifications, AltTab & DesktopMenu
    readonly property bool handlesQuickPanel: true
    readonly property bool handlesLauncher: true
    readonly property bool handlesOsd: true
    readonly property bool handlesNotifications: true
    readonly property bool handlesAltTab: typeof SystemControl.customAltTabEnabled !== "undefined"
    readonly property bool handlesDesktopMenu: typeof SystemControl.customDesktopMenuEnabled !== "undefined"

    signal requestQuickPanel()
    signal requestLauncher()

    property bool sidebarOpen: false
    property double sidebarClosedAt: 0
    property string sidebarClosedSubView: ""
    property string sidebarSubView: "" // "" | "wifi" | "bt" | "audio" | "display" | "widgets" | "worldclock"
    property string sbBottomTab: "notifs" // "notifs" | "calendar" | "todo" | "pomo"
    property int selMonIdx: 0
    property string wifiPwSsid: ""
    property bool wifiPwVisible: false

    property bool launcherOpen: false
    property double launcherClosedAt: 0
    property string launcherQuery: ""

    property bool weatherPopupOpen: false
    property double weatherClosedAt: 0

    property bool calendarPopupOpen: false
    property double calendarClosedAt: 0
    property int calYear: (new Date()).getFullYear()
    property int calMonth: (new Date()).getMonth() // 0..11

    property bool wallpaperPickerOpen: false
    property double wallpaperClosedAt: 0

    property bool sessionScreenOpen: false
    property double sessionClosedAt: 0

    property bool mediaPopupOpen: false
    property double mediaPopupClosedAt: 0

    property bool clipboardPopupOpen: false
    property double clipboardClosedAt: 0

    property bool trayPopupOpen: false
    property double trayPopupClosedAt: 0

    property int colorRev: 0
    property bool colorModalOpen: false
    property double colorModalClosedAt: 0
    property string colorEditKey: ""
    property string colorEditTitle: ""

    property bool presetStoreOpen: false
    property double presetStoreClosedAt: 0
    property bool presetStoreMounted: false

    property bool settingsModalOpen: false
    property double settingsModalClosedAt: 0
    property int prefsRev: 0

    property bool dockMenuOpen: false
    property double dockMenuClosedAt: 0
    property var dockMenuItem: null
    property int dockMenuAnchorX: 960
    property int dockMenuAnchorY: 960
    property bool dockMenuMounted: false

    property int widgetResetGen: 0
    property int widgetVisGen: 0
    property bool widgetEditMode: false
    readonly property string dockStyle: themeHub ? themeHub.dockStyle : ConfigStore.stringValue("dock.style", "capsule")
    readonly property bool dockIsBlur: dockStyle === "blur"
    readonly property bool dockIsTransparent: dockStyle === "transparent"
    readonly property bool dockShowFinder: m3Root.themeHub ? m3Root.themeHub.dockShowFinder : false
    readonly property bool dockShowClipboard: m3Root.themeHub ? m3Root.themeHub.dockShowClipboard : false
    readonly property bool dockShowDropShelf: m3Root.themeHub ? m3Root.themeHub.dockShowDropShelf : false
    readonly property bool dockShowTimer: m3Root.themeHub ? m3Root.themeHub.dockShowTimer : false
    readonly property bool dockShowFiles: m3Root.themeHub ? m3Root.themeHub.dockShowFiles : true
    readonly property bool dockShowTrash: m3Root.themeHub ? m3Root.themeHub.dockShowTrash : false
    readonly property bool dockShowMedia: m3Root.themeHub ? m3Root.themeHub.dockShowMedia : false
    readonly property bool dockExtrasOpen: !!(m3ExtraCardsLoader.item && (m3ExtraCardsLoader.item.timerOpen || m3ExtraCardsLoader.item.filesOpen)) || !!(m3Root.themeHub && m3Root.themeHub.dropShelfOpen)
    readonly property var m3DockUtils: {
        const list = []
        const timerBadge = (m3ExtraCardsLoader.item && m3ExtraCardsLoader.item.anyTimerActive) ? String(m3ExtraCardsLoader.item.timerBadgeText || "") : ""
        const trashBadge = (typeof TrashService !== "undefined" && !TrashService.isEmpty) ? (TrashService.itemCount > 9 ? "9+" : String(TrashService.itemCount)) : ""
        if (dockShowFiles)
            list.push({ kind: "files", ic: "files", label: tr("Files & Explorer", "Tệp tin & Explorer"), active: !!(m3ExtraCardsLoader.item && m3ExtraCardsLoader.item.filesOpen), badge: "" })
        if (dockShowTimer)
            list.push({ kind: "timer", ic: "timer", label: timerBadge !== "" ? (tr("Timer: ", "Hẹn giờ: ") + timerBadge) : tr("Timer & Focus", "Hẹn giờ & Tập trung"), active: !!(m3ExtraCardsLoader.item && m3ExtraCardsLoader.item.timerOpen) || timerBadge !== "", badge: timerBadge })
        if (dockShowClipboard)
            list.push({ kind: "clipboard", ic: "clipboard", label: tr("Clipboard", "Bảng nhớ"), active: m3Root.clipboardPopupOpen, badge: "" })
        if (dockShowDropShelf)
            list.push({ kind: "dropshelf", ic: "dropshelf", label: tr("Drop Shelf", "Kệ thả tệp"), active: !!(m3Root.themeHub && m3Root.themeHub.dropShelfOpen), badge: "" })
        if (dockShowFinder)
            list.push({ kind: "finder", ic: "finder", label: tr("Search Apps", "Tìm ứng dụng"), active: m3Root.launcherOpen, badge: "" })
        if (dockShowMedia)
            list.push({ kind: "media", ic: "media", label: tr("Media", "Trình phát nhạc"), active: m3Root.mediaPopupOpen, badge: "" })
        if (dockShowTrash)
            list.push({ kind: "trash", ic: "trash", label: tr("Trash", "Thùng rác"), active: false, badge: trashBadge })
        return list
    }
    function triggerDockUtil(kind, isRightClick, gx, gy) {
        const ec = m3ExtraCardsLoader.item
        const ds = m3DropShelfLoader.item
        if (kind === "finder") {
            toggleLauncher(false)
        } else if (kind === "clipboard") {
            toggleClipboardPopup()
        } else if (kind === "media") {
            toggleMediaPopup()
        } else if (kind === "dropshelf") {
            const was = !!(themeHub && themeHub.dropShelfOpen)
            closeAllPopups()
            if (ds) {
                ds.anchorScreenX = (gx !== undefined) ? gx : -1
                ds.anchorScreenY = (gy !== undefined) ? gy : -1
            }
            if (themeHub) themeHub.dropShelfOpen = !was
        } else if (kind === "timer") {
            const was = !!(ec && ec.timerOpen)
            closeAllPopups()
            if (ec) {
                ec.anchorScreenX = (gx !== undefined) ? gx : -1
                ec.anchorScreenY = (gy !== undefined) ? gy : -1
                ec.timerOpen = !was
            }
        } else if (kind === "files") {
            if (isRightClick) {
                Qt.callLater(() => AppLauncher.launch("explorer.exe", ""))
                return
            }
            const was = !!(ec && ec.filesOpen)
            closeAllPopups()
            if (ec) {
                ec.anchorScreenX = (gx !== undefined) ? gx : -1
                ec.anchorScreenY = (gy !== undefined) ? gy : -1
                ec.filesOpen = !was
            }
        } else if (kind === "trash") {
            if (typeof TrashService !== "undefined") {
                if (isRightClick) Qt.callLater(() => TrashService.emptyBin())
                else Qt.callLater(() => TrashService.openBin())
            }
        }
    }
    property int wpGlassRev: 0

    Timer {
        id: m3WpGlassInitTimer
        interval: 650
        repeat: false
        running: true
        onTriggered: {
            const rev = WallpaperService.captureWallpaperBlur()
            if (rev > 0) m3Root.wpGlassRev = rev
        }
    }
    Timer {
        id: m3WpGlassDebounce
        interval: 900
        repeat: false
        onTriggered: {
            const rev = WallpaperService.captureWallpaperBlur()
            if (rev > 0) m3Root.wpGlassRev = rev
        }
    }
    Connections {
        target: WallpaperService
        function onCurrentWallpaperChanged() { m3WpGlassDebounce.restart() }
        function onLivePaletteChanged() { m3WpGlassDebounce.restart() }
    }
    property string userAvatarUrl: ConfigStore.stringValue("widgets.profile.avatar", "")
    property string userDisplayName: {
        const saved = ConfigStore.stringValue("widgets.profile.name", "")
        if (saved !== "")
            return saved
        if (themeHub && themeHub.profileName && themeHub.profileName !== "Yozora")
            return themeHub.profileName
        return WindowTracker.userName || m3Root.tr("User", "Người dùng")
    }

    function setUserAvatar(url) {
        const u = String(url || "")
        userAvatarUrl = u
        ConfigStore.set("widgets.profile.avatar", u)
        if (themeHub && typeof themeHub.setProfileAvatar === "function")
            themeHub.setProfileAvatar(u)
    }

    function setUserDisplayName(name) {
        const trimmed = String(name || "").trim()
        ConfigStore.set("widgets.profile.name", trimmed)
        userDisplayName = trimmed !== "" ? trimmed : (WindowTracker.userName || m3Root.tr("User", "Người dùng"))
        if (themeHub && trimmed !== "" && typeof themeHub.saveProfile === "function") {
            const st = (typeof themeHub.profileStatus === "string" && themeHub.profileStatus !== "") ? themeHub.profileStatus : "Wonderhoy Desktop Shell"
            themeHub.saveProfile(trimmed, st)
        } else if (themeHub && trimmed === "" && themeHub.profileName !== undefined) {
            themeHub.profileName = "Yozora"
        }
    }

    Connections {
        target: m3Root.themeHub
        ignoreUnknownSignals: true
        function onProfileAvatarUrlChanged() {
            if (m3Root.themeHub && m3Root.themeHub.profileAvatarUrl !== undefined)
                m3Root.userAvatarUrl = String(m3Root.themeHub.profileAvatarUrl || "")
        }
        function onProfileNameChanged() {
            const saved = ConfigStore.stringValue("widgets.profile.name", "")
            if (saved !== "")
                m3Root.userDisplayName = saved
            else
                m3Root.userDisplayName = WindowTracker.userName || m3Root.tr("User", "Người dùng")
        }
        function onM3PrefsChanged() {
            m3Root.prefsRev += 1
            m3Root.widgetVisGen += 1
        }
    }

    // Configurable World Clock Cities (persisted in ConfigStore)
    property int worldClockEditSlot: 0
    readonly property var worldCityPresets: [
        { city: "Ho Chi Minh", tz: "+7",  off: 7 },
        { city: "Tokyo",       tz: "+9",  off: 9 },
        { city: "Seoul",       tz: "+9",  off: 9 },
        { city: "Singapore",   tz: "+8",  off: 8 },
        { city: "Taipei",      tz: "+8",  off: 8 },
        { city: "Hong Kong",   tz: "+8",  off: 8 },
        { city: "Bangkok",     tz: "+7",  off: 7 },
        { city: "Sydney",      tz: "+11", off: 11 },
        { city: "London",      tz: "+0",  off: 0 },
        { city: "Paris",       tz: "+1",  off: 1 },
        { city: "Berlin",      tz: "+1",  off: 1 },
        { city: "Moscow",      tz: "+3",  off: 3 },
        { city: "Dubai",       tz: "+4",  off: 4 },
        { city: "New Delhi",   tz: "+5.5", off: 5.5 },
        { city: "New York",    tz: "-5",  off: -5 },
        { city: "Los Angeles", tz: "-8",  off: -8 },
        { city: "Chicago",     tz: "-6",  off: -6 },
        { city: "Toronto",     tz: "-5",  off: -5 },
        { city: "Sao Paulo",   tz: "-3",  off: -3 },
        { city: "UTC",         tz: "+0",  off: 0 }
    ]
    property var worldCities: {
        try {
            const raw = ConfigStore.stringValue("m3.worldClock.cities", "")
            if (raw !== "") {
                const parsed = JSON.parse(raw)
                if (Array.isArray(parsed) && parsed.length === 4)
                    return parsed
            }
        } catch (e) {}
        return [
            { city: "Tokyo",    tz: "+9", off: 9 },
            { city: "Seoul",    tz: "+9", off: 9 },
            { city: "London",   tz: "+0", off: 0 },
            { city: "New York", tz: "-5", off: -5 }
        ]
    }
    function setWorldCity(slot, entry) {
        if (slot < 0 || slot >= 4 || !entry) return
        const next = worldCities.slice(0)
        next[slot] = { city: entry.city, tz: entry.tz, off: entry.off }
        worldCities = next
        ConfigStore.set("m3.worldClock.cities", JSON.stringify(next))
    }

    // Persistent Todo List + Pomodoro state
    property var m3Todos: {
        try {
            const raw = ConfigStore.stringValue("m3.todos", "[]")
            const parsed = JSON.parse(raw)
            return Array.isArray(parsed) ? parsed : []
        } catch (e) { return [] }
    }
    function saveTodos(list) {
        m3Todos = list
        ConfigStore.set("m3.todos", JSON.stringify(list))
    }
    function addTodo(text) {
        const t = (text || "").trim()
        if (t === "") return
        const next = m3Todos.slice(0)
        next.unshift({ text: t, done: false })
        saveTodos(next)
    }
    function toggleTodo(idx) {
        if (idx < 0 || idx >= m3Todos.length) return
        const next = m3Todos.slice(0)
        next[idx] = { text: next[idx].text, done: !next[idx].done }
        saveTodos(next)
    }
    function removeTodo(idx) {
        if (idx < 0 || idx >= m3Todos.length) return
        const next = m3Todos.slice(0)
        next.splice(idx, 1)
        saveTodos(next)
    }

    property int pomoSeconds: 25 * 60
    property bool pomoRunning: false
    property bool pomoBreak: false
    function fmtPomo(sec) {
        const s = Math.max(0, Math.floor(sec))
        const m = Math.floor(s / 60)
        const r = s % 60
        return (m < 10 ? "0" : "") + m + ":" + (r < 10 ? "0" : "") + r
    }
    Timer {
        id: m3PomoTimer
        interval: 1000
        repeat: true
        running: m3Root.pomoRunning
        onTriggered: {
            if (m3Root.pomoSeconds > 0) {
                m3Root.pomoSeconds -= 1
            } else {
                m3Root.pomoRunning = false
                m3Root.pomoBreak = !m3Root.pomoBreak
                m3Root.pomoSeconds = m3Root.pomoBreak ? 5 * 60 : 25 * 60
            }
        }
    }

    function closeAllPopups() {
        sidebarOpen = false
        launcherOpen = false
        weatherPopupOpen = false
        calendarPopupOpen = false
        wallpaperPickerOpen = false
        sessionScreenOpen = false
        mediaPopupOpen = false
        clipboardPopupOpen = false
        trayPopupOpen = false
        colorModalOpen = false
        settingsModalOpen = false
        presetStoreOpen = false
        dockMenuOpen = false
        if (themeHub) themeHub.dropShelfOpen = false
        if (m3ExtraCardsLoader && m3ExtraCardsLoader.item) {
            m3ExtraCardsLoader.item.timerOpen = false
            m3ExtraCardsLoader.item.filesOpen = false
        }
        closeDockPreview()
    }

    function toggleSettingsModal() {
        const wasOpen = settingsModalOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - settingsModalClosedAt) < 380)
            return
        if (wasOpen) {
            settingsModalClosedAt = Date.now()
            settingsModalOpen = false
        } else {
            settingsModalOpen = true
        }
    }

    function openWidgetColorEditor(key, title) {
        const k = key || ""
        const wasSameOpen = colorModalOpen && colorEditKey === k
        closeAllPopups()
        if (!wasSameOpen && (Date.now() - colorModalClosedAt) < 240)
            return
        if (wasSameOpen) {
            colorModalClosedAt = Date.now()
            colorModalOpen = false
            return
        }
        colorEditKey = k
        colorEditTitle = title || k || m3Root.tr("Global Theme", "Toàn bộ giao diện")
        colorModalOpen = true
    }

    function openDockMenu(item, anchorX, anchorY) {
        if (!item || !item.target)
            return
        const sameTarget = dockMenuOpen && dockMenuItem && dockMenuItem.target === item.target
        closeAllPopups()
        if (sameTarget) {
            dockMenuClosedAt = Date.now()
            dockMenuOpen = false
            return
        }
        if (!sameTarget && (Date.now() - dockMenuClosedAt) < 280)
            return
        dockMenuMounted = true
        dockMenuItem = item
        dockMenuAnchorX = anchorX
        dockMenuAnchorY = (anchorY !== undefined) ? anchorY : Math.round(sh * 0.5)
        dockMenuOpen = true
    }

    function togglePresetStore() {
        const wasOpen = presetStoreOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - presetStoreClosedAt) < 380)
            return
        if (wasOpen) {
            presetStoreClosedAt = Date.now()
            presetStoreOpen = false
        } else {
            presetStoreMounted = true
            ThemeStore.refreshCatalog()
            presetStoreOpen = true
        }
    }

    function toggleSidebarView(view) {
        const wasOpen = sidebarOpen
        const prevView = sidebarSubView
        closeAllPopups()
        if (wasOpen && prevView === view) {
            sidebarClosedSubView = view
            sidebarClosedAt = Date.now()
            sidebarOpen = false
            return false
        }
        if (!wasOpen && (Date.now() - sidebarClosedAt) < 380 && sidebarClosedSubView === view)
            return false
        sidebarSubView = view
        sidebarOpen = true
        return true
    }

    function toggleQuickPanel(fromHotkey) {
        const wasOpen = sidebarOpen
        const prevView = sidebarSubView
        closeAllPopups()
        if (!fromHotkey && !wasOpen && (Date.now() - sidebarClosedAt) < 380)
            return
        if (wasOpen) {
            sidebarClosedSubView = prevView
            sidebarClosedAt = Date.now()
            sidebarOpen = false
        } else {
            sidebarSubView = ""
            sidebarOpen = true
        }
    }

    function toggleLauncher(fromHotkey) {
        const wasOpen = launcherOpen
        closeAllPopups()
        if (!fromHotkey && !wasOpen && (Date.now() - launcherClosedAt) < 380)
            return
        if (wasOpen) {
            launcherClosedAt = Date.now()
            launcherOpen = false
        } else {
            launcherOpen = true
        }
    }

    function toggleWeatherPopup() {
        const wasOpen = weatherPopupOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - weatherClosedAt) < 380)
            return
        if (wasOpen) {
            weatherClosedAt = Date.now()
            weatherPopupOpen = false
        } else {
            weatherPopupOpen = true
            WeatherService.refresh()
        }
    }

    function toggleCalendarPopup() {
        const wasOpen = calendarPopupOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - calendarClosedAt) < 380)
            return
        if (wasOpen) {
            calendarClosedAt = Date.now()
            calendarPopupOpen = false
        } else {
            calYear = nowDate.getFullYear()
            calMonth = nowDate.getMonth()
            calendarPopupOpen = true
        }
    }

    function toggleWallpaperPicker() {
        const wasOpen = wallpaperPickerOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - wallpaperClosedAt) < 380)
            return
        if (wasOpen) {
            wallpaperClosedAt = Date.now()
            wallpaperPickerOpen = false
        } else {
            WallpaperService.refresh()
            wallpaperPickerOpen = true
        }
    }

    function toggleSessionScreen() {
        const wasOpen = sessionScreenOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - sessionClosedAt) < 380)
            return
        if (wasOpen) {
            sessionClosedAt = Date.now()
            sessionScreenOpen = false
        } else {
            sessionScreenOpen = true
        }
    }

    function toggleMediaPopup() {
        const wasOpen = mediaPopupOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - mediaPopupClosedAt) < 380)
            return
        if (wasOpen) {
            mediaPopupClosedAt = Date.now()
            mediaPopupOpen = false
        } else {
            mediaPopupOpen = true
        }
    }

    function toggleClipboardPopup() {
        const wasOpen = clipboardPopupOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - clipboardClosedAt) < 380)
            return
        if (wasOpen) {
            clipboardClosedAt = Date.now()
            clipboardPopupOpen = false
        } else {
            clipboardPopupOpen = true
        }
    }

    function toggleTrayPopup() {
        const wasOpen = trayPopupOpen
        closeAllPopups()
        if (!wasOpen && (Date.now() - trayPopupClosedAt) < 380)
            return
        if (wasOpen) {
            trayPopupClosedAt = Date.now()
            trayPopupOpen = false
        } else {
            TrayService.refresh()
            trayPopupOpen = true
        }
    }

    function isWidgetShown(key) {
        const _v = widgetVisGen
        const defVis = (key !== "calendar" && key !== "notes" && key !== "todo" && key !== "flipClock" && key !== "modularClock")
        return ConfigStore.boolValue("m3.widget." + key + ".visible", defVis)
    }

    function setWidgetShown(key, on) {
        ConfigStore.set("m3.widget." + key + ".visible", !!on)
        widgetVisGen += 1
    }

    function resetWidgetPositions() {
        const keys = ["userCard", "worldClock", "digitalClock", "cookieClock", "mondClock", "flipClock", "modularClock", "media", "weather", "resources", "calendar", "notes", "todo"]
        for (let i = 0; i < keys.length; ++i) {
            ConfigStore.set("m3.widget." + keys[i] + ".x", -9999)
            ConfigStore.set("m3.widget." + keys[i] + ".y", -9999)
            ConfigStore.set("m3.widget." + keys[i] + ".scalePct", 100)
            ConfigStore.set("m3.widget." + keys[i] + ".rotDeg", 0)
            ConfigStore.set("m3.widget." + keys[i] + ".locked", false)
            ConfigStore.set("m3.widget." + keys[i] + ".clickThrough", false)
            ConfigStore.set("m3.widget." + keys[i] + ".useSynced", true)
            const defVis = (keys[i] !== "calendar" && keys[i] !== "notes" && keys[i] !== "todo" && keys[i] !== "flipClock" && keys[i] !== "modularClock")
            ConfigStore.set("m3.widget." + keys[i] + ".visible", defVis)
        }
        ConfigStore.set("m3.color.useSynced", true)
        ConfigStore.set("m3.media.autoHide", true)
        ConfigStore.set("m3.corners.enabled", true)
        widgetEditMode = false
        widgetResetGen += 1
        widgetVisGen += 1
        widgetRotRev += 1
        widgetLockRev += 1
        colorRev += 1
        prefsRev += 1
    }

    readonly property int sw: (themeHub && themeHub.screenW > 0) ? themeHub.screenW : 1920
    readonly property int sh: (themeHub && themeHub.screenH > 0) ? themeHub.screenH : 1080
    readonly property real uiScale: Math.min(1.0, Math.max(0.74, (sh - 132) / 660.0))

    FontLoader {
        id: m3SymbolsFont
        source: m3Root.presetDirUrl !== "" ? (m3Root.presetDirUrl + "assets/MaterialSymbolsLite.ttf") : ""
    }
    readonly property string iconFontName: m3SymbolsFont.status === FontLoader.Ready ? m3SymbolsFont.name : "Segoe UI Emoji"
    readonly property bool hasSymbols: m3SymbolsFont.status === FontLoader.Ready

    // =========================================================================
    // Material 3 Tonal Palette (end4-pC Appearance.qml) + Custom Sync Override
    // =========================================================================
    function parseHexColor(hexStr, fallbackColor) {
        if (/^#[0-9A-Fa-f]{6}$/.test(hexStr || ""))
            return Qt.color(hexStr)
        return fallbackColor
    }

    readonly property bool globalUseSyncedColor: {
        const _r = colorRev
        const _t = widgetResetGen
        return ConfigStore.boolValue("m3.color.useSynced", true)
    }
    property bool wallpaperIsDark: ConfigStore.boolValue("m3.wallpaper.isDark", true)
    readonly property string globalCustomHex: {
        const _r = colorRev
        const _t = widgetResetGen
        return ConfigStore.stringValue("m3.color.customHex", "#7AE0B8")
    }

    readonly property color seedColor: globalUseSyncedColor
        ? (themeHub ? themeHub.accentA : "#7AE0B8")
        : parseHexColor(globalCustomHex, "#7AE0B8")
    readonly property real seedHue: (seedColor.hslHue >= 0 && seedColor.hslSaturation > 0.05) ? seedColor.hslHue : 0.43
    readonly property real secHue: (seedHue + 0.04) % 1.0
    readonly property real tertHue: (seedHue + 0.14) % 1.0
    readonly property real seedSat: Math.max(0.28, Math.min(0.68, seedColor.hslSaturation))

    readonly property color colLayer0: Qt.hsla(seedHue, seedSat * 0.25, 0.09, 0.90)
    readonly property color colLayer0Clear: Qt.hsla(seedHue, seedSat * 0.26, 0.09, 0.62)
    readonly property color colLayer0Border: Qt.hsla(seedHue, seedSat * 0.28, 0.42, 0.36)
    readonly property color colLayer1: Qt.hsla(seedHue, seedSat * 0.28, 0.14, 0.94)
    readonly property color colLayer2: Qt.hsla(seedHue, seedSat * 0.30, 0.19, 0.95)
    readonly property color colOnLayer0: Qt.hsla(seedHue, 0.14, 0.94, 1.0)
    readonly property color colOnLayer1: Qt.hsla(seedHue, 0.16, 0.80, 1.0)

    readonly property color colPrimary: Qt.hsla(seedHue, Math.min(0.74, seedSat * 1.15), 0.78, 1.0)
    readonly property color colOnPrimary: Qt.hsla(seedHue, 0.45, 0.12, 1.0)
    readonly property color colPrimaryContainer: Qt.hsla(seedHue, seedSat * 0.48, 0.23, 0.92)
    readonly property color colOnPrimaryContainer: Qt.hsla(seedHue, 0.22, 0.94, 1.0)

    readonly property color colSecondary: Qt.hsla(secHue, seedSat * 0.82, 0.75, 1.0)
    readonly property color colSecondaryContainer: Qt.hsla(secHue, seedSat * 0.38, 0.24, 0.92)
    readonly property color colTertiary: Qt.hsla(tertHue, Math.min(0.70, seedSat * 0.95), 0.76, 1.0)
    readonly property color colTertiaryContainer: Qt.hsla(tertHue, seedSat * 0.40, 0.24, 0.92)
    readonly property color colSurfaceVariant: Qt.hsla(seedHue, seedSat * 0.22, 0.17, 0.86)
    readonly property color colOnSurfaceVariant: Qt.hsla(seedHue, 0.18, 0.84, 1.0)

    property int widgetRotRev: 0

    function widgetRotation(key) {
        const _r = widgetRotRev
        const _t = widgetResetGen
        if (!key || key === "")
            return 0
        const deg = ConfigStore.intValue("m3.widget." + key + ".rotDeg", 0)
        return Math.max(-180, Math.min(180, deg))
    }

    function setWidgetRotation(key, deg) {
        if (!key || key === "")
            return
        let norm = Math.round(deg)
        while (norm > 180) norm -= 360
        while (norm < -180) norm += 360
        ConfigStore.set("m3.widget." + key + ".rotDeg", norm)
        widgetRotRev += 1
    }

    property int widgetLockRev: 0

    function widgetLocked(key) {
        const _r = widgetLockRev
        const _t = widgetResetGen
        if (!key || key === "")
            return false
        return ConfigStore.boolValue("m3.widget." + key + ".locked", false)
    }

    function setWidgetLocked(key, on) {
        if (!key || key === "")
            return
        ConfigStore.set("m3.widget." + key + ".locked", !!on)
        widgetLockRev += 1
    }

    function widgetClickThrough(key) {
        const _r = widgetLockRev
        const _t = widgetResetGen
        if (!key || key === "")
            return false
        return ConfigStore.boolValue("m3.widget." + key + ".clickThrough", false)
    }

    function setWidgetClickThrough(key, on) {
        if (!key || key === "")
            return
        ConfigStore.set("m3.widget." + key + ".clickThrough", !!on)
        widgetLockRev += 1
    }

    function allWidgetsLocked() {
        const _r = widgetLockRev
        const _t = widgetResetGen
        const keys = ["userCard", "worldClock", "digitalClock", "cookieClock", "mondClock", "flipClock", "modularClock", "media", "weather", "resources", "calendar", "notes", "todo"]
        let anyShown = false
        for (let i = 0; i < keys.length; ++i) {
            if (isWidgetShown(keys[i])) {
                anyShown = true
                if (!ConfigStore.boolValue("m3.widget." + keys[i] + ".locked", false))
                    return false
            }
        }
        return anyShown
    }

    function setAllWidgetsLocked(on) {
        const keys = ["userCard", "worldClock", "digitalClock", "cookieClock", "mondClock", "flipClock", "modularClock", "media", "weather", "resources", "calendar", "notes", "todo"]
        for (let i = 0; i < keys.length; ++i)
            ConfigStore.set("m3.widget." + keys[i] + ".locked", !!on)
        widgetLockRev += 1
    }

    function allWidgetsClickThrough() {
        const _r = widgetLockRev
        const _t = widgetResetGen
        const keys = ["userCard", "worldClock", "digitalClock", "cookieClock", "mondClock", "flipClock", "modularClock", "media", "weather", "resources", "calendar", "notes", "todo"]
        let anyShown = false
        for (let i = 0; i < keys.length; ++i) {
            if (isWidgetShown(keys[i])) {
                anyShown = true
                if (!ConfigStore.boolValue("m3.widget." + keys[i] + ".clickThrough", false))
                    return false
            }
        }
        return anyShown
    }

    function setAllWidgetsClickThrough(on) {
        const keys = ["userCard", "worldClock", "digitalClock", "cookieClock", "mondClock", "flipClock", "modularClock", "media", "weather", "resources", "calendar", "notes", "todo"]
        for (let i = 0; i < keys.length; ++i)
            ConfigStore.set("m3.widget." + keys[i] + ".clickThrough", !!on)
        widgetLockRev += 1
    }

    function widgetUseSynced(key) {
        const _r = colorRev
        const _t = widgetResetGen
        if (!key || key === "")
            return true
        return ConfigStore.boolValue("m3.widget." + key + ".useSynced", true)
    }

    function widgetCustomHex(key) {
        const _r = colorRev
        const _t = widgetResetGen
        if (!key || key === "")
            return globalCustomHex
        return ConfigStore.stringValue("m3.widget." + key + ".colorHex", "#7AE0B8")
    }

    function setWidgetColorConfig(key, useSynced, hexStr) {
        if (!key || key === "")
            return
        ConfigStore.set("m3.widget." + key + ".useSynced", !!useSynced)
        if (/^#[0-9A-Fa-f]{6}$/.test(hexStr || ""))
            ConfigStore.set("m3.widget." + key + ".colorHex", hexStr.toUpperCase())
        colorRev += 1
    }

    function setGlobalColorConfig(useSynced, hexStr) {
        ConfigStore.set("m3.color.useSynced", !!useSynced)
        if (/^#[0-9A-Fa-f]{6}$/.test(hexStr || ""))
            ConfigStore.set("m3.color.customHex", hexStr.toUpperCase())
        colorRev += 1
    }

    function widgetPalette(key) {
        const _r = colorRev
        const _t = widgetResetGen
        if (widgetUseSynced(key)) {
            return {
                synced: true,
                accent: colPrimary,
                primary: colPrimary,
                onPrimary: colOnPrimary,
                primaryContainer: colPrimaryContainer,
                onPrimaryContainer: colOnPrimaryContainer,
                secondary: colSecondary,
                secondaryContainer: colSecondaryContainer,
                tertiary: colTertiary,
                tertiaryContainer: colTertiaryContainer,
                layer0: colLayer0,
                layer1: colLayer1,
                layer2: colLayer2,
                surfaceVariant: colSurfaceVariant,
                onSurfaceVariant: colOnSurfaceVariant,
                onLayer0: colOnLayer0,
                onLayer1: colOnLayer1,
                border: colLayer0Border
            }
        }
        const c = parseHexColor(widgetCustomHex(key), colPrimary)
        const neutral = (c.hslSaturation <= 0.06)
        const h = (!neutral && c.hslHue >= 0) ? c.hslHue : 0.43
        const s = neutral ? 0.04 : Math.max(0.28, Math.min(0.68, c.hslSaturation))
        const h2 = (h + 0.04) % 1.0
        const h3 = (h + 0.14) % 1.0
        const onPrim = (c.hslLightness > 0.54) ? Qt.color("#111827") : Qt.color("#F8FAFC")
        const prim = (c.hslLightness < 0.28) ? Qt.hsla(h, neutral ? 0.0 : s, 0.72, 1.0) : c
        return {
            synced: false,
            accent: c,
            primary: prim,
            onPrimary: (prim.hslLightness > 0.54) ? Qt.color("#111827") : onPrim,
            primaryContainer: Qt.hsla(h, s * 0.48, 0.23, 0.92),
            onPrimaryContainer: Qt.hsla(h, neutral ? 0.05 : 0.22, 0.94, 1.0),
            secondary: Qt.hsla(h2, s * 0.82, 0.75, 1.0),
            secondaryContainer: Qt.hsla(h2, s * 0.38, 0.24, 0.92),
            tertiary: Qt.hsla(h3, Math.min(0.70, s * 0.95), 0.76, 1.0),
            tertiaryContainer: Qt.hsla(h3, s * 0.40, 0.24, 0.92),
            layer0: Qt.hsla(h, s * 0.25, 0.09, 0.90),
            layer1: Qt.hsla(h, s * 0.28, 0.14, 0.94),
            layer2: Qt.hsla(h, s * 0.30, 0.19, 0.95),
            surfaceVariant: Qt.hsla(h, s * 0.22, 0.17, 0.86),
            onSurfaceVariant: Qt.hsla(h, neutral ? 0.05 : 0.18, 0.84, 1.0),
            onLayer0: Qt.hsla(h, neutral ? 0.04 : 0.14, 0.94, 1.0),
            onLayer1: Qt.hsla(h, neutral ? 0.05 : 0.16, 0.80, 1.0),
            border: Qt.hsla(h, s * 0.28, 0.42, 0.36)
        }
    }

    readonly property string barEdge: themeHub ? themeHub.barEdge : "top"
    readonly property bool barVertical: barEdge === "left" || barEdge === "right"
    readonly property bool barAutoHide: themeHub ? themeHub.barAutoHide : false
    readonly property string dockEdge: themeHub ? themeHub.dockEdge : "bottom"
    readonly property bool dockVertical: dockEdge === "left" || dockEdge === "right"
    readonly property bool unifiedBarDock: barEdge === dockEdge
    readonly property int barThickness: unifiedBarDock ? (barVertical ? 58 : 54) : (barVertical ? 46 : 40)
    readonly property bool dockPinned: themeHub ? !themeHub.dockAutoHide : true
    readonly property bool mediaAutoHide: {
        const _r = prefsRev
        const _t = widgetResetGen
        return ConfigStore.boolValue("m3.media.autoHide", true)
    }
    readonly property bool cornersEnabled: {
        const _r = prefsRev
        const _t = widgetResetGen
        return ConfigStore.boolValue("m3.corners.enabled", true)
    }
    readonly property bool showPinButton: {
        const _r = prefsRev
        const _t = widgetResetGen
        return ConfigStore.boolValue("m3.bar.showPinButton", false)
    }
    function setMediaAutoHide(v) { ConfigStore.set("m3.media.autoHide", !!v); prefsRev += 1 }
    function setCornersEnabled(v) { ConfigStore.set("m3.corners.enabled", !!v); prefsRev += 1 }
    function setShowPinButton(v) { ConfigStore.set("m3.bar.showPinButton", !!v); prefsRev += 1 }

    // Live DWM Window Preview Preferences (both default OFF) & State
    readonly property bool previewStandalone: {
        const _r = prefsRev
        const _t = widgetResetGen
        return ConfigStore.boolValue("m3.dock.previewStandalone", false)
    }
    readonly property bool previewUnified: {
        const _r = prefsRev
        const _t = widgetResetGen
        return ConfigStore.boolValue("m3.dock.previewUnified", false)
    }
    function setPreviewStandalone(v) {
        ConfigStore.set("m3.dock.previewStandalone", !!v)
        prefsRev += 1
        if (!v && !unifiedBarDock) closeDockPreview()
    }
    function setPreviewUnified(v) {
        ConfigStore.set("m3.dock.previewUnified", !!v)
        prefsRev += 1
        if (!v && unifiedBarDock) closeDockPreview()
    }

    property string previewTarget: ""
    property string previewAppName: ""
    property var previewWindows: []
    property int previewAnchorX: 960
    property int previewAnchorY: 540
    property bool previewCardHovered: false
    property bool previewMounted: false
    readonly property bool previewActive: previewTarget !== "" && (previewWindows || []).length > 0

    property string _pendPrevTarget: ""
    property string _pendPrevName: ""
    property int _pendPrevX: 960
    property int _pendPrevY: 540

    Timer {
        id: m3PreviewShowTimer
        interval: 220
        repeat: false
        onTriggered: {
            if (m3Root._pendPrevTarget === "")
                return
            const wins = WindowTracker.windowsForTarget(m3Root._pendPrevTarget) || []
            if (wins.length === 0)
                return
            m3Root.previewMounted = true
            m3Root.previewTarget = m3Root._pendPrevTarget
            m3Root.previewAppName = m3Root._pendPrevName
            m3Root.previewAnchorX = m3Root._pendPrevX
            m3Root.previewAnchorY = m3Root._pendPrevY
            m3Root.previewWindows = wins
        }
    }
    Timer {
        id: m3PreviewHideTimer
        interval: 240
        repeat: false
        onTriggered: {
            if (!m3Root.previewCardHovered)
                m3Root.closeDockPreview()
        }
    }

    function scheduleDockPreview(target, name, ax, ay, isUnifiedSource) {
        const enabled = isUnifiedSource ? previewUnified : previewStandalone
        if (!enabled || !target || target === "")
            return
        m3PreviewHideTimer.stop()
        _pendPrevTarget = target
        _pendPrevName = name || "App"
        _pendPrevX = ax
        _pendPrevY = ay
        if (previewActive && previewTarget === target) {
            previewAnchorX = ax
            previewAnchorY = ay
            previewWindows = WindowTracker.windowsForTarget(target) || []
            return
        }
        m3PreviewShowTimer.restart()
    }
    function keepDockPreviewOpen() { m3PreviewHideTimer.stop() }
    function cancelDockPreviewSoon() {
        m3PreviewShowTimer.stop()
        _pendPrevTarget = ""
        m3PreviewHideTimer.restart()
    }
    function refreshDockPreview() {
        if (previewTarget === "") return
        const wins = WindowTracker.windowsForTarget(previewTarget) || []
        if (wins.length === 0) closeDockPreview()
        else previewWindows = wins
    }
    function closeDockPreview() {
        m3PreviewShowTimer.stop()
        m3PreviewHideTimer.stop()
        _pendPrevTarget = ""
        previewTarget = ""
        previewWindows = []
    }

    function barPopupX(popW, align) {
        if (barEdge === "left")
            return barThickness + 10
        if (barEdge === "right")
            return Math.max(12, sw - popW - barThickness - 10)
        if (align === "center")
            return Math.round((sw - popW) * 0.5)
        return Math.max(12, sw - popW - 14)
    }
    function barPopupY(popH) {
        if (barEdge === "bottom")
            return Math.max(12, sh - popH - barThickness - 8)
        if (barVertical)
            return Math.max(12, sh - popH - 16)
        return barThickness + 6
    }

    property date nowDate: new Date()

    Timer {
        interval: 1000
        repeat: true
        running: !m3Root.fullscreenActive
        onTriggered: m3Root.nowDate = new Date()
    }

    function colorToHexStr(c) {
        if (!c) return "#7AE0B8"
        const hByte = v => {
            const s = Math.max(0, Math.min(255, Math.round(v * 255))).toString(16).toUpperCase()
            return s.length < 2 ? ("0" + s) : s
        }
        return "#" + hByte(c.r) + hByte(c.g) + hByte(c.b)
    }

    Timer {
        id: m3TermSyncTimer
        interval: 160
        repeat: false
        running: true
        onTriggered: {
            if (typeof TerminalService !== "undefined" && TerminalService.syncColorsEnabled)
                TerminalService.syncPalette(m3Root.colorToHexStr(m3Root.seedColor), true)
        }
    }
    onSeedColorChanged: m3TermSyncTimer.restart()

    Timer {
        id: m3LiveBootSyncTimer
        interval: 400
        repeat: false
        running: true
        onTriggered: {
            const pal = WallpaperService.extractCurrentPalette()
            if (pal && pal.isDark !== undefined) {
                m3Root.wallpaperIsDark = !!pal.isDark
                ConfigStore.set("m3.wallpaper.isDark", m3Root.wallpaperIsDark)
            }
            if (m3Root.globalUseSyncedColor && pal && pal.accentA && m3Root.themeHub) {
                m3Root.themeHub.applyWallpaperPalette(pal)
                if (WallpaperService.liveWallpaperSync)
                    WallpaperService.resyncWallpaperPalette()
            }
        }
    }

    Connections {
        target: WallpaperService
        function onLivePaletteChanged(pal) {
            if (pal && pal.isDark !== undefined) {
                m3Root.wallpaperIsDark = !!pal.isDark
                ConfigStore.set("m3.wallpaper.isDark", m3Root.wallpaperIsDark)
            }
        }
        function onCurrentWallpaperChanged() {
            const pal = WallpaperService.extractCurrentPalette()
            if (pal && pal.isDark !== undefined) {
                m3Root.wallpaperIsDark = !!pal.isDark
                ConfigStore.set("m3.wallpaper.isDark", m3Root.wallpaperIsDark)
            }
        }
    }

    function viShortDay(d) {
        return m3Root.isVi
            ? ["CN", "T2", "T3", "T4", "T5", "T6", "T7"][d.getDay()]
            : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.getDay()]
    }
    function viFullDay(d) {
        return ["Chủ Nhật", "Thứ Hai", "Thứ Ba", "Thứ Tư", "Thứ Năm", "Thứ Sáu", "Thứ Bảy"][d.getDay()]
    }
    function viMonthYear(y, m) {
        return m3Root.isVi
            ? ("Tháng " + (m + 1) + ", " + y)
            : Qt.formatDate(new Date(y, m, 1), "MMMM yyyy")
    }
    function viFullDate(d) {
        return m3Root.isVi
            ? (viFullDay(d) + ", " + d.getDate() + " tháng " + (d.getMonth() + 1) + ", " + d.getFullYear())
            : Qt.formatDateTime(d, "dddd, MMMM d, yyyy")
    }

    function weatherQuip() {
        const desc = (WeatherService.conditionText || "").toLowerCase()
        if (desc.indexOf("rain") >= 0 || desc.indexOf("shower") >= 0 || desc.indexOf("mưa") >= 0)
            return { text: m3Root.tr("• rainy outside, grab a warm coffee", "• trời mưa, làm tách cà phê nhé"), icon: "coffee", fb: "☕" }
        if (desc.indexOf("clear") >= 0 || desc.indexOf("sun") >= 0 || desc.indexOf("nắng") >= 0 || desc.indexOf("quang") >= 0)
            return { text: m3Root.tr("• lovely skies, get some fresh air", "• trời đẹp, ra ngoài hít thở thôi"), icon: "eco", fb: "🌿" }
        if (desc.indexOf("cloud") >= 0 || desc.indexOf("overcast") >= 0 || desc.indexOf("mây") >= 0)
            return { text: m3Root.tr("• looks cloudy out there today", "• hôm nay trời hơi nhiều mây"), icon: "cloud", fb: "☁" }
        if (desc.indexOf("snow") >= 0 || desc.indexOf("tuyết") >= 0)
            return { text: m3Root.tr("• snowing outside right now", "• ngoài trời đang có tuyết"), icon: "ac_unit", fb: "❄" }
        if (WeatherService.conditionText !== "")
            return { text: "• " + WeatherService.conditionText.toLowerCase(), icon: "thermostat", fb: "🌡" }
        return { text: m3Root.tr("• looks cloudy out there today", "• hôm nay trời hơi nhiều mây"), icon: "cloud", fb: "☁" }
    }

    function wmoSymbol(code) {
        const c = Number(code) || 0
        if (c === 0) return "clear_day"
        if (c <= 3) return "partly_cloudy_day"
        if (c === 45 || c === 48) return "foggy"
        if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "rainy"
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "ac_unit"
        if (c >= 95) return "thunderstorm"
        return "cloud"
    }

    function fmtWorldTime(d, offsetHours) {
        let h = d.getUTCHours() + offsetHours
        while (h < 0) h += 24
        while (h >= 24) h -= 24
        const m = d.getUTCMinutes()
        const isDay = (h >= 6 && h < 18)
        const ap = h >= 12 ? "CH" : "SA"
        const h12 = (h % 12 === 0) ? 12 : (h % 12)
        return {
            text: (h12 < 10 ? "0" : "") + h12 + ":" + (m < 10 ? "0" : "") + m + " " + ap,
            isDay: isDay
        }
    }

    readonly property var m3DockApps: {
        const list = []
        const seen = {}
        const pinned = AppLauncher.pinnedApps || []
        for (let i = 0; i < pinned.length; ++i) {
            const p = pinned[i]
            if (!p || !p.target) continue
            const k = p.target.toLowerCase()
            seen[k] = true
            const st = WindowTracker.stateForTarget(p.target)
            list.push({
                name: p.name || "",
                target: p.target,
                args: p.args || "",
                pinned: true,
                running: !!(st && st.running),
                active: !!(st && st.active)
            })
        }
        const running = WindowTracker.runningApps || []
        for (let r = 0; r < running.length; ++r) {
            const ra = running[r]
            if (!ra || !ra.target) continue
            const rk = ra.target.toLowerCase()
            if (!seen[rk]) {
                seen[rk] = true
                list.push({
                    name: ra.name || "",
                    target: ra.target,
                    args: "",
                    pinned: false,
                    running: true,
                    active: !!ra.active
                })
            }
        }
        return list
    }

    readonly property var filteredApps: {
        const all = AppLauncher.installedApps || []
        const q = launcherQuery.trim().toLowerCase()
        if (q === "")
            return all
        const out = []
        for (let i = 0; i < all.length; ++i) {
            const a = all[i]
            if (!a || !a.name) continue
            if (a.name.toLowerCase().indexOf(q) >= 0)
                out.push(a)
        }
        return out
    }

    readonly property var calendarCells: {
        const cells = []
        const firstDay = new Date(calYear, calMonth, 1).getDay() // 0=Sun..6=Sat
        const monFirstOffset = (firstDay + 6) % 7
        const daysInMonth = new Date(calYear, calMonth + 1, 0).getDate()
        const prevMonthDays = new Date(calYear, calMonth, 0).getDate()
        const todayY = nowDate.getFullYear()
        const todayM = nowDate.getMonth()
        const todayD = nowDate.getDate()

        for (let p = monFirstOffset - 1; p >= 0; --p) {
            cells.push({ day: prevMonthDays - p, curMonth: false, isToday: false })
        }
        for (let d = 1; d <= daysInMonth; ++d) {
            cells.push({
                day: d,
                curMonth: true,
                isToday: (calYear === todayY && calMonth === todayM && d === todayD)
            })
        }
        while (cells.length < 42) {
            cells.push({ day: cells.length - (monFirstOffset + daysInMonth) + 1, curMonth: false, isToday: false })
        }
        return cells
    }

    // =========================================================================
    // Reusable Zero-Lag Draggable + Resizable Desktop Widget (60fps throttled!)
    // =========================================================================
    component M3DraggableWidget: PanelWindow {
        id: dwWin
        required property string widgetKey
        property string widgetTitle: widgetKey
        readonly property var pal: m3Root.widgetPalette(widgetKey)
        required property int defaultX
        required property int defaultY
        required property int baseW
        required property int baseH

        property int scaleRev: 0
        readonly property int resetToken: m3Root.widgetResetGen
        readonly property real savedScale: {
            const _t = resetToken
            const _r = scaleRev
            return Math.max(0.55, Math.min(1.85, ConfigStore.intValue("m3.widget." + widgetKey + ".scalePct", 100) / 100.0))
        }
        property bool resizingNow: false
        property real liveScale: 1.0
        property int liveX: 0
        property int liveY: 0
        property double lastResizeMs: 0
        readonly property real effScale: resizingNow ? liveScale : savedScale
        readonly property real k: m3Root.uiScale * effScale

        readonly property bool isShown: m3Root.isWidgetShown(widgetKey)
        readonly property bool isLocked: m3Root.widgetLocked(widgetKey)
        readonly property bool isClickThrough: m3Root.widgetClickThrough(widgetKey)
        readonly property int rotDeg: m3Root.widgetRotation(widgetKey)
        readonly property real rotRad: Math.abs(rotDeg) * Math.PI / 180.0
        readonly property real rotCos: Math.abs(Math.cos(rotRad))
        readonly property real rotSin: Math.abs(Math.sin(rotRad))
        readonly property int rotPad: (rotDeg === 0) ? 0 : 8
        readonly property int unrotW: Math.round(baseW * k)
        readonly property int unrotH: Math.round(baseH * k)
        readonly property int targetW: (rotDeg === 0)
            ? unrotW
            : Math.max(40, Math.ceil((baseW * rotCos + baseH * rotSin) * k) + rotPad)
        readonly property int targetH: (rotDeg === 0)
            ? unrotH
            : Math.max(40, Math.ceil((baseW * rotSin + baseH * rotCos) * k) + rotPad)
        readonly property int padX: Math.round((targetW - unrotW) * 0.5)
        readonly property int padY: Math.round((targetH - unrotH) * 0.5)
        readonly property int savedX: {
            const _t = resetToken
            const _r = scaleRev
            return ConfigStore.intValue("m3.widget." + widgetKey + ".x", -9999)
        }
        readonly property int savedY: {
            const _t = resetToken
            const _r = scaleRev
            return ConfigStore.intValue("m3.widget." + widgetKey + ".y", -9999)
        }
        readonly property int rawX: (savedX > -5000 && savedX < m3Root.sw + 2000) ? savedX : defaultX
        readonly property int rawY: (savedY > -5000 && savedY < m3Root.sh + 2000) ? savedY : defaultY
        readonly property int minKeepW: Math.min(80, Math.max(48, Math.round(targetW * 0.4)))
        readonly property int minKeepH: Math.min(60, Math.max(40, Math.round(targetH * 0.4)))
        readonly property int minAllowedX: Math.min(m3Root.sw - minKeepW, (!m3Root.unifiedBarDock && m3Root.barEdge === "left" && !m3Root.barAutoHide) ? Math.max(-targetW + minKeepW, m3Root.barThickness - 24) : (-targetW + minKeepW))
        readonly property int maxAllowedX: Math.max(minAllowedX, m3Root.sw - minKeepW)
        readonly property int minAllowedY: Math.min(m3Root.sh - minKeepH, (m3Root.barEdge === "top" && !m3Root.barAutoHide) ? Math.max(0, m3Root.barThickness - 16) : (-targetH + minKeepH))
        readonly property int maxAllowedY: Math.max(minAllowedY, m3Root.sh - minKeepH)
        readonly property int targetX: Math.max(minAllowedX, Math.min(maxAllowedX, rawX - padX))
        readonly property int targetY: Math.max(minAllowedY, Math.min(maxAllowedY, rawY - padY))

        property bool allowFocus: false
        property bool draggingNow: false
        property double lastDragMs: 0
        readonly property bool isHovered: dwWinHover.hovered

        function computeRotatedMask() {
            if ((rotDeg % 90) === 0 || m3Root.widgetEditMode || resizingNow)
                return []
            const w = targetW
            const h = targetH
            if (w <= 0 || h <= 0)
                return []
            const cx = w * 0.5
            const cy = h * 0.5
            const hw = unrotW * 0.5 + 8
            const hh = unrotH * 0.5 + 8
            const rad = rotDeg * Math.PI / 180.0
            const c = Math.cos(rad)
            const s = Math.sin(rad)
            const corners = [
                [-hw, -hh],
                [ hw, -hh],
                [ hw,  hh],
                [-hw,  hh]
            ]
            const pts = []
            for (let i = 0; i < 4; ++i) {
                const px = corners[i][0]
                const py = corners[i][1]
                pts.push({ x: cx + px * c - py * s, y: cy + px * s + py * c })
            }
            const step = Math.max(4, Math.ceil(h / 28))
            const out = []
            for (let y0 = 0; y0 < h; y0 += step) {
                const y1 = Math.min(h, y0 + step)
                let minX = w + 1
                let maxX = -1
                for (let i = 0; i < 4; ++i) {
                    const a = pts[i]
                    const b = pts[(i + 1) % 4]
                    if (a.y >= y0 && a.y <= y1) {
                        if (a.x < minX) minX = a.x
                        if (a.x > maxX) maxX = a.x
                    }
                    const dy = b.y - a.y
                    if (Math.abs(dy) > 0.0001) {
                        const ys = [y0, y1]
                        for (let kIdx = 0; kIdx < 2; ++kIdx) {
                            const yt = ys[kIdx]
                            const t = (yt - a.y) / dy
                            if (t >= 0.0 && t <= 1.0) {
                                const xi = a.x + t * (b.x - a.x)
                                if (xi < minX) minX = xi
                                if (xi > maxX) maxX = xi
                            }
                        }
                    }
                }
                const rx = Math.max(0, Math.floor(minX))
                const rx2 = Math.min(w, Math.ceil(maxX))
                if (rx2 > rx)
                    out.push({ x: rx, y: y0, width: rx2 - rx, height: y1 - y0 })
            }
            return out
        }

        function syncGeo() {
            if (!draggingNow && !resizingNow)
                setPanelGeometry(targetX, targetY, targetW, targetH)
        }

        visible: isShown
        desktopLayer: true
        desktopAllowFocus: allowFocus
        clickThrough: isClickThrough && !m3Root.widgetEditMode && !resizingNow
        mask: {
            const _r = rotDeg
            const _w = targetW
            const _h = targetH
            const _e = m3Root.widgetEditMode
            const _z = resizingNow
            return computeRotatedMask()
        }
        color: "transparent"

        Component.onCompleted: syncGeo()
        onTargetXChanged: syncGeo()
        onTargetYChanged: syncGeo()
        onTargetWChanged: syncGeo()
        onTargetHChanged: syncGeo()
        onVisibleChanged: if (visible) syncGeo()

        default property alias body: scaleHost.data

        Item {
            id: scaleHost
            anchors.centerIn: parent
            width: dwWin.baseW
            height: dwWin.baseH
            transformOrigin: Item.Center
            scale: dwWin.k
            rotation: dwWin.rotDeg

            MouseArea {
                id: dwDragMa
                anchors.fill: parent
                z: -10
                enabled: !dwWin.isLocked && !dwWin.isClickThrough
                acceptedButtons: Qt.LeftButton
                cursorShape: (dwWin.isLocked || dwWin.isClickThrough) ? Qt.ArrowCursor : (dwWin.draggingNow ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                onPressed: {
                    dwWin.draggingNow = true
                    dwWin.lastDragMs = Date.now()
                    dwWin.beginNativeDrag(dwWin.minAllowedX, dwWin.minAllowedY, dwWin.maxAllowedX, dwWin.maxAllowedY)
                }
                onPositionChanged: {
                    if (!dwWin.draggingNow)
                        return
                    const now = Date.now()
                    if ((now - dwWin.lastDragMs) >= 16) {
                        dwWin.lastDragMs = now
                        dwWin.stepNativeDrag()
                    }
                }
                onReleased: {
                    if (dwWin.draggingNow) {
                        dwWin.stepNativeDrag()
                        dwWin.endNativeDrag()
                        dwWin.draggingNow = false
                        ConfigStore.set("m3.widget." + dwWin.widgetKey + ".x", dwWin.x + dwWin.padX)
                        ConfigStore.set("m3.widget." + dwWin.widgetKey + ".y", dwWin.y + dwWin.padY)
                        dwWin.scaleRev += 1
                    }
                }
                onCanceled: {
                    if (dwWin.draggingNow) {
                        dwWin.endNativeDrag()
                        dwWin.draggingNow = false
                    }
                }
            }
        }

        // Unscaled Overlay Chrome for Edit Mode & Smooth 4-Corner Resizing
        Item {
            id: dwChromeLayer
            anchors.fill: parent
            z: 50

            Item {
                id: dwHitBox
                anchors.centerIn: parent
                width: dwWin.unrotW
                height: dwWin.unrotH
                rotation: dwWin.rotDeg

                HoverHandler { id: dwWinHover }

                TapHandler {
                    id: dwRightClickTap
                    acceptedButtons: Qt.RightButton
                    onTapped: Qt.callLater(() => m3Root.openWidgetColorEditor(dwWin.widgetKey, dwWin.widgetTitle))
                }

                MouseArea {
                    id: dwEditClickMa
                    anchors.fill: parent
                    z: 2
                    visible: m3Root.widgetEditMode
                    enabled: !dwWin.isLocked
                    acceptedButtons: Qt.LeftButton
                    cursorShape: dwWin.isLocked ? Qt.ArrowCursor : (dwWin.draggingNow ? Qt.ClosedHandCursor : Qt.OpenHandCursor)
                    onPressed: {
                        dwWin.draggingNow = true
                        dwWin.lastDragMs = Date.now()
                        dwWin.beginNativeDrag(dwWin.minAllowedX, dwWin.minAllowedY, dwWin.maxAllowedX, dwWin.maxAllowedY)
                    }
                    onPositionChanged: {
                        if (!dwWin.draggingNow)
                            return
                        const now = Date.now()
                        if ((now - dwWin.lastDragMs) >= 16) {
                            dwWin.lastDragMs = now
                            dwWin.stepNativeDrag()
                        }
                    }
                    onReleased: {
                        if (dwWin.draggingNow) {
                            dwWin.stepNativeDrag()
                            dwWin.endNativeDrag()
                            dwWin.draggingNow = false
                            ConfigStore.set("m3.widget." + dwWin.widgetKey + ".x", dwWin.x + dwWin.padX)
                            ConfigStore.set("m3.widget." + dwWin.widgetKey + ".y", dwWin.y + dwWin.padY)
                            dwWin.scaleRev += 1
                        }
                    }
                    onCanceled: {
                        if (dwWin.draggingNow) {
                            dwWin.endNativeDrag()
                            dwWin.draggingNow = false
                        }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Math.round(28 * dwWin.k)
                    color: "transparent"
                    border.width: 2
                    border.color: m3Root.colPrimary
                    visible: m3Root.widgetEditMode || dwWin.resizingNow
                }

                Repeater {
                    model: [
                        { east: false, south: false },
                        { east: true,  south: false },
                        { east: false, south: true  },
                        { east: true,  south: true  }
                    ]
                    delegate: Item {
                        id: dwCornerGrip
                        required property var modelData
                        readonly property bool east: modelData.east
                        readonly property bool south: modelData.south

                        visible: m3Root.widgetEditMode || dwWin.resizingNow || (east && south && dwWinHover.hovered && !dwWin.isLocked && !dwWin.isClickThrough)
                        x: east ? (dwHitBox.width - 22) : -2
                        y: south ? (dwHitBox.height - 22) : -2
                        width: 24; height: 24
                        z: 6

                        Rectangle {
                            anchors.centerIn: parent
                            width: (dwCornerMa.containsMouse || dwCornerMa.pressed) ? 16 : 12
                            height: width
                            radius: width * 0.5
                            color: m3Root.colPrimary
                            border.width: 2; border.color: m3Root.colLayer0
                            Behavior on width { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
                        }

                        MouseArea {
                            id: dwCornerMa
                            anchors.fill: parent
                            hoverEnabled: true
                            preventStealing: true
                            cursorShape: (dwCornerGrip.east === dwCornerGrip.south) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor

                            property real startGx: 0
                            property real startGy: 0
                            property real startAnchorGx: 0
                            property real startAnchorGy: 0
                            property real startCenterGx: 0
                            property real startCenterGy: 0
                            property real startVecX: 1
                            property real startVecY: 1
                            property real startVecLen2: 100
                            property real startScale: 1.0
                            property bool didResizeMove: false

                            onPressed: mouse => {
                                const gp = mapToGlobal(mouse.x, mouse.y)
                                const oppG = dwHitBox.mapToGlobal(dwCornerGrip.east ? 0 : dwHitBox.width, dwCornerGrip.south ? 0 : dwHitBox.height)
                                const ctrG = dwHitBox.mapToGlobal(dwHitBox.width * 0.5, dwHitBox.height * 0.5)
                                startGx = gp.x
                                startGy = gp.y
                                startAnchorGx = oppG.x
                                startAnchorGy = oppG.y
                                startCenterGx = ctrG.x
                                startCenterGy = ctrG.y
                                startVecX = gp.x - oppG.x
                                startVecY = gp.y - oppG.y
                                startVecLen2 = Math.max(100.0, startVecX * startVecX + startVecY * startVecY)
                                startScale = dwWin.effScale
                                didResizeMove = false
                                dwWin.liveScale = startScale
                                dwWin.liveX = dwWin.x
                                dwWin.liveY = dwWin.y
                                dwWin.lastResizeMs = 0
                                dwWin.resizingNow = true
                            }
                            onPositionChanged: mouse => {
                                if (!pressed || !dwWin.resizingNow)
                                    return
                                const now = Date.now()
                                if ((now - dwWin.lastResizeMs) < 16)
                                    return
                                dwWin.lastResizeMs = now
                                const gp = mapToGlobal(mouse.x, mouse.y)
                                const curVx = gp.x - startAnchorGx
                                const curVy = gp.y - startAnchorGy
                                const proj = (curVx * startVecX + curVy * startVecY) / startVecLen2
                                const clamped = Math.max(0.55, Math.min(1.85, startScale * proj))
                                const ratio = clamped / Math.max(0.01, startScale)
                                const newCx = startAnchorGx + (startCenterGx - startAnchorGx) * ratio
                                const newCy = startAnchorGy + (startCenterGy - startAnchorGy) * ratio
                                const newK = m3Root.uiScale * clamped
                                const nw = (dwWin.rotDeg === 0)
                                    ? Math.round(dwWin.baseW * newK)
                                    : Math.max(40, Math.ceil((dwWin.baseW * dwWin.rotCos + dwWin.baseH * dwWin.rotSin) * newK) + dwWin.rotPad)
                                const nh = (dwWin.rotDeg === 0)
                                    ? Math.round(dwWin.baseH * newK)
                                    : Math.max(40, Math.ceil((dwWin.baseW * dwWin.rotSin + dwWin.baseH * dwWin.rotCos) * newK) + dwWin.rotPad)
                                const nx = Math.max(0, Math.min(Math.max(0, m3Root.sw - nw), Math.round(newCx - nw * 0.5)))
                                const ny = Math.max(36, Math.min(Math.max(36, m3Root.sh - nh), Math.round(newCy - nh * 0.5)))
                                didResizeMove = true
                                dwWin.liveScale = clamped
                                dwWin.liveX = nx
                                dwWin.liveY = ny
                                dwWin.setPanelGeometry(nx, ny, nw, nh)
                            }
                            function finishCornerResize() {
                                if (!dwWin.resizingNow)
                                    return
                                const pct = Math.max(55, Math.min(185, Math.round(dwWin.liveScale * 100)))
                                ConfigStore.set("m3.widget." + dwWin.widgetKey + ".scalePct", pct)
                                if (didResizeMove) {
                                    const finalK = m3Root.uiScale * (pct / 100.0)
                                    const finalW0 = Math.round(dwWin.baseW * finalK)
                                    const finalH0 = Math.round(dwWin.baseH * finalK)
                                    const finalW = (dwWin.rotDeg === 0)
                                        ? finalW0
                                        : Math.max(40, Math.ceil((dwWin.baseW * dwWin.rotCos + dwWin.baseH * dwWin.rotSin) * finalK) + dwWin.rotPad)
                                    const finalH = (dwWin.rotDeg === 0)
                                        ? finalH0
                                        : Math.max(40, Math.ceil((dwWin.baseW * dwWin.rotSin + dwWin.baseH * dwWin.rotCos) * finalK) + dwWin.rotPad)
                                    const finalPadX = Math.round((finalW - finalW0) * 0.5)
                                    const finalPadY = Math.round((finalH - finalH0) * 0.5)
                                    ConfigStore.set("m3.widget." + dwWin.widgetKey + ".x", dwWin.liveX + finalPadX)
                                    ConfigStore.set("m3.widget." + dwWin.widgetKey + ".y", dwWin.liveY + finalPadY)
                                }
                                dwWin.scaleRev += 1
                                dwWin.resizingNow = false
                                dwWin.syncGeo()
                            }
                            onReleased: finishCornerResize()
                            onCanceled: finishCornerResize()
                            onDoubleClicked: {
                                ConfigStore.set("m3.widget." + dwWin.widgetKey + ".scalePct", 100)
                                dwWin.scaleRev += 1
                            }
                        }
                    }
                }
            }

            Row {
                visible: m3Root.widgetEditMode || dwWin.resizingNow
                anchors.top: parent.top; anchors.right: parent.right
                anchors.topMargin: 8; anchors.rightMargin: 8
                spacing: 6
                z: 8

                Rectangle {
                    visible: m3Root.widgetEditMode && (dwWin.isLocked || dwWin.isClickThrough)
                    width: 24; height: 24; radius: 12
                    color: m3Root.colPrimaryContainer
                    border.width: 1; border.color: m3Root.colPrimary
                    Text {
                        anchors.centerIn: parent
                        font.family: m3Root.iconFontName; font.pixelSize: 13
                        text: m3Root.hasSymbols ? (dwWin.isClickThrough ? "do_not_touch" : "lock") : (dwWin.isClickThrough ? "👻" : "🔒")
                        color: m3Root.colPrimary
                    }
                    MouseArea {
                        id: dwLockBadgeMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (dwWin.isClickThrough)
                                m3Root.setWidgetClickThrough(dwWin.widgetKey, false)
                            else
                                m3Root.setWidgetLocked(dwWin.widgetKey, false)
                        }
                    }
                }

                Rectangle {
                    visible: m3Root.widgetEditMode
                    width: 24; height: 24; radius: 12
                    color: dwWin.pal.synced ? m3Root.colLayer0 : dwWin.pal.primary
                    border.width: 1; border.color: m3Root.colPrimary
                    Text {
                        anchors.centerIn: parent
                        font.family: m3Root.iconFontName; font.pixelSize: 13
                        text: m3Root.hasSymbols ? "palette" : "🎨"
                        color: dwWin.pal.synced ? m3Root.colPrimary : dwWin.pal.onPrimary
                    }
                    MouseArea {
                        id: dwColorPillMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.callLater(() => m3Root.openWidgetColorEditor(dwWin.widgetKey, dwWin.widgetTitle))
                    }
                }

                Rectangle {
                    visible: m3Root.widgetEditMode
                    height: 24; width: dwRotRow.implicitWidth + 14; radius: 12
                    color: dwWin.rotDeg !== 0 ? m3Root.colPrimaryContainer : m3Root.colLayer0
                    border.width: 1; border.color: m3Root.colPrimary
                    Row {
                        id: dwRotRow
                        anchors.centerIn: parent
                        spacing: 3
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 13
                            text: m3Root.hasSymbols ? "rotate_right" : "⟳"
                            color: m3Root.colPrimary
                        }
                        Text {
                            visible: dwWin.rotDeg !== 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: dwWin.rotDeg + "°"
                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                            color: m3Root.colPrimary
                        }
                    }
                    MouseArea {
                        id: dwRotPillMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: m3Root.setWidgetRotation(dwWin.widgetKey, dwWin.rotDeg + 15)
                        onDoubleClicked: m3Root.setWidgetRotation(dwWin.widgetKey, 0)
                        onWheel: wheel => m3Root.setWidgetRotation(dwWin.widgetKey, dwWin.rotDeg + (wheel.angleDelta.y > 0 ? 5 : -5))
                    }
                }

                Rectangle {
                    height: 24; width: dwScaleTxt.implicitWidth + 14; radius: 12
                    color: m3Root.colPrimaryContainer
                    border.width: 1; border.color: m3Root.colPrimary
                    Text {
                        id: dwScaleTxt
                        anchors.centerIn: parent
                        text: Math.round(dwWin.effScale * 100) + "%"
                        font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                        color: m3Root.colPrimary
                    }
                    MouseArea {
                        id: dwScalePillMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ConfigStore.set("m3.widget." + dwWin.widgetKey + ".scalePct", 100)
                            dwWin.scaleRev += 1
                        }
                    }
                }

                Rectangle {
                    visible: m3Root.widgetEditMode
                    width: 24; height: 24; radius: 12
                    color: m3Root.colLayer0
                    border.width: 1; border.color: m3Root.colPrimary
                    Text {
                        anchors.centerIn: parent
                        font.family: m3Root.iconFontName; font.pixelSize: 13
                        text: m3Root.hasSymbols ? "close" : "✕"
                        color: m3Root.colOnLayer0
                    }
                    MouseArea {
                        id: dwHideWidgetMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.callLater(() => m3Root.setWidgetShown(dwWin.widgetKey, false))
                    }
                }
            }
        }
    }

    // =========================================================================
    // 1. Adaptive 4-Way Status Bar (Clear Pills <-> Solid Bar + Auto-Hide + Gear)
    // =========================================================================
    PanelWindow {
        id: m3BarWin
        readonly property string edge: m3Root.barEdge
        readonly property bool isVert: edge === "left" || edge === "right"
        readonly property bool isVertical: isVert
        readonly property bool isTop: edge === "top"
        readonly property bool isBot: edge === "bottom"
        readonly property bool isLeft: edge === "left"
        readonly property bool isRight: edge === "right"
        readonly property bool unified: m3Root.unifiedBarDock
        readonly property int thick: unified ? (isVert ? 58 : 54) : (isVert ? 46 : 40)

        readonly property int targetX: isRight ? Math.max(0, m3Root.sw - thick) : 0
        readonly property int targetY: isBot ? Math.max(0, m3Root.sh - thick) : 0
        readonly property int targetW: isVert ? thick : m3Root.sw
        readonly property int targetH: isVert ? m3Root.sh : thick

        readonly property bool barEdgeOverlap: isBot ? WindowTracker.dockOverlap
            : (isLeft ? WindowTracker.leftOverlap
                : (isRight ? WindowTracker.rightOverlap : WindowTracker.topOverlap))
        readonly property bool barEdgeHovered: isBot ? WindowTracker.bottomEdgeHovered
            : (isLeft ? WindowTracker.leftEdgeHovered
                : (isRight ? WindowTracker.rightEdgeHovered : WindowTracker.topEdgeHovered))
        readonly property bool anyBarPopupOpen: m3Root.sidebarOpen || m3Root.weatherPopupOpen || m3Root.calendarPopupOpen || m3Root.wallpaperPickerOpen || m3Root.mediaPopupOpen || m3Root.clipboardPopupOpen || m3Root.trayPopupOpen || m3Root.presetStoreOpen || m3Root.settingsModalOpen || m3Root.launcherOpen || m3Root.dockMenuOpen || m3Root.previewActive || m3Root.dockExtrasOpen
        property int uniDragFromIdx: -1
        property int uniDragToIdx: -1
        property real uniDragStartAxis: 0
        property real uniDragDelta: 0
        property bool uniDragActive: false
        readonly property bool barShouldHide: m3Root.barAutoHide
            && (m3Root.fullscreenActive
                || (barEdgeOverlap
                    && !barEdgeHovered
                    && !m3BarHover.hovered
                    && !anyBarPopupOpen
                    && !m3BarWin.uniDragActive))
        readonly property bool motionOut: m3Root.themeHub ? m3Root.themeHub.motionBarOut : false

        property real barHideK: (barShouldHide || motionOut) ? 1.0 : 0.0
        Behavior on barHideK {
            NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] }
        }

        readonly property bool barSolid: WindowTracker.desktopOccluded || barEdgeOverlap || unified
        property real solidK: barSolid ? 1.0 : 0.0
        Behavior on solidK {
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }

        visible: !m3Root.barAutoHide || (!m3Root.fullscreenActive && (!barShouldHide || barHideK < 0.99 || barEdgeHovered))
        acceptFileDrops: unified
        x: targetX; y: targetY; width: targetW; height: targetH
        // Keep AppBar workarea reserved across fullscreen/Game Mode so maximized apps stay fitted on Alt-Tab
        reserveTopBar: !m3Root.barAutoHide
        reserveEdge: edge
        reserveHeight: m3Root.barAutoHide ? 0 : thick
        clickThrough: m3Root.fullscreenActive || (m3Root.barAutoHide && barHideK > 0.85)
        blurBehind: false
        color: "transparent"

        onFilesDropped: files => {
            if (!m3BarWin.unified)
                return
            const list = files
            Qt.callLater(() => AppLauncher.pinDroppedFiles(list))
        }

        readonly property int computedMaxTraySlots: {
            if (!isVert && !unified) {
                const baseRightW = m3BarMediaPill.width + 6 + m3BarRightRestRow.implicitWidth + 16
                const availW = Math.floor(m3BarWin.width * 0.5 - m3BarCenterPill.width * 0.5 - 28 - baseRightW)
                return availW >= 29 ? Math.min(10, Math.floor((availW - 8) / 21)) : 0
            }
            if (!isVert && unified) {
                const minDockW = Math.min(m3UniHInnerRow.implicitWidth, Math.max(240, Math.round(m3BarWin.width * 0.36)))
                const availW = Math.floor(m3BarWin.width - (m3UniHLeftRow.width + 12) - minDockW - m3UniHRightFixedRow.implicitWidth - 46)
                return availW >= 34 ? Math.min(10, Math.floor((availW - 8) / 27)) : 0
            }
            if (isVert && !unified) {
                const fixedBotH = m3BarVertBotLowerCol.implicitHeight + 16
                const availH = Math.floor(m3BarWin.height * 0.5 - m3BarVertMidPill.height * 0.5 - 24 - fixedBotH)
                const rows = availH >= 31 ? Math.floor((availH - 8) / 23) : 0
                return Math.min(8, Math.max(0, rows))
            }
            const fixedTopH = m3UniVTopCluster.implicitHeight + 10
            const fixedBotH = m3UniVBotTopCol.implicitHeight + 6 + m3UniVBotLowerCol.implicitHeight + 10
            const minDockH = Math.min(m3UniVInnerCol.implicitHeight, Math.max(220, Math.round(m3BarWin.height * 0.38)))
            const availH = Math.floor(m3BarWin.height - fixedTopH - minDockH - fixedBotH - 18)
            const rows = availH >= 33 ? Math.floor((availH - 10) / 25) : 0
            return Math.min(8, Math.max(0, rows))
        }

        Binding {
            target: m3Root.themeHub
            property: "maxPinnedTraySlots"
            when: !!m3Root.themeHub
            value: m3BarWin.computedMaxTraySlots
        }

        Component.onCompleted: syncGeo()
        onTargetXChanged: syncGeo()
        onTargetYChanged: syncGeo()
        onTargetWChanged: syncGeo()
        onTargetHChanged: syncGeo()
        onVisibleChanged: if (visible) syncGeo()

        Item {
            id: m3BarSlideHost
            width: parent.width
            height: parent.height
            x: m3BarWin.isLeft ? Math.round(-m3BarWin.barHideK * (m3BarWin.thick + 8))
               : (m3BarWin.isRight ? Math.round(m3BarWin.barHideK * (m3BarWin.thick + 8)) : 0)
            y: m3BarWin.isTop ? Math.round(-m3BarWin.barHideK * (m3BarWin.thick + 8))
               : (m3BarWin.isBot ? Math.round(m3BarWin.barHideK * (m3BarWin.thick + 8)) : 0)

            HoverHandler { id: m3BarHover }

            // Full-edge solid bar backdrop
            Rectangle {
                anchors.fill: parent
                color: m3Root.colLayer0
                opacity: m3BarWin.solidK
                Rectangle {
                    visible: m3BarWin.isTop || m3BarWin.isBot
                    anchors.left: parent.left; anchors.right: parent.right
                    anchors.top: m3BarWin.isBot ? parent.top : undefined
                    anchors.bottom: m3BarWin.isTop ? parent.bottom : undefined
                    height: 1; color: m3Root.colLayer0Border
                }
                Rectangle {
                    visible: m3BarWin.isVert
                    anchors.top: parent.top; anchors.bottom: parent.bottom
                    anchors.left: m3BarWin.isRight ? parent.left : undefined
                    anchors.right: m3BarWin.isLeft ? parent.right : undefined
                    width: 1; color: m3Root.colLayer0Border
                }
            }

            // =================================================================
            // HORIZONTAL MODE (Top / Bottom)
            // =================================================================
            Item {
                anchors.fill: parent
                visible: !m3BarWin.isVert && !m3BarWin.unified

                // Left Module Cluster: Wi-Fi + BT + Mute + Active App
                Rectangle {
                    anchors.left: parent.left; anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    height: 30; width: m3BarLeftRow.implicitWidth + 22
                    radius: 15
                    color: Qt.rgba(m3Root.colLayer0Clear.r, m3Root.colLayer0Clear.g, m3Root.colLayer0Clear.b, 0.62 * (1.0 - m3BarWin.solidK))
                    border.width: 1
                    border.color: Qt.rgba(m3Root.colLayer0Border.r, m3Root.colLayer0Border.g, m3Root.colLayer0Border.b, 0.36 * (1.0 - m3BarWin.solidK))

                    Row {
                        id: m3BarLeftRow
                        anchors.centerIn: parent
                        spacing: 10

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? (SystemControl.wifiEnabled ? "wifi" : "wifi_off") : "📶"
                            color: SystemControl.wifiEnabled ? m3Root.colOnLayer0 : m3Root.colOnLayer1
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.callLater(() => {
                                    if (m3Root.toggleSidebarView("wifi"))
                                        SystemControl.refreshWifi()
                                })
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? (SystemControl.bluetoothEnabled ? "bluetooth" : "bluetooth_disabled") : "ᛒ"
                            color: SystemControl.bluetoothEnabled ? m3Root.colPrimary : m3Root.colOnLayer1
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.callLater(() => {
                                    if (m3Root.toggleSidebarView("bt"))
                                        SystemControl.refreshBluetooth()
                                })
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? (AudioService.masterMuted ? "volume_off" : "volume_up") : "🔊"
                            color: AudioService.masterMuted ? "#FFB4AB" : m3Root.colOnLayer0
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => AudioService.toggleMasterMute()) }
                        }

                        Rectangle { width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: m3Root.colLayer0Border }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(190, implicitWidth)
                            elide: Text.ElideRight
                            text: WindowTracker.activeAppName !== "" ? WindowTracker.activeAppName : m3Root.tr("Desktop", "Màn hình chính")
                            font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                            color: m3Root.colOnLayer0
                        }
                    }
                }

                // Center Module Cluster: Weather + Workspaces + Date/Calendar
                Rectangle {
                    id: m3BarCenterPill
                    anchors.centerIn: parent
                    height: 30; width: m3BarCenterRow.implicitWidth + 20
                    radius: 15
                    color: Qt.rgba(m3Root.colLayer0Clear.r, m3Root.colLayer0Clear.g, m3Root.colLayer0Clear.b, 0.62 * (1.0 - m3BarWin.solidK))
                    border.width: 1
                    border.color: Qt.rgba(m3Root.colLayer0Border.r, m3Root.colLayer0Border.g, m3Root.colLayer0Border.b, 0.36 * (1.0 - m3BarWin.solidK))

                    Row {
                        id: m3BarCenterRow
                        anchors.centerIn: parent
                        spacing: 8

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            height: 24; width: m3BarWthRow.implicitWidth + 12; radius: 12
                            color: (m3Root.weatherPopupOpen || m3BarWthMa.containsMouse) ? m3Root.colPrimaryContainer : "transparent"
                            Row {
                                id: m3BarWthRow; anchors.centerIn: parent; spacing: 4
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? m3Root.wmoSymbol(WeatherService.weatherCode) : "☁"; color: m3Root.weatherPopupOpen ? m3Root.colPrimary : m3Root.colOnLayer0 }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: WeatherService.ready ? (WeatherService.temperature + "°C") : "--°"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                            }
                            MouseArea {
                                id: m3BarWthMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.callLater(() => m3Root.toggleWeatherPopup())
                            }
                        }

                        Rectangle { width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: m3Root.colLayer0Border }

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Repeater {
                                model: Math.max(5, WindowTracker.virtualDesktopCount)
                                delegate: Item {
                                    required property int index
                                    readonly property bool isActive: index === WindowTracker.currentVirtualDesktop
                                    readonly property bool exists: index < WindowTracker.virtualDesktopCount

                                    anchors.verticalCenter: parent.verticalCenter
                                    width: isActive ? 24 : 10
                                    height: 18
                                    Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: parent.isActive ? 24 : (parent.exists ? 10 : 8)
                                        height: parent.isActive ? 18 : (parent.exists ? 10 : 8)
                                        radius: height * 0.5
                                        color: parent.isActive
                                               ? m3Root.colPrimary
                                               : (parent.exists
                                                  ? Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, m3WsMa.containsMouse ? 0.85 : 0.55)
                                                  : Qt.rgba(1, 1, 1, m3WsMa.containsMouse ? 0.45 : 0.22))
                                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                        Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                                        Text {
                                            visible: parent.parent.isActive
                                            anchors.centerIn: parent
                                            text: String(index + 1)
                                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                            color: m3Root.colOnPrimary
                                        }
                                    }

                                    MouseArea {
                                        id: m3WsMa
                                        anchors.fill: parent
                                        anchors.margins: -3
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: mouse => {
                                            if (mouse.button === Qt.RightButton)
                                                Qt.callLater(() => WindowTracker.openTaskView())
                                            else
                                                Qt.callLater(() => WindowTracker.switchVirtualDesktop(index))
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle { width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: m3Root.colLayer0Border }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            height: 24; width: m3BarClkTxt.implicitWidth + 14; radius: 12
                            color: (m3Root.calendarPopupOpen || m3BarClkMa.containsMouse) ? m3Root.colPrimaryContainer : "transparent"
                            Text {
                                id: m3BarClkTxt; anchors.centerIn: parent
                                text: m3Root.viShortDay(m3Root.nowDate) + ", " + (m3Root.isVi ? Qt.formatDateTime(m3Root.nowDate, "dd/MM · HH:mm") : Qt.formatDateTime(m3Root.nowDate, "dd/MM · hh:mm AP"))
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                color: m3Root.calendarPopupOpen ? m3Root.colPrimary : m3Root.colOnLayer0
                            }
                            MouseArea {
                                id: m3BarClkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.callLater(() => m3Root.toggleCalendarPopup())
                            }
                        }
                    }
                }

                // Right Module Cluster: Media + Tray + Clipboard + Wallpaper + Widgets + Presets + Settings Gear + Control Center
                Rectangle {
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    height: 30; width: m3BarRightRow.implicitWidth + 16
                    radius: 15
                    color: Qt.rgba(m3Root.colLayer0Clear.r, m3Root.colLayer0Clear.g, m3Root.colLayer0Clear.b, 0.62 * (1.0 - m3BarWin.solidK))
                    border.width: 1
                    border.color: Qt.rgba(m3Root.colLayer0Border.r, m3Root.colLayer0Border.g, m3Root.colLayer0Border.b, 0.36 * (1.0 - m3BarWin.solidK))

                    Row {
                        id: m3BarRightRow
                        anchors.centerIn: parent
                        spacing: 6

                        Rectangle {
                            id: m3BarMediaPill
                            height: 22; width: Math.min(185, m3BarMediaLbl.implicitWidth + 28); radius: 11
                            color: (m3Root.mediaPopupOpen || m3BarMediaMa.containsMouse) ? m3Root.colPrimaryContainer : m3Root.colSurfaceVariant
                            Row {
                                anchors.centerIn: parent; spacing: 5
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 13
                                    text: m3Root.hasSymbols ? (MediaService.hasSession && MediaService.isPlaying ? "pause" : "music_note") : "♪"
                                    color: m3Root.colPrimary
                                    MouseArea { anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => MediaService.playPause()) }
                                }
                                Text { id: m3BarMediaLbl; anchors.verticalCenter: parent.verticalCenter; width: Math.min(145, implicitWidth); elide: Text.ElideRight; text: (MediaService.hasSession && MediaService.title !== "") ? MediaService.title : m3Root.tr("Nothing playing", "Chưa phát nhạc"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold; color: m3Root.colOnLayer1 }
                            }
                            MouseArea { id: m3BarMediaMa; anchors.left: parent.left; anchors.leftMargin: 22; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleMediaPopup()) }
                        }

                        M3PinnedTrayGroup {
                            m3Root: m3Root
                            anchors.verticalCenter: parent.verticalCenter
                            vertical: false
                            slotSize: 18
                            iconSize: 13
                            maxSlots: m3BarWin.computedMaxTraySlots
                        }

                        Row {
                            id: m3BarRightRestRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                height: 22
                                width: (TrayService.unpinnedCount > 0) ? (m3BarTrayRow.implicitWidth + 12) : 26
                                radius: 11
                                color: (m3Root.trayPopupOpen || m3BarTrayMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                                Row {
                                    id: m3BarTrayRow
                                    anchors.centerIn: parent; spacing: 3
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.family: m3Root.iconFontName; font.pixelSize: 15
                                        text: m3Root.hasSymbols ? (m3Root.trayPopupOpen ? "keyboard_arrow_up" : "keyboard_arrow_down") : (m3Root.trayPopupOpen ? "▴" : "▾")
                                        color: (m3Root.trayPopupOpen || m3BarTrayMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                    }
                                    Text {
                                        visible: TrayService.unpinnedCount > 0
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: String(TrayService.unpinnedCount)
                                        font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                        color: (m3Root.trayPopupOpen || m3BarTrayMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                    }
                                }
                                MouseArea { id: m3BarTrayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleTrayPopup()) }
                            }

                        Rectangle {
                            height: 22; width: 26; radius: 11
                            color: m3BarTermMa.containsMouse ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "terminal" : ">_"; color: m3BarTermMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea {
                                id: m3BarTermMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (typeof TerminalService === "undefined") return
                                    const wt = (mouse.button === Qt.RightButton)
                                    Qt.callLater(() => TerminalService.launchTerminal(wt ? "wt" : ""))
                                }
                            }
                        }

                        Rectangle {
                            height: 22; width: 26; radius: 11
                            color: (m3Root.clipboardPopupOpen || m3BarClipMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 13; text: m3Root.hasSymbols ? "content_paste" : "📋"; color: (m3Root.clipboardPopupOpen || m3BarClipMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarClipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleClipboardPopup()) }
                        }

                        Rectangle {
                            height: 22; width: 26; radius: 11
                            color: (m3Root.wallpaperPickerOpen || m3BarWpMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "wallpaper" : "🖼"; color: (m3Root.wallpaperPickerOpen || m3BarWpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarWpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleWallpaperPicker()) }
                        }

                        Rectangle {
                            height: 22; width: m3BarWpBtnTxt.implicitWidth + 16; radius: 11
                            color: (m3Root.sidebarOpen && m3Root.sidebarSubView === "widgets" || m3BarWidgetsMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { id: m3BarWpBtnTxt; anchors.centerIn: parent; text: "Widget"; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: (m3Root.sidebarOpen && m3Root.sidebarSubView === "widgets" || m3BarWidgetsMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea {
                                id: m3BarWidgetsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.callLater(() => m3Root.toggleSidebarView("widgets"))
                            }
                        }

                        Rectangle {
                            height: 22; width: m3BarPresetTxt.implicitWidth + 16; radius: 11
                            color: (m3Root.presetStoreOpen || m3BarPresetMa.containsMouse) ? m3Root.colPrimary : m3Root.colPrimaryContainer
                            Text { id: m3BarPresetTxt; anchors.centerIn: parent; text: "Preset"; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: (m3Root.presetStoreOpen || m3BarPresetMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnPrimaryContainer }
                            MouseArea {
                                id: m3BarPresetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.callLater(() => m3Root.togglePresetStore())
                            }
                        }

                        Rectangle {
                            height: 22; width: 26; radius: 11
                            color: (m3Root.settingsModalOpen || m3BarGearMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "settings" : "⚙"; color: (m3Root.settingsModalOpen || m3BarGearMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarGearMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleSettingsModal()) }
                        }

                        Rectangle {
                            height: 22; width: 26; radius: 11
                            color: (m3Root.sidebarOpen || m3BarQpMa.containsMouse) ? m3Root.colPrimary : m3Root.colLayer1
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "tune" : "☰"; color: (m3Root.sidebarOpen || m3BarQpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarQpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleQuickPanel(false)) }
                        }
                        }
                    }
                }
            }

            // =================================================================
            // VERTICAL RAIL MODE (Left / Right)
            // =================================================================
            Item {
                anchors.fill: parent
                visible: m3BarWin.isVert && !m3BarWin.unified

                // Top Vertical Pill: Wi-Fi + BT + Mute + Weather
                Rectangle {
                    anchors.top: parent.top; anchors.topMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 34; height: m3BarVertTopCol.implicitHeight + 18; radius: 17
                    color: Qt.rgba(m3Root.colLayer0Clear.r, m3Root.colLayer0Clear.g, m3Root.colLayer0Clear.b, 0.62 * (1.0 - m3BarWin.solidK))
                    border.width: 1
                    border.color: Qt.rgba(m3Root.colLayer0Border.r, m3Root.colLayer0Border.g, m3Root.colLayer0Border.b, 0.36 * (1.0 - m3BarWin.solidK))

                    Column {
                        id: m3BarVertTopCol
                        anchors.centerIn: parent; spacing: 10
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 16
                            text: m3Root.hasSymbols ? (SystemControl.wifiEnabled ? "wifi" : "wifi_off") : "📶"
                            color: SystemControl.wifiEnabled ? m3Root.colOnLayer0 : m3Root.colOnLayer1
                            MouseArea { id: m3BarVertWifiMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { if (m3Root.toggleSidebarView("wifi")) SystemControl.refreshWifi() }) }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 16
                            text: m3Root.hasSymbols ? (SystemControl.bluetoothEnabled ? "bluetooth" : "bluetooth_disabled") : "ᛒ"
                            color: SystemControl.bluetoothEnabled ? m3Root.colPrimary : m3Root.colOnLayer1
                            MouseArea { id: m3BarVertBtMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { if (m3Root.toggleSidebarView("bt")) SystemControl.refreshBluetooth() }) }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 16
                            text: m3Root.hasSymbols ? (AudioService.masterMuted ? "volume_off" : "volume_up") : "🔊"
                            color: AudioService.masterMuted ? "#FFB4AB" : m3Root.colOnLayer0
                            MouseArea { id: m3BarVertMuteMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => AudioService.toggleMasterMute()) }
                        }
                        Rectangle { width: 16; height: 1; anchors.horizontalCenter: parent.horizontalCenter; color: m3Root.colLayer0Border }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 28; height: 34; radius: 10
                            color: (m3Root.weatherPopupOpen || m3BarVertWthMa.containsMouse) ? m3Root.colPrimaryContainer : "transparent"
                            Column {
                                anchors.centerIn: parent; spacing: 0
                                Text { anchors.horizontalCenter: parent.horizontalCenter; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? m3Root.wmoSymbol(WeatherService.weatherCode) : "☁"; color: m3Root.colPrimary }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: WeatherService.ready ? (WeatherService.temperature + "°") : "--"; font.family: "Segoe UI"; font.pixelSize: 9; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            }
                            MouseArea { id: m3BarVertWthMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleWeatherPopup()) }
                        }
                    }
                }

                // Center Vertical Pill: Workspace Dots + Compact Vertical Clock
                Rectangle {
                    id: m3BarVertMidPill
                    anchors.centerIn: parent
                    width: 34; height: m3BarVertMidCol.implicitHeight + 18; radius: 17
                    color: Qt.rgba(m3Root.colLayer0Clear.r, m3Root.colLayer0Clear.g, m3Root.colLayer0Clear.b, 0.62 * (1.0 - m3BarWin.solidK))
                    border.width: 1
                    border.color: Qt.rgba(m3Root.colLayer0Border.r, m3Root.colLayer0Border.g, m3Root.colLayer0Border.b, 0.36 * (1.0 - m3BarWin.solidK))

                    Column {
                        id: m3BarVertMidCol
                        anchors.centerIn: parent; spacing: 8

                        Repeater {
                            model: Math.max(5, WindowTracker.virtualDesktopCount)
                            delegate: Item {
                                required property int index
                                readonly property bool isActive: index === WindowTracker.currentVirtualDesktop
                                readonly property bool exists: index < WindowTracker.virtualDesktopCount
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 18; height: isActive ? 22 : 10
                                Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.isActive ? 18 : (parent.exists ? 10 : 8)
                                    height: parent.isActive ? 22 : (parent.exists ? 10 : 8)
                                    radius: width * 0.5
                                    color: parent.isActive ? m3Root.colPrimary : (parent.exists ? Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, 0.55) : Qt.rgba(1, 1, 1, 0.22))
                                    Text { visible: parent.parent.isActive; anchors.centerIn: parent; text: String(index + 1); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                                }
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) Qt.callLater(() => WindowTracker.openTaskView())
                                        else Qt.callLater(() => WindowTracker.switchVirtualDesktop(index))
                                    }
                                }
                            }
                        }

                        Rectangle { width: 16; height: 1; anchors.horizontalCenter: parent.horizontalCenter; color: m3Root.colLayer0Border }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 28; height: 32; radius: 10
                            color: (m3Root.calendarPopupOpen || m3BarVertClkMa.containsMouse) ? m3Root.colPrimaryContainer : "transparent"
                            Column {
                                anchors.centerIn: parent; spacing: -2
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "HH"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colPrimary }
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "mm"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            }
                            MouseArea { id: m3BarVertClkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleCalendarPopup()) }
                        }
                    }
                }

                // Bottom Vertical Pill: Media + Tray + Clipboard + Wallpaper + Widgets + Presets + Gear + Control Center
                Rectangle {
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 34; height: m3BarVertBotCol.implicitHeight + 16; radius: 17
                    color: Qt.rgba(m3Root.colLayer0Clear.r, m3Root.colLayer0Clear.g, m3Root.colLayer0Clear.b, 0.62 * (1.0 - m3BarWin.solidK))
                    border.width: 1
                    border.color: Qt.rgba(m3Root.colLayer0Border.r, m3Root.colLayer0Border.g, m3Root.colLayer0Border.b, 0.36 * (1.0 - m3BarWin.solidK))

                    Column {
                        id: m3BarVertBotCol
                        anchors.centerIn: parent; spacing: 6

                        M3PinnedTrayGroup {
                            m3Root: m3Root
                            anchors.horizontalCenter: parent.horizontalCenter
                            vertical: true
                            slotSize: 20
                            iconSize: 13
                            fixedWidth: 26
                            maxSlots: m3BarWin.computedMaxTraySlots
                        }
                        Column {
                            id: m3BarVertBotLowerCol
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 6

                            Rectangle {
                                width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                                color: (m3Root.trayPopupOpen || m3BarVertTrayMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? (m3Root.trayPopupOpen ? "keyboard_arrow_up" : "keyboard_arrow_down") : "▾"; color: (m3Root.trayPopupOpen || m3BarVertTrayMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                Rectangle { visible: TrayService.unpinnedCount > 0 && !m3Root.trayPopupOpen; anchors.right: parent.right; anchors.top: parent.top; width: 5; height: 5; radius: 2.5; color: m3Root.colPrimary }
                                MouseArea { id: m3BarVertTrayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleTrayPopup()) }
                            }
                            Rectangle {
                                width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                                color: (m3Root.mediaPopupOpen || m3BarVertMediaMa.containsMouse) ? m3Root.colPrimaryContainer : m3Root.colSurfaceVariant
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? (MediaService.hasSession && MediaService.isPlaying ? "pause" : "music_note") : "♪"; color: m3Root.colPrimary }
                                MouseArea { id: m3BarVertMediaMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleMediaPopup()) }
                            }
                        Rectangle {
                            width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                            color: m3BarVertTermMa.containsMouse ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "terminal" : ">_"; color: m3BarVertTermMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea {
                                id: m3BarVertTermMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    if (typeof TerminalService === "undefined") return
                                    const wt = (mouse.button === Qt.RightButton)
                                    Qt.callLater(() => TerminalService.launchTerminal(wt ? "wt" : ""))
                                }
                            }
                        }
                        Rectangle {
                            width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.clipboardPopupOpen || m3BarVertClipMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 13; text: m3Root.hasSymbols ? "content_paste" : "📋"; color: (m3Root.clipboardPopupOpen || m3BarVertClipMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarVertClipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleClipboardPopup()) }
                        }
                        Rectangle {
                            width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.wallpaperPickerOpen || m3BarVertWpMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "wallpaper" : "🖼"; color: (m3Root.wallpaperPickerOpen || m3BarVertWpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarVertWpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleWallpaperPicker()) }
                        }
                        Rectangle {
                            width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.sidebarOpen && m3Root.sidebarSubView === "widgets" || m3BarVertWidMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "widgets" : "⊞"; color: (m3Root.sidebarOpen && m3Root.sidebarSubView === "widgets" || m3BarVertWidMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarVertWidMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleSidebarView("widgets")) }
                        }
                        Rectangle {
                            width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.presetStoreOpen || m3BarVertPreMa.containsMouse) ? m3Root.colPrimary : m3Root.colPrimaryContainer
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "palette" : "🎨"; color: (m3Root.presetStoreOpen || m3BarVertPreMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnPrimaryContainer }
                            MouseArea { id: m3BarVertPreMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.togglePresetStore()) }
                        }
                        Rectangle {
                            width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.settingsModalOpen || m3BarVertGearMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "settings" : "⚙"; color: (m3Root.settingsModalOpen || m3BarVertGearMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarVertGearMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleSettingsModal()) }
                        }
                        Rectangle {
                            width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.sidebarOpen || m3BarVertQpMa.containsMouse) ? m3Root.colPrimary : m3Root.colLayer1
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "tune" : "☰"; color: (m3Root.sidebarOpen || m3BarVertQpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { id: m3BarVertQpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleQuickPanel(false)) }
                        }
                        }
                    }
                }
            }

            // =================================================================
            // UNIFIED HORIZONTAL MODE (Bar + Dock Merged on Top / Bottom!)
            // =================================================================
            Item {
                anchors.fill: parent
                visible: m3BarWin.unified && !m3BarWin.isVert

                // Left Cluster: Apps Drawer + Unified Pin + Wifi/BT/Vol + Weather
                Row {
                    id: m3UniHLeftRow
                    anchors.left: parent.left; anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Rectangle {
                        width: 36; height: 36; radius: 18; anchors.verticalCenter: parent.verticalCenter
                        color: (m3Root.launcherOpen || m3UniHAppsBtnMa.containsMouse) ? m3Root.colPrimary : m3Root.colPrimaryContainer
                        Text {
                            anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 19
                            text: m3Root.hasSymbols ? "apps" : "⊞"
                            color: (m3Root.launcherOpen || m3UniHAppsBtnMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colPrimary
                        }
                        MouseArea { id: m3UniHAppsBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleLauncher(false)) }
                    }

                    Rectangle {
                        visible: m3Root.showPinButton
                        width: 30; height: 30; radius: 15; anchors.verticalCenter: parent.verticalCenter
                        color: m3UniHPinMa.containsMouse ? m3Root.colPrimary : (!m3Root.barAutoHide ? m3Root.colPrimaryContainer : m3Root.colSurfaceVariant)
                        Text {
                            anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? "keep" : "📌"
                            color: m3UniHPinMa.containsMouse ? m3Root.colOnPrimary : (!m3Root.barAutoHide ? m3Root.colPrimary : m3Root.colOnLayer1)
                        }
                        MouseArea {
                            id: m3UniHPinMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => {
                                const nextAh = !m3Root.barAutoHide
                                if (m3Root.themeHub) {
                                    m3Root.themeHub.setBarAutoHide(nextAh)
                                }
                            })
                        }
                    }

                    Rectangle {
                        height: 32; width: m3UniHSysRow.implicitWidth + 16; radius: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3Root.colLayer1; border.width: 1; border.color: m3Root.colLayer0Border
                        Row {
                            id: m3UniHSysRow; anchors.centerIn: parent; spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15
                                text: m3Root.hasSymbols ? (SystemControl.wifiEnabled ? "wifi" : "wifi_off") : "📶"
                                color: SystemControl.wifiEnabled ? m3Root.colOnLayer0 : m3Root.colOnLayer1
                                MouseArea { id: m3UniHWifiMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { if (m3Root.toggleSidebarView("wifi")) SystemControl.refreshWifi() }) }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15
                                text: m3Root.hasSymbols ? (SystemControl.bluetoothEnabled ? "bluetooth" : "bluetooth_disabled") : "ᛒ"
                                color: SystemControl.bluetoothEnabled ? m3Root.colPrimary : m3Root.colOnLayer1
                                MouseArea { id: m3UniHBtMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { if (m3Root.toggleSidebarView("bt")) SystemControl.refreshBluetooth() }) }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15
                                text: m3Root.hasSymbols ? (AudioService.masterMuted ? "volume_off" : "volume_up") : "🔊"
                                color: AudioService.masterMuted ? "#FFB4AB" : m3Root.colOnLayer0
                                MouseArea { id: m3UniHVolMa; anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => AudioService.toggleMasterMute()) }
                            }
                            Rectangle { width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: m3Root.colLayer0Border }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                height: 24; width: m3UniHWthRow.implicitWidth + 10; radius: 12
                                color: (m3Root.weatherPopupOpen || m3UniHWthMa.containsMouse) ? m3Root.colPrimaryContainer : "transparent"
                                Row {
                                    id: m3UniHWthRow; anchors.centerIn: parent; spacing: 4
                                    Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? m3Root.wmoSymbol(WeatherService.weatherCode) : "☁"; color: m3Root.colPrimary }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: WeatherService.ready ? (WeatherService.temperature + "°") : "--°"; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                }
                                MouseArea { id: m3UniHWthMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleWeatherPopup()) }
                            }
                        }
                    }
                }

                // Center App Taskbar Row (Drag-to-Reorder + Live Preview + Utility Modules)
                Flickable {
                    id: m3UniHAppsFlick
                    anchors.left: m3UniHLeftRow.right; anchors.leftMargin: 14
                    anchors.right: m3UniHRightRow.left; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    height: 46
                    interactive: !m3BarWin.uniDragActive
                    contentWidth: Math.max(width, m3UniHInnerRow.implicitWidth)
                    contentHeight: height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: m3UniHInnerRow
                        x: width < m3UniHAppsFlick.width ? Math.round((m3UniHAppsFlick.width - width) * 0.5) : 0
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Item {
                            id: m3UniHAppsHost
                            readonly property int slotStep: 48
                            readonly property int appCnt: (m3Root.m3DockApps || []).length
                            width: Math.max(slotStep, appCnt * slotStep)
                            height: 44
                            anchors.verticalCenter: parent.verticalCenter

                            Repeater {
                            model: m3Root.m3DockApps
                            delegate: Item {
                                id: m3UniHAppSlot
                                required property var modelData
                                required property int index

                                readonly property bool isDraggingThis: m3BarWin.uniDragActive && m3BarWin.uniDragFromIdx === index
                                readonly property real slotOffset: {
                                    if (!m3BarWin.uniDragActive || m3BarWin.uniDragFromIdx < 0 || index === m3BarWin.uniDragFromIdx)
                                        return 0
                                    if (m3BarWin.uniDragFromIdx < m3BarWin.uniDragToIdx && index > m3BarWin.uniDragFromIdx && index <= m3BarWin.uniDragToIdx)
                                        return -m3UniHAppsHost.slotStep
                                    if (m3BarWin.uniDragFromIdx > m3BarWin.uniDragToIdx && index >= m3BarWin.uniDragToIdx && index < m3BarWin.uniDragFromIdx)
                                        return m3UniHAppsHost.slotStep
                                    return 0
                                }

                                x: isDraggingThis
                                   ? Math.max(-8, Math.min(m3UniHAppsHost.width - width + 8, index * m3UniHAppsHost.slotStep + m3BarWin.uniDragDelta))
                                   : (index * m3UniHAppsHost.slotStep + slotOffset)
                                y: 1
                                width: m3UniHAppsHost.slotStep
                                height: 42
                                z: isDraggingThis ? 10 : (m3UniHAppMa.containsMouse ? 4 : 1)

                                Behavior on x {
                                    enabled: !m3UniHAppSlot.isDraggingThis
                                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 42; height: 42; radius: 13
                                    scale: m3UniHAppSlot.isDraggingThis ? 1.12 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                    color: m3UniHAppSlot.isDraggingThis
                                           ? m3Root.colPrimaryContainer
                                           : (m3UniHAppMa.containsMouse ? m3Root.colLayer2 : (modelData.active ? m3Root.colPrimaryContainer : "transparent"))
                                    border.width: modelData.active ? 1 : 0
                                    border.color: Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, 0.55)

                                    Image {
                                        anchors.centerIn: parent
                                        width: 28; height: 28
                                        asynchronous: true; cache: true; smooth: true; mipmap: true
                                        sourceSize: Qt.size(64, 64)
                                        fillMode: Image.PreserveAspectFit
                                        source: modelData.target ? ("image://winicon/" + encodeURIComponent(modelData.target)) : ""
                                    }

                                    Rectangle {
                                        visible: !!modelData.running
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom; anchors.bottomMargin: 1
                                        width: modelData.active ? 8 : 4; height: 3; radius: 1.5
                                        color: modelData.active ? m3Root.colPrimary : m3Root.colOnLayer1
                                    }
                                }

                                MouseArea {
                                    id: m3UniHAppMa
                                    anchors.fill: parent; hoverEnabled: true
                                    preventStealing: m3BarWin.uniDragActive
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: m3UniHAppSlot.isDraggingThis ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                    onEntered: {
                                        if (modelData.running && !m3BarWin.uniDragActive) {
                                            const pt = m3UniHAppSlot.mapToItem(m3BarWin.contentItem, m3UniHAppSlot.width * 0.5, m3UniHAppSlot.height * 0.5)
                                            m3Root.scheduleDockPreview(modelData.target || "", modelData.name || "App", m3BarWin.targetX + Math.round(pt.x), m3BarWin.targetY + Math.round(pt.y), true)
                                        }
                                    }
                                    onExited: m3Root.cancelDockPreviewSoon()

                                    onPressed: mouse => {
                                        m3Root.closeDockPreview()
                                        if (mouse.button === Qt.LeftButton) {
                                            const pt = m3UniHAppSlot.mapToItem(m3UniHAppsHost, mouse.x, mouse.y)
                                            m3BarWin.uniDragFromIdx = index
                                            m3BarWin.uniDragToIdx = index
                                            m3BarWin.uniDragStartAxis = pt.x
                                            m3BarWin.uniDragDelta = 0
                                            m3BarWin.uniDragActive = false
                                        }
                                    }
                                    onPositionChanged: mouse => {
                                        if (m3BarWin.uniDragFromIdx === index && (mouse.buttons & Qt.LeftButton)) {
                                            const pt = m3UniHAppSlot.mapToItem(m3UniHAppsHost, mouse.x, mouse.y)
                                            const d = pt.x - m3BarWin.uniDragStartAxis
                                            if (!m3BarWin.uniDragActive && Math.abs(d) > 7)
                                                m3BarWin.uniDragActive = true
                                            if (m3BarWin.uniDragActive) {
                                                m3BarWin.uniDragDelta = d
                                                const cnt = m3UniHAppsHost.appCnt
                                                m3BarWin.uniDragToIdx = Math.max(0, Math.min(cnt - 1, Math.round(index + d / m3UniHAppsHost.slotStep)))
                                            }
                                        }
                                    }
                                    onReleased: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            const snap = {
                                                name: modelData.name || modelData.target || "App",
                                                target: modelData.target || "",
                                                args: modelData.args || "",
                                                pinned: !!modelData.pinned,
                                                running: !!modelData.running,
                                                active: !!modelData.active
                                            }
                                            const pt = m3UniHAppSlot.mapToItem(m3BarWin.contentItem, m3UniHAppSlot.width * 0.5, m3UniHAppSlot.height * 0.5)
                                            Qt.callLater(() => m3Root.openDockMenu(snap, m3BarWin.targetX + Math.round(pt.x), m3BarWin.targetY + Math.round(pt.y)))
                                            return
                                        }
                                        if (mouse.button === Qt.LeftButton) {
                                            const wasDrag = m3BarWin.uniDragActive
                                            const fromI = m3BarWin.uniDragFromIdx
                                            const toI = m3BarWin.uniDragToIdx
                                            m3BarWin.uniDragFromIdx = -1
                                            m3BarWin.uniDragToIdx = -1
                                            m3BarWin.uniDragDelta = 0
                                            m3BarWin.uniDragActive = false
                                            if (wasDrag) {
                                                if (fromI >= 0 && toI >= 0 && fromI !== toI) {
                                                    const appsSnap = (m3Root.m3DockApps || []).slice(0)
                                                    Qt.callLater(() => AppLauncher.reorderDock(appsSnap, fromI, toI))
                                                }
                                            } else {
                                                const tgt = modelData.target || ""; const args = modelData.args || ""
                                                const run = !!modelData.running
                                                Qt.callLater(() => {
                                                    if (run) WindowTracker.activateOrToggle(tgt)
                                                    else AppLauncher.launch(tgt, args)
                                                })
                                            }
                                        }
                                    }
                                    onCanceled: {
                                        if (m3BarWin.uniDragFromIdx === index) {
                                            m3BarWin.uniDragFromIdx = -1
                                            m3BarWin.uniDragToIdx = -1
                                            m3BarWin.uniDragDelta = 0
                                            m3BarWin.uniDragActive = false
                                        }
                                    }
                                }
                            }
                        }
                        }

                        Rectangle {
                            visible: (m3Root.m3DockUtils || []).length > 0
                            width: 1; height: 22; anchors.verticalCenter: parent.verticalCenter
                            color: m3Root.colLayer0Border
                        }

                        Row {
                            visible: (m3Root.m3DockUtils || []).length > 0
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5
                            Repeater {
                                model: m3Root.m3DockUtils
                                delegate: Rectangle {
                                    id: uniHUtilPill
                                    required property var modelData
                                    width: modelData.badge !== "" && modelData.kind === "timer" ? Math.max(36, uniHUtilBadgeTxt.implicitWidth + 14) : 34
                                    height: 34; radius: 13
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: modelData.active ? m3Root.colPrimaryContainer : (uniHUtilMa.containsMouse ? m3Root.colLayer2 : m3Root.colSurfaceVariant)
                                    border.width: modelData.active ? 1 : 0; border.color: m3Root.colPrimary
                                    Image {
                                        visible: !(uniHUtilPill.modelData.kind === "timer" && uniHUtilPill.modelData.badge !== "")
                                        anchors.centerIn: parent
                                        width: 22; height: 22; sourceSize.width: 48; sourceSize.height: 48; smooth: true
                                        source: m3Root.presetDirUrl + "assets/dock-icons/" + uniHUtilPill.modelData.ic + ".png"
                                    }
                                    Text {
                                        id: uniHUtilBadgeTxt
                                        visible: uniHUtilPill.modelData.kind === "timer" && uniHUtilPill.modelData.badge !== ""
                                        anchors.centerIn: parent
                                        text: uniHUtilPill.modelData.badge
                                        font.family: "Consolas"; font.pixelSize: 10; font.weight: Font.Bold
                                        color: m3Root.colPrimary
                                    }
                                    Rectangle {
                                        visible: uniHUtilPill.modelData.kind === "trash" && uniHUtilPill.modelData.badge !== ""
                                        anchors.top: parent.top; anchors.right: parent.right; anchors.margins: -2
                                        height: 14; width: Math.max(14, uniHTrCnt.implicitWidth + 6); radius: 7
                                        color: m3Root.colPrimary
                                        Text { id: uniHTrCnt; anchors.centerIn: parent; text: uniHUtilPill.modelData.badge; font.family: "Consolas"; font.pixelSize: 8; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                                    }
                                    MouseArea {
                                        id: uniHUtilMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: mouse => {
                                            const pt = uniHUtilPill.mapToItem(m3BarWin.contentItem, uniHUtilPill.width * 0.5, uniHUtilPill.height * 0.5)
                                            m3Root.triggerDockUtil(uniHUtilPill.modelData.kind, mouse.button === Qt.RightButton, m3BarWin.targetX + Math.round(pt.x), m3BarWin.targetY + Math.round(pt.y))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Right Cluster: Workspace + Tray + Media + Clipboard + Wallpaper + Widgets + Settings + Clock + Control Center
                Row {
                    id: m3UniHRightRow
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    M3PinnedTrayGroup {
                        m3Root: m3Root
                        anchors.verticalCenter: parent.verticalCenter
                        vertical: false
                        slotSize: 24
                        iconSize: 15
                        maxSlots: m3BarWin.computedMaxTraySlots
                    }

                    Row {
                        id: m3UniHRightFixedRow
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            visible: !m3Root.dockShowMedia
                            height: 28; width: m3UniHMediaRow.implicitWidth + 14; radius: 14
                            anchors.verticalCenter: parent.verticalCenter
                            color: (m3Root.mediaPopupOpen || m3UniHMediaMa.containsMouse) ? m3Root.colPrimaryContainer : m3Root.colSurfaceVariant
                            Row {
                                id: m3UniHMediaRow; anchors.centerIn: parent; spacing: 4
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 13; text: m3Root.hasSymbols ? (MediaService.hasSession && MediaService.isPlaying ? "pause" : "music_note") : "♪"; color: m3Root.colPrimary }
                                Text { anchors.verticalCenter: parent.verticalCenter; width: Math.min(96, implicitWidth); elide: Text.ElideRight; text: (MediaService.hasSession && MediaService.title !== "") ? MediaService.title : m3Root.tr("Media", "Nhạc"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                            }
                            MouseArea { id: m3UniHMediaMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleMediaPopup()) }
                        }

                        Rectangle {
                            height: 28
                            width: (TrayService.unpinnedCount > 0) ? (m3UniHTrayRow.implicitWidth + 12) : 28
                            radius: 14; anchors.verticalCenter: parent.verticalCenter
                            color: (m3Root.trayPopupOpen || m3UniHTrayMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Row {
                                id: m3UniHTrayRow; anchors.centerIn: parent; spacing: 3
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? (m3Root.trayPopupOpen ? "keyboard_arrow_up" : "keyboard_arrow_down") : "▾"; color: (m3Root.trayPopupOpen || m3UniHTrayMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                Text { visible: TrayService.unpinnedCount > 0; anchors.verticalCenter: parent.verticalCenter; text: String(TrayService.unpinnedCount); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: (m3Root.trayPopupOpen || m3UniHTrayMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            }
                            MouseArea { id: m3UniHTrayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleTrayPopup()) }
                        }

                    Rectangle {
                        width: 28; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                        color: m3UniHTermMa.containsMouse ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "terminal" : ">_"; color: m3UniHTermMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea {
                            id: m3UniHTermMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (typeof TerminalService === "undefined") return
                                const wt = (mouse.button === Qt.RightButton)
                                Qt.callLater(() => TerminalService.launchTerminal(wt ? "wt" : ""))
                            }
                        }
                    }

                    Rectangle {
                        visible: !m3Root.dockShowClipboard
                        width: 28; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                        color: (m3Root.clipboardPopupOpen || m3UniHClipMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "content_paste" : "📋"; color: (m3Root.clipboardPopupOpen || m3UniHClipMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniHClipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleClipboardPopup()) }
                    }

                    Rectangle {
                        width: 28; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                        color: (m3Root.wallpaperPickerOpen || m3UniHWpMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "wallpaper" : "🖼"; color: (m3Root.wallpaperPickerOpen || m3UniHWpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniHWpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleWallpaperPicker()) }
                    }

                    Rectangle {
                        width: 28; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                        color: (m3Root.settingsModalOpen || m3UniHGearMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "settings" : "⚙"; color: (m3Root.settingsModalOpen || m3UniHGearMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniHGearMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleSettingsModal()) }
                    }

                    Rectangle {
                        height: 28; width: m3UniHClkTxt.implicitWidth + 14; radius: 14; anchors.verticalCenter: parent.verticalCenter
                        color: (m3Root.calendarPopupOpen || m3UniHClkMa.containsMouse) ? m3Root.colPrimaryContainer : m3Root.colLayer1
                        Text { id: m3UniHClkTxt; anchors.centerIn: parent; text: Qt.formatDateTime(m3Root.nowDate, "HH:mm"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.calendarPopupOpen ? m3Root.colPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniHClkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleCalendarPopup()) }
                    }

                    Rectangle {
                        width: 28; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                        color: (m3Root.sidebarOpen || m3UniHQpMa.containsMouse) ? m3Root.colPrimary : m3Root.colLayer1
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "tune" : "☰"; color: (m3Root.sidebarOpen || m3UniHQpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniHQpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleQuickPanel(false)) }
                    }
                    }
                }
            }

            // =================================================================
            // UNIFIED VERTICAL UBUNTU RAIL MODE (Bar + Dock Merged on Left / Right!)
            // =================================================================
            Item {
                anchors.fill: parent
                visible: m3BarWin.unified && m3BarWin.isVert

                // Top Cluster: Apps Button + Pin + Workspaces
                Column {
                    id: m3UniVTopCluster
                    anchors.top: parent.top; anchors.topMargin: 10
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8

                    Rectangle {
                        width: 40; height: 40; radius: 14; anchors.horizontalCenter: parent.horizontalCenter
                        color: (m3Root.launcherOpen || m3UniVAppsBtnMa.containsMouse) ? m3Root.colPrimary : m3Root.colPrimaryContainer
                        Text {
                            anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 21
                            text: m3Root.hasSymbols ? "apps" : "⊞"
                            color: (m3Root.launcherOpen || m3UniVAppsBtnMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colPrimary
                        }
                        MouseArea { id: m3UniVAppsBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleLauncher(false)) }
                    }

                    Rectangle {
                        visible: m3Root.showPinButton
                        width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                        color: m3UniVPinMa.containsMouse ? m3Root.colPrimary : (!m3Root.barAutoHide ? m3Root.colPrimaryContainer : m3Root.colSurfaceVariant)
                        Text {
                            anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? "keep" : "📌"
                            color: m3UniVPinMa.containsMouse ? m3Root.colOnPrimary : (!m3Root.barAutoHide ? m3Root.colPrimary : m3Root.colOnLayer1)
                        }
                        MouseArea {
                            id: m3UniVPinMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => {
                                const nextAh = !m3Root.barAutoHide
                                if (m3Root.themeHub) {
                                    m3Root.themeHub.setBarAutoHide(nextAh)
                                }
                            })
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter; spacing: 4
                        Repeater {
                            model: Math.min(4, Math.max(2, WindowTracker.virtualDesktopCount))
                            delegate: Rectangle {
                                required property int index
                                readonly property bool isAct: index === WindowTracker.currentVirtualDesktop
                                width: isAct ? 14 : 6; height: 6; radius: 3
                                color: isAct ? m3Root.colPrimary : Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, 0.35)
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton) Qt.callLater(() => WindowTracker.openTaskView())
                                        else Qt.callLater(() => WindowTracker.switchVirtualDesktop(index))
                                    }
                                }
                            }
                        }
                    }

                    Rectangle { width: 28; height: 1; anchors.horizontalCenter: parent.horizontalCenter; color: m3Root.colLayer0Border }
                }

                // Center Scrollable Ubuntu App Dock Column (Drag-to-Reorder + Live Preview)
                Flickable {
                    id: m3UniVAppsFlick
                    anchors.top: m3UniVTopCluster.bottom; anchors.topMargin: 8
                    anchors.bottom: m3UniVBotCluster.top; anchors.bottomMargin: 8
                    anchors.left: parent.left; anchors.right: parent.right
                    interactive: !m3BarWin.uniDragActive
                    contentWidth: width
                    contentHeight: Math.max(height, m3UniVInnerCol.implicitHeight)
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: m3UniVInnerCol
                        width: parent.width
                        y: 4
                        spacing: 6

                        Item {
                            id: m3UniVAppsHost
                            readonly property int slotStep: 50
                            readonly property int appCnt: (m3Root.m3DockApps || []).length
                            width: 48
                            height: Math.max(slotStep, appCnt * slotStep)
                            anchors.horizontalCenter: parent.horizontalCenter

                            Repeater {
                            model: m3Root.m3DockApps
                            delegate: Item {
                                id: m3UniVAppSlot
                                required property var modelData
                                required property int index

                                readonly property bool isDraggingThis: m3BarWin.uniDragActive && m3BarWin.uniDragFromIdx === index
                                readonly property real slotOffset: {
                                    if (!m3BarWin.uniDragActive || m3BarWin.uniDragFromIdx < 0 || index === m3BarWin.uniDragFromIdx)
                                        return 0
                                    if (m3BarWin.uniDragFromIdx < m3BarWin.uniDragToIdx && index > m3BarWin.uniDragFromIdx && index <= m3BarWin.uniDragToIdx)
                                        return -m3UniVAppsHost.slotStep
                                    if (m3BarWin.uniDragFromIdx > m3BarWin.uniDragToIdx && index >= m3BarWin.uniDragToIdx && index < m3BarWin.uniDragFromIdx)
                                        return m3UniVAppsHost.slotStep
                                    return 0
                                }

                                x: 2
                                y: isDraggingThis
                                   ? Math.max(-8, Math.min(m3UniVAppsHost.height - height + 8, index * m3UniVAppsHost.slotStep + m3BarWin.uniDragDelta))
                                   : (index * m3UniVAppsHost.slotStep + slotOffset)
                                width: 44
                                height: m3UniVAppsHost.slotStep
                                z: isDraggingThis ? 10 : (m3UniVAppMa.containsMouse ? 4 : 1)

                                Behavior on y {
                                    enabled: !m3UniVAppSlot.isDraggingThis
                                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                }

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 44; height: 44; radius: 14
                                    scale: m3UniVAppSlot.isDraggingThis ? 1.12 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                    color: m3UniVAppSlot.isDraggingThis
                                           ? m3Root.colPrimaryContainer
                                           : (m3UniVAppMa.containsMouse ? m3Root.colLayer2 : (modelData.active ? m3Root.colPrimaryContainer : "transparent"))
                                    border.width: modelData.active ? 1 : 0
                                    border.color: Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, 0.55)

                                    Image {
                                        anchors.centerIn: parent
                                        width: 30; height: 30
                                        asynchronous: true; cache: true; smooth: true; mipmap: true
                                        sourceSize: Qt.size(64, 64)
                                        fillMode: Image.PreserveAspectFit
                                        source: modelData.target ? ("image://winicon/" + encodeURIComponent(modelData.target)) : ""
                                    }

                                    // Subtle edge-hugging running indicator dot/pill (replaces wide vertical dash)
                                    Rectangle {
                                        visible: !!modelData.running
                                        anchors.verticalCenter: parent.verticalCenter
                                        anchors.left: m3BarWin.isLeft ? parent.left : undefined
                                        anchors.right: m3BarWin.isRight ? parent.right : undefined
                                        anchors.leftMargin: -1; anchors.rightMargin: -1
                                        width: 3; height: modelData.active ? 10 : 4; radius: 1.5
                                        color: modelData.active ? m3Root.colPrimary : Qt.rgba(m3Root.colOnLayer1.r, m3Root.colOnLayer1.g, m3Root.colOnLayer1.b, 0.72)
                                    }
                                }

                                MouseArea {
                                    id: m3UniVAppMa
                                    anchors.fill: parent; hoverEnabled: true
                                    preventStealing: m3BarWin.uniDragActive
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    cursorShape: m3UniVAppSlot.isDraggingThis ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                    onEntered: {
                                        if (modelData.running && !m3BarWin.uniDragActive) {
                                            const pt = m3UniVAppSlot.mapToItem(m3BarWin.contentItem, m3UniVAppSlot.width * 0.5, m3UniVAppSlot.height * 0.5)
                                            m3Root.scheduleDockPreview(modelData.target || "", modelData.name || "App", m3BarWin.targetX + Math.round(pt.x), m3BarWin.targetY + Math.round(pt.y), true)
                                        }
                                    }
                                    onExited: m3Root.cancelDockPreviewSoon()

                                    onPressed: mouse => {
                                        m3Root.closeDockPreview()
                                        if (mouse.button === Qt.LeftButton) {
                                            const pt = m3UniVAppSlot.mapToItem(m3UniVAppsHost, mouse.x, mouse.y)
                                            m3BarWin.uniDragFromIdx = index
                                            m3BarWin.uniDragToIdx = index
                                            m3BarWin.uniDragStartAxis = pt.y
                                            m3BarWin.uniDragDelta = 0
                                            m3BarWin.uniDragActive = false
                                        }
                                    }
                                    onPositionChanged: mouse => {
                                        if (m3BarWin.uniDragFromIdx === index && (mouse.buttons & Qt.LeftButton)) {
                                            const pt = m3UniVAppSlot.mapToItem(m3UniVAppsHost, mouse.x, mouse.y)
                                            const d = pt.y - m3BarWin.uniDragStartAxis
                                            if (!m3BarWin.uniDragActive && Math.abs(d) > 7)
                                                m3BarWin.uniDragActive = true
                                            if (m3BarWin.uniDragActive) {
                                                m3BarWin.uniDragDelta = d
                                                const cnt = m3UniVAppsHost.appCnt
                                                m3BarWin.uniDragToIdx = Math.max(0, Math.min(cnt - 1, Math.round(index + d / m3UniVAppsHost.slotStep)))
                                            }
                                        }
                                    }
                                    onReleased: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            const snap = {
                                                name: modelData.name || modelData.target || "App",
                                                target: modelData.target || "",
                                                args: modelData.args || "",
                                                pinned: !!modelData.pinned,
                                                running: !!modelData.running,
                                                active: !!modelData.active
                                            }
                                            const pt = m3UniVAppSlot.mapToItem(m3BarWin.contentItem, m3UniVAppSlot.width * 0.5, m3UniVAppSlot.height * 0.5)
                                            Qt.callLater(() => m3Root.openDockMenu(snap, m3BarWin.targetX + Math.round(pt.x), m3BarWin.targetY + Math.round(pt.y)))
                                            return
                                        }
                                        if (mouse.button === Qt.LeftButton) {
                                            const wasDrag = m3BarWin.uniDragActive
                                            const fromI = m3BarWin.uniDragFromIdx
                                            const toI = m3BarWin.uniDragToIdx
                                            m3BarWin.uniDragFromIdx = -1
                                            m3BarWin.uniDragToIdx = -1
                                            m3BarWin.uniDragDelta = 0
                                            m3BarWin.uniDragActive = false
                                            if (wasDrag) {
                                                if (fromI >= 0 && toI >= 0 && fromI !== toI) {
                                                    const appsSnap = (m3Root.m3DockApps || []).slice(0)
                                                    Qt.callLater(() => AppLauncher.reorderDock(appsSnap, fromI, toI))
                                                }
                                            } else {
                                                const tgt = modelData.target || ""; const args = modelData.args || ""
                                                const run = !!modelData.running
                                                Qt.callLater(() => {
                                                    if (run) WindowTracker.activateOrToggle(tgt)
                                                    else AppLauncher.launch(tgt, args)
                                                })
                                            }
                                        }
                                    }
                                    onCanceled: {
                                        if (m3BarWin.uniDragFromIdx === index) {
                                            m3BarWin.uniDragFromIdx = -1
                                            m3BarWin.uniDragToIdx = -1
                                            m3BarWin.uniDragDelta = 0
                                            m3BarWin.uniDragActive = false
                                        }
                                    }
                                }
                            }
                        }
                        }

                        Rectangle {
                            visible: (m3Root.m3DockUtils || []).length > 0
                            width: 24; height: 1; anchors.horizontalCenter: parent.horizontalCenter
                            color: m3Root.colLayer0Border
                        }

                        Column {
                            visible: (m3Root.m3DockUtils || []).length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 5
                            Repeater {
                                model: m3Root.m3DockUtils
                                delegate: Rectangle {
                                    id: uniVUtilPill
                                    required property var modelData
                                    width: 36; height: 36; radius: 13
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    color: modelData.active ? m3Root.colPrimaryContainer : (uniVUtilMa.containsMouse ? m3Root.colLayer2 : m3Root.colSurfaceVariant)
                                    border.width: modelData.active ? 1 : 0; border.color: m3Root.colPrimary
                                    Image {
                                        visible: !(uniVUtilPill.modelData.kind === "timer" && uniVUtilPill.modelData.badge !== "")
                                        anchors.centerIn: parent
                                        width: 24; height: 24; sourceSize.width: 48; sourceSize.height: 48; smooth: true
                                        source: m3Root.presetDirUrl + "assets/dock-icons/" + uniVUtilPill.modelData.ic + ".png"
                                    }
                                    Text {
                                        visible: uniVUtilPill.modelData.kind === "timer" && uniVUtilPill.modelData.badge !== ""
                                        anchors.centerIn: parent
                                        text: uniVUtilPill.modelData.badge
                                        font.family: "Consolas"; font.pixelSize: 9; font.weight: Font.Bold
                                        color: m3Root.colPrimary
                                    }
                                    MouseArea {
                                        id: uniVUtilMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                                        onClicked: mouse => {
                                            const pt = uniVUtilPill.mapToItem(m3BarWin.contentItem, uniVUtilPill.width * 0.5, uniVUtilPill.height * 0.5)
                                            m3Root.triggerDockUtil(uniVUtilPill.modelData.kind, mouse.button === Qt.RightButton, m3BarWin.targetX + Math.round(pt.x), m3BarWin.targetY + Math.round(pt.y))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Bottom Status Cluster: Divider + Pinned Tray Column + Tray + Media + Clipboard + Wallpaper + Settings Gear + Clock + Control Center
                Column {
                    id: m3UniVBotCluster
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 10
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6

                    Column {
                        id: m3UniVBotTopCol
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        Rectangle { width: 28; height: 1; anchors.horizontalCenter: parent.horizontalCenter; color: m3Root.colLayer0Border }
                    }

                    M3PinnedTrayGroup {
                        m3Root: m3Root
                        anchors.horizontalCenter: parent.horizontalCenter
                        vertical: true
                        slotSize: 22
                        iconSize: 15
                        fixedWidth: 30
                        maxSlots: m3BarWin.computedMaxTraySlots
                    }

                    Column {
                        id: m3UniVBotLowerCol
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        Rectangle {
                            width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.trayPopupOpen || m3UniVTrayMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 16; text: m3Root.hasSymbols ? (m3Root.trayPopupOpen ? "keyboard_arrow_up" : "keyboard_arrow_down") : "▾"; color: (m3Root.trayPopupOpen || m3UniVTrayMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            Rectangle { visible: TrayService.unpinnedCount > 0 && !m3Root.trayPopupOpen; anchors.right: parent.right; anchors.top: parent.top; width: 6; height: 6; radius: 3; color: m3Root.colPrimary }
                            MouseArea { id: m3UniVTrayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleTrayPopup()) }
                        }

                        Rectangle {
                            visible: !m3Root.dockShowMedia
                            width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                            color: (m3Root.mediaPopupOpen || m3UniVMediaMa.containsMouse) ? m3Root.colPrimaryContainer : m3Root.colSurfaceVariant
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? (MediaService.hasSession && MediaService.isPlaying ? "pause" : "music_note") : "♪"; color: m3Root.colPrimary }
                            MouseArea { id: m3UniVMediaMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleMediaPopup()) }
                        }

                    Rectangle {
                        visible: !m3Root.dockShowClipboard
                        width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                        color: (m3Root.clipboardPopupOpen || m3UniVClipMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "content_paste" : "📋"; color: (m3Root.clipboardPopupOpen || m3UniVClipMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniVClipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleClipboardPopup()) }
                    }

                    Rectangle {
                        width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                        color: m3UniVTermMa.containsMouse ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "terminal" : ">_"; color: m3UniVTermMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea {
                            id: m3UniVTermMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (typeof TerminalService === "undefined") return
                                const wt = (mouse.button === Qt.RightButton)
                                Qt.callLater(() => TerminalService.launchTerminal(wt ? "wt" : ""))
                            }
                        }
                    }

                    Rectangle {
                        width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                        color: (m3Root.wallpaperPickerOpen || m3UniVWpMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "wallpaper" : "🖼"; color: (m3Root.wallpaperPickerOpen || m3UniVWpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniVWpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleWallpaperPicker()) }
                    }

                    Rectangle {
                        width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                        color: (m3Root.settingsModalOpen || m3UniVGearMa.containsMouse) ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "settings" : "⚙"; color: (m3Root.settingsModalOpen || m3UniVGearMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniVGearMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleSettingsModal()) }
                    }

                    Rectangle {
                        width: 36; height: 34; radius: 11; anchors.horizontalCenter: parent.horizontalCenter
                        color: (m3Root.calendarPopupOpen || m3UniVClkMa.containsMouse) ? m3Root.colPrimaryContainer : "transparent"
                        Column {
                            anchors.centerIn: parent; spacing: -2
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "HH"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colPrimary }
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "mm"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                        }
                        MouseArea { id: m3UniVClkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleCalendarPopup()) }
                    }

                    Rectangle {
                        width: 30; height: 30; radius: 15; anchors.horizontalCenter: parent.horizontalCenter
                        color: (m3Root.sidebarOpen || m3UniVQpMa.containsMouse) ? m3Root.colPrimary : m3Root.colLayer1
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "tune" : "☰"; color: (m3Root.sidebarOpen || m3UniVQpMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        MouseArea { id: m3UniVQpMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleQuickPanel(false)) }
                    }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 2. Draggable Widget 1: UserCardWidget (276 x 252)
    // =========================================================================
    M3DraggableWidget {
        id: wUserCard
        widgetKey: "userCard"
        widgetTitle: "User Card"
        defaultX: Math.round(18 * m3Root.uiScale)
        defaultY: 50
        baseW: 276
        baseH: 252

        Rectangle {
            width: 276; height: 252; radius: 30
            color: Qt.rgba(wUserCard.pal.layer1.r, wUserCard.pal.layer1.g, wUserCard.pal.layer1.b, 0.72)
            border.width: 1; border.color: wUserCard.pal.border

            Rectangle {
                x: 18; y: 66; width: 240; height: 168; radius: 18
                color: wUserCard.pal.primaryContainer

                Column {
                    anchors { top: parent.top; topMargin: 44; left: parent.left; leftMargin: 16; right: parent.right; rightMargin: 16 }
                    spacing: 10

                    Row {
                        width: parent.width; spacing: 6
                        Text { font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? m3Root.weatherQuip().icon : m3Root.weatherQuip().fb; color: wUserCard.pal.onPrimaryContainer; opacity: 0.85 }
                        Text { width: parent.width - 22; elide: Text.ElideRight; text: m3Root.weatherQuip().text; font.family: "Segoe UI"; font.pixelSize: 12; color: wUserCard.pal.onPrimaryContainer; opacity: 0.88 }
                    }

                    Row {
                        width: parent.width; spacing: 8
                        Rectangle {
                            width: parent.width - 96; height: 40; radius: 20
                            color: ucLockMa.containsMouse ? wUserCard.pal.primary : wUserCard.pal.onPrimaryContainer
                            Row {
                                anchors.centerIn: parent; spacing: 5
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 16; text: m3Root.hasSymbols ? "lock" : "🔒"; color: wUserCard.pal.primaryContainer }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: "Lock"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: wUserCard.pal.primaryContainer }
                            }
                            MouseArea { id: ucLockMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.lockScreen()) }
                        }
                        Rectangle {
                            width: 40; height: 40; radius: 20
                            color: ucSetMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                            border.width: 1; border.color: wUserCard.pal.onPrimaryContainer
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "widgets" : "⊞"; color: wUserCard.pal.onPrimaryContainer }
                            MouseArea {
                                id: ucSetMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.callLater(() => m3Root.toggleSidebarView("widgets"))
                            }
                        }
                        Rectangle {
                            width: 40; height: 40; radius: 20
                            color: ucPwrMa.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"
                            border.width: 1; border.color: wUserCard.pal.onPrimaryContainer
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "power_settings_new" : "⏻"; color: wUserCard.pal.onPrimaryContainer }
                            MouseArea { id: ucPwrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.toggleQuickPanel(false)) }
                        }
                    }
                }
            }

            Row {
                x: 24; y: 18; width: 228; spacing: 12
                Rectangle {
                    id: ucAvBox
                    width: 64; height: 64; radius: 32; color: wUserCard.pal.primaryContainer; border.width: 2; border.color: wUserCard.pal.primary

                    Text {
                        visible: ucAvImg.status !== Image.Ready
                        anchors.centerIn: parent
                        text: (m3Root.userDisplayName || "U").charAt(0).toUpperCase()
                        font.family: "Segoe UI"
                        font.pixelSize: 26
                        font.weight: Font.Bold
                        color: wUserCard.pal.onPrimaryContainer
                    }

                    Rectangle {
                        id: ucAvMask
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 30
                        visible: false
                        layer.enabled: true
                    }

                    Item {
                        anchors.fill: parent
                        anchors.margins: 2
                        visible: m3Root.userAvatarUrl !== "" && ucAvImg.status === Image.Ready
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: ucAvMask
                        }
                        Image {
                            id: ucAvImg
                            anchors.fill: parent
                            source: m3Root.userAvatarUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                        }
                    }

                    MouseArea {
                        id: ucAvMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onDoubleClicked: Qt.callLater(() => {
                            const url = SystemControl.pickImageFile("Choose Profile Avatar")
                            if (url !== "")
                                m3Root.setUserAvatar(url)
                        })
                    }
                }
                Column {
                    anchors.top: parent.top; anchors.topMargin: 10
                    width: (wUserCard.isHovered && !m3Root.widgetEditMode) ? 124 : 152
                    spacing: 2
                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        onDoubleTapped: Qt.callLater(() => m3Root.openWidgetColorEditor("userCard", "User Card"))
                    }
                    Text { width: parent.width; elide: Text.ElideRight; text: m3Root.userDisplayName || "User"; font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: "#FFFFFF" }
                    Text { width: parent.width; elide: Text.ElideRight; text: "Up • " + (WindowTracker.uptimeText || "0m"); font.family: "Segoe UI"; font.pixelSize: 11; color: wUserCard.pal.onLayer1 }
                }
            }

            Rectangle {
                visible: wUserCard.isHovered && !m3Root.widgetEditMode
                anchors.top: parent.top; anchors.right: parent.right
                anchors.topMargin: 12; anchors.rightMargin: 12
                width: 26; height: 26; radius: 13
                color: ucEditMa.containsMouse ? wUserCard.pal.primary : wUserCard.pal.layer0
                border.width: 1; border.color: wUserCard.pal.primary
                Text {
                    anchors.centerIn: parent
                    font.family: m3Root.iconFontName; font.pixelSize: 14
                    text: m3Root.hasSymbols ? "edit" : "✎"
                    color: ucEditMa.containsMouse ? wUserCard.pal.onPrimary : wUserCard.pal.primary
                }
                MouseArea {
                    id: ucEditMa
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.callLater(() => m3Root.openWidgetColorEditor("userCard", "User Card"))
                }
            }
        }
    }

    // =========================================================================
    // 3. Draggable Widget 2: WorldClockWidget (276 x 252)
    // =========================================================================
    M3DraggableWidget {
        id: wWorldClock
        widgetKey: "worldClock"
        widgetTitle: "World Clock"
        defaultX: Math.round(18 * m3Root.uiScale)
        defaultY: Math.round(50 + 264 * m3Root.uiScale)
        baseW: 276
        baseH: 252

        Rectangle {
            width: 276; height: 252; radius: 30
            color: wWorldClock.pal.primaryContainer; border.width: 1; border.color: wWorldClock.pal.border

            Column {
                anchors.fill: parent; anchors.margins: 14; spacing: 8
                Item {
                    width: parent.width; height: 28
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "location_on" : "📍"; color: wWorldClock.pal.onPrimaryContainer; opacity: 0.7 }
                        Text { anchors.verticalCenter: parent.verticalCenter; width: 180; elide: Text.ElideRight; text: WeatherService.city || "Local Time"; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Medium; color: wWorldClock.pal.onPrimaryContainer }
                    }
                    Rectangle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 14
                        color: Qt.rgba(wWorldClock.pal.layer0.r, wWorldClock.pal.layer0.g, wWorldClock.pal.layer0.b, 0.35)
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 14; text: m3Root.hasSymbols ? "tune" : "⚙"; color: wWorldClock.pal.onSurfaceVariant }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => {
                                m3Root.worldClockEditSlot = 0
                                m3Root.toggleSidebarView("worldclock")
                            })
                        }
                    }
                }
                Column {
                    width: parent.width; spacing: -4
                    Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: Qt.formatDateTime(m3Root.nowDate, "hh:mm AP"); font.family: "Segoe UI"; font.pixelSize: 38; font.weight: Font.Bold; color: wWorldClock.pal.onPrimaryContainer }
                    Text { width: parent.width; horizontalAlignment: Text.AlignRight; text: Qt.formatDateTime(m3Root.nowDate, "dddd, MMMM d yyyy"); font.family: "Segoe UI"; font.pixelSize: 11; color: wWorldClock.pal.onPrimaryContainer; opacity: 0.72 }
                }
                Grid {
                    width: parent.width; columns: 2; columnSpacing: 6; rowSpacing: 6
                    Repeater {
                        model: m3Root.worldCities
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property var wt: m3Root.fmtWorldTime(m3Root.nowDate, modelData.off)
                            readonly property color fg: wt.isDay ? wWorldClock.pal.onPrimary : wWorldClock.pal.onLayer0
                            width: 120; height: 54; radius: 14
                            color: wt.isDay ? wWorldClock.pal.primary : Qt.rgba(wWorldClock.pal.layer0.r, wWorldClock.pal.layer0.g, wWorldClock.pal.layer0.b, 0.45)

                            Column {
                                anchors.fill: parent; anchors.margins: 8; spacing: 2
                                Row {
                                    width: parent.width
                                    Text { width: parent.width - 26; elide: Text.ElideRight; text: modelData.city; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Medium; color: fg }
                                    Text { width: 26; horizontalAlignment: Text.AlignRight; text: modelData.tz; font.family: "Consolas"; font.pixelSize: 10; color: fg; opacity: 0.65 }
                                }
                                Item {
                                    width: parent.width; height: 18
                                    Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: wt.text; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: fg }
                                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 12; text: m3Root.hasSymbols ? (wt.isDay ? "wb_sunny" : "bedtime") : (wt.isDay ? "☀" : "☾"); color: fg }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const sl = index
                                    Qt.callLater(() => {
                                        if (m3Root.sidebarOpen && m3Root.sidebarSubView === "worldclock" && m3Root.worldClockEditSlot !== sl) {
                                            m3Root.worldClockEditSlot = sl
                                        } else {
                                            m3Root.worldClockEditSlot = sl
                                            m3Root.toggleSidebarView("worldclock")
                                        }
                                    })
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 4. Draggable Widget 3: DigitalClock (Tight 148 x 158 Hitbox!)
    // =========================================================================
    M3DraggableWidget {
        id: wDigitalClock
        widgetKey: "digitalClock"
        widgetTitle: "Digital Clock"
        defaultX: Math.max(Math.round(310 * m3Root.uiScale), m3Root.sw - Math.round(440 * m3Root.uiScale)) + Math.round(136 * m3Root.uiScale)
        defaultY: Math.max(46, m3Root.sh - Math.round((158 + 12 + 120 + 12 + 120 + 12 + 120) * m3Root.uiScale) - 76)
        baseW: 148
        baseH: 158

        Item {
            id: wDigitalClkInner
            width: 148; height: 158
            readonly property bool darkInkMode: wDigitalClock.pal.synced && !m3Root.wallpaperIsDark
            readonly property color hourCol: darkInkMode
                ? Qt.hsla(m3Root.seedHue, Math.min(0.84, Math.max(0.45, m3Root.seedSat + 0.14)), 0.36, 1.0)
                : wDigitalClock.pal.primary
            readonly property color minCol: darkInkMode
                ? Qt.hsla(m3Root.seedHue, Math.min(0.42, m3Root.seedSat), 0.14, 1.0)
                : wDigitalClock.pal.onPrimaryContainer
            readonly property color shadowCol: darkInkMode ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.50)

            Column {
                anchors.horizontalCenter: parent.horizontalCenter; y: 2; spacing: -18; opacity: 0.42
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "HH"); font.family: "Segoe UI"; font.pixelSize: 58; font.weight: Font.Black; color: wDigitalClkInner.shadowCol }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "mm"); font.family: "Segoe UI"; font.pixelSize: 58; font.weight: Font.Black; color: wDigitalClkInner.shadowCol }
            }
            Column {
                anchors.horizontalCenter: parent.horizontalCenter; spacing: -18
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(m3Root.nowDate, "HH")
                    font.family: "Segoe UI"; font.pixelSize: 58; font.weight: Font.Black
                    color: wDigitalClkInner.hourCol
                    style: Text.Outline; styleColor: wDigitalClkInner.shadowCol
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(m3Root.nowDate, "mm")
                    font.family: "Segoe UI"; font.pixelSize: 58; font.weight: Font.Black
                    color: wDigitalClkInner.minCol
                    style: Text.Outline; styleColor: wDigitalClkInner.shadowCol
                }
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom
                width: 78; height: 46; radius: 14; color: wDigitalClock.pal.layer1; border.width: 1; border.color: wDigitalClock.pal.border
                Column {
                    anchors.centerIn: parent; spacing: 0
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "MMM ddd").toUpperCase(); font.family: "Consolas"; font.pixelSize: 10; font.weight: Font.Bold; color: wDigitalClock.pal.primary }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(m3Root.nowDate, "dd"); font.family: "Segoe UI"; font.pixelSize: 20; font.weight: Font.Black; color: wDigitalClock.pal.onLayer0 }
                }
            }
        }
    }

    // =========================================================================
    // 5. Draggable Widget 4: MediaWidget (420 x 120, Cookie12Sided Play)
    // =========================================================================
    M3DraggableWidget {
        id: wMedia
        widgetKey: "media"
        widgetTitle: "Media Player"
        defaultX: Math.max(Math.round(310 * m3Root.uiScale), m3Root.sw - Math.round(440 * m3Root.uiScale))
        defaultY: Math.max(46, m3Root.sh - Math.round((120 + 12 + 120 + 12 + 120) * m3Root.uiScale) - 76)
        baseW: 420
        baseH: 120

        Rectangle {
            width: 420; height: 120; radius: 30
            color: Qt.rgba(0, 0, 0, 0.004)
        }

        Rectangle {
            id: wMediaCard
            width: 420; height: 120; radius: 30
            color: wMedia.pal.primaryContainer; border.width: 1; border.color: wMedia.pal.border; clip: true

            readonly property bool hasActiveMedia: MediaService.hasSession && (MediaService.isPlaying || (MediaService.title || "") !== "")
            readonly property bool shouldShow: !m3Root.mediaAutoHide || hasActiveMedia || wMedia.isHovered || wMedia.draggingNow || wMedia.resizingNow || m3Root.widgetEditMode || (m3Root.colorModalOpen && m3Root.colorEditKey === "media")
            opacity: shouldShow ? 1.0 : 0.0
            scale: shouldShow ? 1.0 : 0.96
            enabled: opacity > 0.05
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

            Item {
                x: 10; y: 10; width: 100; height: 100

                Rectangle {
                    id: mwArtMask
                    anchors.fill: parent
                    radius: 22
                    visible: false
                    layer.enabled: true
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 22
                    color: wMedia.pal.layer1
                }

                Item {
                    anchors.fill: parent
                    visible: MediaService.artUrl !== ""
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: mwArtMask
                    }
                    Image {
                        anchors.fill: parent
                        source: MediaService.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        smooth: true
                    }
                }

                Text {
                    visible: MediaService.artUrl === ""
                    anchors.centerIn: parent
                    font.family: m3Root.iconFontName; font.pixelSize: 36
                    text: m3Root.hasSymbols ? "music_note" : "♫"
                    color: wMedia.pal.onPrimaryContainer; opacity: 0.78
                }
            }

            Item {
                id: mwInfoBox
                x: 124; y: 12; width: 282; height: 96
                property real mwLivePos: MediaService.positionSec

                Connections {
                    target: MediaService
                    function onTimelineChanged() {
                        if (!mwWavySeek.dragging)
                            mwInfoBox.mwLivePos = MediaService.positionSec
                    }
                    function onMediaChanged() {
                        mwWavySeek.settleFrac = -1
                        mwInfoBox.mwLivePos = MediaService.positionSec
                    }
                }

                Timer {
                    id: mwLiveTimer
                    interval: 500
                    repeat: true
                    running: !m3Root.fullscreenActive && wMediaCard.shouldShow && mwWavySeek.visible && MediaService.hasSession && MediaService.isPlaying && !mwWavySeek.dragging && mwWavySeek.settleFrac < 0
                    onTriggered: {
                        const step = 0.5 * Math.max(0.1, MediaService.playbackRate)
                        if (MediaService.durationSec > 0)
                            mwInfoBox.mwLivePos = Math.min(MediaService.durationSec, mwInfoBox.mwLivePos + step)
                        else
                            mwInfoBox.mwLivePos += step
                    }
                }

                Column {
                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; spacing: 2
                    Text { width: parent.width; elide: Text.ElideRight; text: (MediaService.hasSession && MediaService.artist !== "") ? MediaService.artist : "Play"; font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.DemiBold; color: wMedia.pal.onPrimaryContainer }
                    Text { width: parent.width; elide: Text.ElideRight; text: (MediaService.hasSession && MediaService.title !== "") ? MediaService.title : "Something"; font.family: "Segoe UI"; font.pixelSize: 13; color: wMedia.pal.onPrimaryContainer; opacity: 0.65 }
                }

                Item {
                    anchors.left: parent.left
                    anchors.right: mwCtrlPill.left
                    anchors.rightMargin: 10
                    anchors.bottom: parent.bottom
                    height: 44

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        spacing: 2

                        M3WavySeekbar {
                            id: mwWavySeek
                            width: parent.width
                            height: 18
                            waveAmplitude: 2.4
                            waveLength: 18
                            trackThickness: 3.5
                            thumbWidth: 3.5
                            thumbHeight: 14
                            thumbGap: 4
                            activeColor: wMedia.pal.primary
                            trackColor: Qt.rgba(wMedia.pal.onPrimaryContainer.r, wMedia.pal.onPrimaryContainer.g, wMedia.pal.onPrimaryContainer.b, 0.22)
                            value: (MediaService.durationSec > 0) ? Math.max(0, Math.min(1, mwInfoBox.mwLivePos / MediaService.durationSec)) : 0
                            playing: MediaService.hasSession && MediaService.isPlaying
                            interactive: MediaService.canSeek && MediaService.durationSec > 0
                            onSeekRequested: frac => {
                                if (MediaService.canSeek && MediaService.durationSec > 0) {
                                    mwInfoBox.mwLivePos = frac * MediaService.durationSec
                                    MediaService.seek(mwInfoBox.mwLivePos)
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            height: 13
                            Text {
                                anchors.left: parent.left
                                font.family: "Segoe UI"; font.pixelSize: 10
                                color: wMedia.pal.onPrimaryContainer; opacity: 0.72
                                text: {
                                    const s = Math.max(0, Math.floor(Number(mwWavySeek.showingOverride ? (mwWavySeek.displayValue * MediaService.durationSec) : mwInfoBox.mwLivePos) || 0))
                                    const m = Math.floor(s / 60)
                                    const r = s % 60
                                    return m + ":" + (r < 10 ? "0" : "") + r
                                }
                            }
                            Text {
                                anchors.right: parent.right
                                font.family: "Segoe UI"; font.pixelSize: 10
                                color: wMedia.pal.onPrimaryContainer; opacity: 0.72
                                text: {
                                    const s = Math.max(0, Math.floor(Number(MediaService.durationSec) || 0))
                                    const m = Math.floor(s / 60)
                                    const r = s % 60
                                    return m + ":" + (r < 10 ? "0" : "") + r
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    id: mwCtrlPill
                    anchors.right: parent.right; anchors.bottom: parent.bottom
                    width: mwCtrlRow.implicitWidth + 12; height: 44; radius: 22
                    color: Qt.rgba(wMedia.pal.onPrimaryContainer.r, wMedia.pal.onPrimaryContainer.g, wMedia.pal.onPrimaryContainer.b, 0.12)

                    Row {
                        id: mwCtrlRow; anchors.centerIn: parent; spacing: 4
                        Rectangle {
                            width: 34; height: 34; radius: 17; anchors.verticalCenter: parent.verticalCenter
                            color: mwPrevMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "skip_previous" : "⏮"; color: wMedia.pal.onPrimaryContainer }
                            MouseArea { id: mwPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => MediaService.previous()) }
                        }
                        MaterialShapeBadge {
                            anchors.verticalCenter: parent.verticalCenter
                            shape: MaterialShape.Shape.Cookie12Sided; color: wMedia.pal.primary; colSymbol: wMedia.pal.onPrimary
                            iconFontFamily: m3Root.iconFontName; useSymbolFont: m3Root.hasSymbols
                            text: MediaService.isPlaying ? "pause" : "play_arrow"; fallbackText: MediaService.isPlaying ? "❚❚" : "▶"
                            iconSize: 22; padding: 9; implicitWidth: 40; implicitHeight: 40
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => MediaService.playPause()) }
                        }
                        Rectangle {
                            width: 34; height: 34; radius: 17; anchors.verticalCenter: parent.verticalCenter
                            color: mwNextMa.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "skip_next" : "⏭"; color: wMedia.pal.onPrimaryContainer }
                            MouseArea { id: mwNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => MediaService.next()) }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 6. Draggable Widget 5: WeatherWidget (420 x 120, Cookie12Sided Badge)
    // =========================================================================
    M3DraggableWidget {
        id: wWeather
        widgetKey: "weather"
        widgetTitle: "Weather"
        defaultX: Math.max(Math.round(310 * m3Root.uiScale), m3Root.sw - Math.round(440 * m3Root.uiScale))
        defaultY: Math.max(46, m3Root.sh - Math.round((120 + 12 + 120) * m3Root.uiScale) - 76)
        baseW: 420
        baseH: 120

        Rectangle {
            width: 420; height: 120; radius: 30
            color: wWeather.pal.primaryContainer; border.width: 1; border.color: wWeather.pal.border

            Column {
                anchors.fill: parent; anchors.margins: 14; spacing: 8
                Item {
                    width: parent.width; height: 48
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                        Text { anchors.verticalCenter: parent.verticalCenter; text: WeatherService.ready ? (WeatherService.temperature + "°C") : "--°C"; font.family: "Segoe UI"; font.pixelSize: 38; font.weight: Font.Bold; color: wWeather.pal.primary }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; width: 195; spacing: -1
                            Text { width: parent.width; elide: Text.ElideRight; text: WeatherService.conditionText || "Fetching weather..."; font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.DemiBold; color: wWeather.pal.onPrimaryContainer }
                            Text { width: parent.width; elide: Text.ElideRight; text: WeatherService.city || "--"; font.family: "Segoe UI"; font.pixelSize: 12; color: wWeather.pal.onPrimaryContainer; opacity: 0.65 }
                        }
                    }
                    MaterialShapeBadge {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        shape: MaterialShape.Shape.Cookie12Sided; color: wWeather.pal.primary; colSymbol: wWeather.pal.onPrimary
                        iconFontFamily: m3Root.iconFontName; useSymbolFont: m3Root.hasSymbols
                        text: m3Root.wmoSymbol(WeatherService.weatherCode); fallbackText: "☁"
                        iconSize: 24; padding: 10; implicitWidth: 46; implicitHeight: 46
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => WeatherService.refresh()) }
                    }
                }
                Row {
                    width: parent.width; height: 36; spacing: 6
                    Repeater {
                        model: [
                            { ic: "humidity_mid", fb: "💧", txt: WeatherService.humidity + "%" },
                            { ic: "rainy",        fb: "🌧", txt: WeatherService.precipProb + "%" },
                            { ic: "air",          fb: "💨", txt: WeatherService.windSpeed + " km/h" },
                            { ic: "wb_twilight",  fb: "☀",  txt: WeatherService.sunrise || "--" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: (392 - 18) / 4; height: 36; radius: 14; color: wWeather.pal.surfaceVariant
                            Row {
                                anchors.centerIn: parent; spacing: 5
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? modelData.ic : modelData.fb; color: wWeather.pal.primary }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.txt; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: wWeather.pal.onSurfaceVariant }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 7. Draggable Widget 6: ResourcesWidget (420 x 120, 3x M3 Shape Cards)
    // =========================================================================
    M3DraggableWidget {
        id: wResources
        widgetKey: "resources"
        widgetTitle: "Resources"
        defaultX: Math.max(Math.round(310 * m3Root.uiScale), m3Root.sw - Math.round(440 * m3Root.uiScale))
        defaultY: Math.max(46, m3Root.sh - Math.round(120 * m3Root.uiScale) - 76)
        baseW: 420
        baseH: 120

        Row {
            width: 420; height: 120; spacing: 12
            Repeater {
                model: [
                    { ic: "planner_review", fb: "⚙", val: WindowTracker.cpuUsage + "%", lbl: "CPU", shape: MaterialShape.Shape.Gem, bg: wResources.pal.primaryContainer, sc: wResources.pal.primary },
                    { ic: "memory", fb: "▦", val: WindowTracker.ramUsage + "%", lbl: "RAM", shape: MaterialShape.Shape.Cookie4Sided, bg: wResources.pal.secondaryContainer, sc: wResources.pal.secondary },
                    { ic: WindowTracker.hasBattery ? "battery_full" : "thermostat", fb: WindowTracker.hasBattery ? "🔋" : "🌡", val: WindowTracker.hasBattery ? (WindowTracker.batteryPercent + "%") : ((WindowTracker.gpuTemp > 0 ? WindowTracker.gpuTemp : WindowTracker.cpuTemp) + "°C"), lbl: WindowTracker.hasBattery ? "Battery" : "Temp", shape: MaterialShape.Shape.Cookie12Sided, bg: wResources.pal.tertiaryContainer, sc: wResources.pal.tertiary }
                ]
                delegate: Rectangle {
                    required property var modelData
                    width: 132; height: 120; radius: 30; color: modelData.bg; border.width: 1; border.color: wResources.pal.border
                    MaterialShapeBadge {
                        anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 14
                        shape: modelData.shape; color: modelData.sc; colSymbol: wResources.pal.onPrimary
                        iconFontFamily: m3Root.iconFontName; useSymbolFont: m3Root.hasSymbols
                        text: modelData.ic; fallbackText: modelData.fb; iconSize: 17; padding: 7; implicitWidth: 34; implicitHeight: 34
                    }
                    Column {
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 14; spacing: -2
                        Text { text: modelData.val; font.family: "Segoe UI"; font.pixelSize: 28; font.weight: Font.Bold; color: wResources.pal.onPrimaryContainer }
                        Text { text: modelData.lbl; font.family: "Segoe UI"; font.pixelSize: 12; color: wResources.pal.onPrimaryContainer; opacity: 0.65 }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 8. Material 3 Expressive 4-Way Dock / Taskbar (Bottom, Top, Left, Right)
    // =========================================================================
    PanelWindow {
        id: m3DockWin
        readonly property string edge: m3Root.dockEdge
        readonly property bool isVert: edge === "left" || edge === "right"
        readonly property bool isVertical: isVert
        readonly property bool isTop: edge === "top"
        readonly property bool isBot: edge === "bottom"
        readonly property bool isLeft: edge === "left"
        readonly property bool isRight: edge === "right"
        readonly property int sameEdgeClearance: (m3Root.barEdge === edge && !m3Root.barAutoHide && !m3Root.fullscreenActive)
            ? (m3Root.barThickness + 4) : 0

        readonly property bool dockEdgeOverlap: isTop ? WindowTracker.topOverlap
            : (isLeft ? WindowTracker.leftOverlap
                : (isRight ? WindowTracker.rightOverlap : WindowTracker.dockOverlap))
        readonly property bool dockEdgeHovered: isTop ? WindowTracker.topEdgeHovered
            : (isLeft ? WindowTracker.leftEdgeHovered
                : (isRight ? WindowTracker.rightEdgeHovered : WindowTracker.bottomEdgeHovered))

        visible: !m3Root.unifiedBarDock && !m3Root.fullscreenActive && (!dockShouldHide || hideProgress < 0.99 || dockEdgeHovered)
        acceptFileDrops: true
        blurBehind: false
        color: "transparent"

        property bool dropFlash: false
        property string hoveredLabel: ""
        property real hoveredCenterX: 0
        property int dragFromIdx: -1
        property int dragToIdx: -1
        property real dragStartHostAxis: 0
        property real dragDeltaAxis: 0
        property bool dragActive: false

        readonly property int slotW: 54
        readonly property int appCount: (m3Root.m3DockApps || []).length
        readonly property int utilCount: (m3Root.m3DockUtils || []).length
        readonly property int appsAxisExtent: Math.max(slotW, appCount * slotW)
        readonly property int utilAxisExtent: utilCount > 0 ? (utilCount * 46 + 10) : 0
        readonly property int pillMainExtent: isVert
            ? Math.max(240, Math.min(m3Root.sh - 48, appsAxisExtent + utilAxisExtent + (m3Root.showPinButton ? 142 : 82)))
            : Math.max(260, Math.min(m3Root.sw - 48, appsAxisExtent + utilAxisExtent + (m3Root.showPinButton ? 142 : 82)))
        readonly property int pillW: isVert ? 64 : pillMainExtent
        readonly property int pillH: isVert ? pillMainExtent : 64
        readonly property int targetW: isVert ? 104 : (pillW + 24)
        readonly property int targetH: isVert ? (pillH + 24) : 108
        readonly property int targetX: isLeft ? sameEdgeClearance
            : (isRight ? Math.max(0, m3Root.sw - targetW - sameEdgeClearance)
                : Math.round((m3Root.sw - targetW) * 0.5))
        readonly property int targetY: isTop ? sameEdgeClearance
            : (isBot ? Math.max(40, m3Root.sh - targetH - sameEdgeClearance)
                : Math.round((m3Root.sh - targetH) * 0.5))

        readonly property bool dockShouldHide: m3Root.fullscreenActive
            || (!m3Root.dockPinned
                && dockEdgeOverlap
                && !dockEdgeHovered
                && !m3DockHover.hovered
                && !m3Root.launcherOpen
                && !m3Root.dockMenuOpen
                && !m3Root.previewActive
                && !m3Root.dockExtrasOpen
                && !m3DockWin.dragActive)
        readonly property bool motionOut: m3Root.themeHub ? m3Root.themeHub.motionDockOut : false

        property real hideProgress: (dockShouldHide || motionOut) ? 1.0 : 0.0
        Behavior on hideProgress {
            NumberAnimation { duration: 240; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] }
        }

        clickThrough: m3Root.unifiedBarDock || m3Root.fullscreenActive || hideProgress > 0.85

        function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }

        Timer {
            id: m3DropFlashTimer
            interval: 1200
            repeat: false
            onTriggered: m3DockWin.dropFlash = false
        }

        x: targetX; y: targetY; width: targetW; height: targetH

        Component.onCompleted: syncGeo()
        onTargetXChanged: syncGeo()
        onTargetYChanged: syncGeo()
        onTargetWChanged: syncGeo()
        onTargetHChanged: syncGeo()
        onVisibleChanged: if (visible) syncGeo()

        onFilesDropped: files => {
            const list = files
            Qt.callLater(() => {
                const added = AppLauncher.pinDroppedFiles(list)
                if (added > 0) {
                    m3DockWin.dropFlash = true
                    m3DropFlashTimer.restart()
                }
            })
        }

        Item {
            anchors.fill: parent
            HoverHandler { id: m3DockHover }

            // Floating Hover Tooltip OR Drop Feedback Pill (Top / Bottom)
            Rectangle {
                id: m3DockTooltip
                visible: !m3DockWin.isVert && (m3DockWin.dropFlash || (m3DockWin.hoveredLabel !== "" && !m3DockWin.dragActive)) && m3DockWin.hideProgress < 0.25
                y: m3DockWin.isTop
                   ? (78 - Math.round(m3DockWin.hideProgress * (m3DockWin.targetH + 8)))
                   : (2 + Math.round(m3DockWin.hideProgress * (m3DockWin.targetH + 8)))
                x: m3DockWin.dropFlash
                   ? Math.round((parent.width - width) * 0.5)
                   : Math.max(8, Math.min(parent.width - width - 8, Math.round(m3DockWin.hoveredCenterX - width * 0.5)))
                height: 26
                width: Math.min(220, m3DockTipTxt.implicitWidth + 20)
                radius: 13
                color: m3DockWin.dropFlash ? m3Root.colPrimary : m3Root.colLayer1
                border.width: 1
                border.color: m3DockWin.dropFlash ? m3Root.colPrimary : m3Root.colLayer0Border
                Behavior on x { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                Text {
                    id: m3DockTipTxt
                    anchors.centerIn: parent
                    width: Math.min(200, implicitWidth)
                    elide: Text.ElideRight
                    text: m3DockWin.dropFlash ? m3Root.tr("Pinned to Dock!", "Đã ghim vào Dock!") : m3DockWin.hoveredLabel
                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                    color: m3DockWin.dropFlash ? m3Root.colOnPrimary : m3Root.colOnLayer0
                }
            }

            Rectangle {
                id: m3DockPill
                x: m3DockWin.isLeft ? (8 - Math.round(m3DockWin.hideProgress * (m3DockWin.targetW + 8)))
                   : (m3DockWin.isRight ? (32 + Math.round(m3DockWin.hideProgress * (m3DockWin.targetW + 8))) : 12)
                y: m3DockWin.isTop ? (8 - Math.round(m3DockWin.hideProgress * (m3DockWin.targetH + 8)))
                   : (m3DockWin.isBot ? (34 + Math.round(m3DockWin.hideProgress * (m3DockWin.targetH + 8))) : 12)
                width: m3DockWin.pillW
                height: m3DockWin.pillH
                radius: 32
                color: (m3Root.dockIsTransparent || m3Root.dockIsBlur) ? "transparent" : m3Root.colLayer0
                border.width: m3DockWin.dropFlash ? 2 : (m3Root.dockIsTransparent ? 0 : 1)
                border.color: m3DockWin.dropFlash
                    ? m3Root.colPrimary
                    : (m3Root.dockIsBlur ? Qt.rgba(1, 1, 1, 0.28) : m3Root.colLayer0Border)
                antialiasing: true

                Item {
                    id: m3DockGlassHost
                    visible: m3Root.dockIsBlur
                    anchors.fill: parent
                    anchors.margins: 1
                    z: 0

                    Rectangle {
                        id: m3DockGlassMask
                        anchors.fill: parent
                        radius: Math.max(4, m3DockPill.radius - 1)
                        visible: false
                        layer.enabled: true
                    }

                    Item {
                        id: m3DockGlassSrc
                        anchors.fill: parent
                        visible: false
                        clip: true
                        layer.enabled: true

                        Image {
                            visible: m3Root.wpGlassRev > 0
                            x: -(m3DockWin.x + m3DockPill.x + 1)
                            y: -(m3DockWin.y + m3DockPill.y + 1)
                            width: m3Root.sw
                            height: m3Root.sh
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: false
                            opacity: 0.72
                            source: m3Root.wpGlassRev > 0 ? ("image://deskglass/wp/" + m3Root.wpGlassRev) : ""
                        }
                        Rectangle {
                            anchors.fill: parent
                            color: Qt.rgba(14/255, 18/255, 28/255, 0.56)
                        }
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                orientation: Gradient.Vertical
                                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.18) }
                                GradientStop { position: 0.42; color: Qt.rgba(1, 1, 1, 0.02) }
                                GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.16) }
                            }
                        }
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: m3DockGlassSrc
                        maskEnabled: true
                        maskSource: m3DockGlassMask
                        maskThresholdMin: 0.3
                        maskSpreadAtMin: 0.25
                    }
                }

                Grid {
                    id: m3DockRow
                    z: 2
                    anchors.centerIn: parent
                    columns: m3DockWin.isVert ? 1 : 5
                    horizontalItemAlignment: Grid.AlignHCenter
                    verticalItemAlignment: Grid.AlignVCenter
                    spacing: 8

                    // Pin Auto-Hide Toggle
                    Rectangle {
                        id: m3DockPinBtn
                        visible: m3Root.showPinButton
                        width: 44; height: 44; radius: 22
                        color: m3DockPinMa.containsMouse ? m3Root.colPrimary : (m3Root.dockPinned ? m3Root.colPrimaryContainer : m3Root.colLayer1)
                        Text {
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font.family: m3Root.iconFontName
                            font.pixelSize: 20
                            text: m3Root.hasSymbols ? "keep" : "📌"
                            color: m3DockPinMa.containsMouse ? m3Root.colOnPrimary : (m3Root.dockPinned ? m3Root.colPrimary : m3Root.colOnLayer1)
                        }
                        MouseArea {
                            id: m3DockPinMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: { m3DockWin.hoveredLabel = m3DockPinMa.dockLabelText; m3DockWin.hoveredCenterX = m3DockPill.x + 32 }
                            readonly property string dockLabelText: m3Root.dockPinned ? m3Root.tr("Dock: Always visible", "Dock: Luôn hiện") : m3Root.tr("Dock: Auto-hide", "Dock: Tự động ẩn")
                            onExited: { if (m3DockWin.hoveredLabel.indexOf("Dock:") === 0) m3DockWin.hoveredLabel = "" }
                            onClicked: Qt.callLater(() => { if (m3Root.themeHub) m3Root.themeHub.setDockAutoHide(!m3Root.themeHub.dockAutoHide) })
                        }
                    }

                    Item {
                        id: m3DockDiv1
                        visible: m3Root.showPinButton
                        width: m3DockWin.isVert ? 44 : 1
                        height: m3DockWin.isVert ? 1 : 44
                        Rectangle {
                            anchors.centerIn: parent
                            width: m3DockWin.isVert ? 26 : 1
                            height: m3DockWin.isVert ? 1 : 26
                            color: m3Root.colLayer0Border
                        }
                    }

                    // Draggable & Squircle-Masked App Slots
                    Item {
                        id: m3DockAppsHost
                        width: m3DockWin.isVert ? 54 : m3DockWin.appsAxisExtent
                        height: m3DockWin.isVert ? m3DockWin.appsAxisExtent : 54

                        Repeater {
                            model: m3Root.m3DockApps
                            delegate: Item {
                                id: dockSlotItem
                                required property var modelData
                                required property int index

                                readonly property bool isDraggingThis: m3DockWin.dragActive && m3DockWin.dragFromIdx === index
                                readonly property real slotOffset: {
                                    if (!m3DockWin.dragActive || m3DockWin.dragFromIdx < 0 || index === m3DockWin.dragFromIdx)
                                        return 0
                                    if (m3DockWin.dragFromIdx < m3DockWin.dragToIdx && index > m3DockWin.dragFromIdx && index <= m3DockWin.dragToIdx)
                                        return -m3DockWin.slotW
                                    if (m3DockWin.dragFromIdx > m3DockWin.dragToIdx && index >= m3DockWin.dragToIdx && index < m3DockWin.dragFromIdx)
                                        return m3DockWin.slotW
                                    return 0
                                }
                                readonly property real axisPos: isDraggingThis
                                    ? Math.max(-8, Math.min(m3DockWin.appsAxisExtent - m3DockWin.slotW + 8, index * m3DockWin.slotW + m3DockWin.dragDeltaAxis))
                                    : (index * m3DockWin.slotW + slotOffset)

                                x: m3DockWin.isVert ? 0 : axisPos
                                y: m3DockWin.isVert ? axisPos : 0
                                width: m3DockWin.slotW
                                height: m3DockWin.slotW
                                z: isDraggingThis ? 10 : (m3DockItMa.containsMouse ? 4 : 1)

                                Behavior on x {
                                    enabled: !dockSlotItem.isDraggingThis && !m3DockWin.isVert
                                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                }
                                Behavior on y {
                                    enabled: !dockSlotItem.isDraggingThis && m3DockWin.isVert
                                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                }

                                // Subtle pinned-vs-running boundary tick before first unpinned app
                                Rectangle {
                                    visible: !modelData.pinned && index > 0 && m3Root.m3DockApps[index - 1] && m3Root.m3DockApps[index - 1].pinned
                                    x: m3DockWin.isVert ? 16 : -1
                                    y: m3DockWin.isVert ? -1 : 16
                                    width: m3DockWin.isVert ? 22 : 2
                                    height: m3DockWin.isVert ? 2 : 22
                                    radius: 1
                                    color: m3Root.colPrimary
                                    opacity: 0.45
                                }

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: (!m3DockWin.isVert && m3DockItMa.containsMouse && !dockSlotItem.isDraggingThis) ? -3 : 0
                                    Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                                    width: 46; height: 46; radius: 16
                                    color: dockSlotItem.isDraggingThis
                                           ? m3Root.colPrimaryContainer
                                           : (m3DockItMa.containsMouse
                                              ? m3Root.colLayer2
                                              : (modelData.active ? m3Root.colPrimaryContainer : "transparent"))
                                    border.width: modelData.active ? 1 : 0
                                    border.color: Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, 0.55)
                                    scale: dockSlotItem.isDraggingThis ? 1.12 : (m3DockItMa.containsMouse ? 1.08 : 1.0)
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                    Item {
                                        anchors.centerIn: parent
                                        width: 34; height: 34

                                        Rectangle {
                                            id: dockSqMask
                                            anchors.fill: parent
                                            radius: 11
                                            visible: false
                                            layer.enabled: true
                                        }

                                        Item {
                                            anchors.fill: parent
                                            layer.enabled: true
                                            layer.effect: MultiEffect {
                                                maskEnabled: true
                                                maskSource: dockSqMask
                                            }
                                            Image {
                                                anchors.fill: parent
                                                asynchronous: true; cache: true; smooth: true; mipmap: true
                                                sourceSize: Qt.size(64, 64)
                                                fillMode: Image.PreserveAspectCrop
                                                source: modelData.target ? ("image://winicon/" + encodeURIComponent(modelData.target)) : ""
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: modelData.running
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom; anchors.bottomMargin: 2
                                        width: modelData.active ? 8 : 4; height: 3; radius: 1.5
                                        color: modelData.active ? m3Root.colPrimary : m3Root.colOnLayer1
                                        Behavior on width { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                    }
                                }

                                MouseArea {
                                    id: m3DockItMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: dockSlotItem.isDraggingThis ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton

                                    onEntered: {
                                        if (!m3DockWin.dragActive) {
                                            m3DockWin.hoveredLabel = modelData.name || "App"
                                            const pt = dockSlotItem.mapToItem(m3DockWin.contentItem, dockSlotItem.width * 0.5, dockSlotItem.height * 0.5)
                                            m3DockWin.hoveredCenterX = pt.x
                                            if (modelData.running)
                                                m3Root.scheduleDockPreview(modelData.target || "", modelData.name || "App", m3DockWin.targetX + Math.round(pt.x), m3DockWin.targetY + Math.round(pt.y), false)
                                        }
                                    }
                                    onExited: {
                                        if (m3DockWin.hoveredLabel === (modelData.name || "App"))
                                            m3DockWin.hoveredLabel = ""
                                        m3Root.cancelDockPreviewSoon()
                                    }

                                    onPressed: mouse => {
                                        m3Root.closeDockPreview()
                                        if (mouse.button === Qt.LeftButton) {
                                            const pt = dockSlotItem.mapToItem(m3DockAppsHost, mouse.x, mouse.y)
                                            m3DockWin.dragFromIdx = index
                                            m3DockWin.dragToIdx = index
                                            m3DockWin.dragStartHostAxis = m3DockWin.isVert ? pt.y : pt.x
                                            m3DockWin.dragDeltaAxis = 0
                                            m3DockWin.dragActive = false
                                        }
                                    }
                                    onPositionChanged: mouse => {
                                        if (m3DockWin.dragFromIdx === index && (mouse.buttons & Qt.LeftButton)) {
                                            const pt = dockSlotItem.mapToItem(m3DockAppsHost, mouse.x, mouse.y)
                                            const d = (m3DockWin.isVert ? pt.y : pt.x) - m3DockWin.dragStartHostAxis
                                            if (!m3DockWin.dragActive && Math.abs(d) > 8) {
                                                m3DockWin.dragActive = true
                                                m3DockWin.hoveredLabel = ""
                                            }
                                            if (m3DockWin.dragActive) {
                                                m3DockWin.dragDeltaAxis = d
                                                const cnt = m3DockWin.appCount
                                                m3DockWin.dragToIdx = Math.max(0, Math.min(cnt - 1, Math.round(index + d / m3DockWin.slotW)))
                                            }
                                        }
                                    }
                                    onReleased: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            const snap = {
                                                name: modelData.name || modelData.target || "App",
                                                target: modelData.target || "",
                                                args: modelData.args || "",
                                                pinned: !!modelData.pinned,
                                                running: !!modelData.running,
                                                active: !!modelData.active
                                            }
                                            const pt = dockSlotItem.mapToItem(m3DockWin.contentItem, dockSlotItem.width * 0.5, dockSlotItem.height * 0.5)
                                            const screenX = m3DockWin.targetX + Math.round(pt.x)
                                            const screenY = m3DockWin.targetY + Math.round(pt.y)
                                            Qt.callLater(() => m3Root.openDockMenu(snap, screenX, screenY))
                                            return
                                        }

                                        if (mouse.button === Qt.LeftButton) {
                                            const wasDrag = m3DockWin.dragActive
                                            const fromI = m3DockWin.dragFromIdx
                                            const toI = m3DockWin.dragToIdx
                                            m3DockWin.dragFromIdx = -1
                                            m3DockWin.dragToIdx = -1
                                            m3DockWin.dragDeltaAxis = 0
                                            m3DockWin.dragActive = false

                                            if (wasDrag) {
                                                if (fromI >= 0 && toI >= 0 && fromI !== toI) {
                                                    const appsSnap = (m3Root.m3DockApps || []).slice(0)
                                                    Qt.callLater(() => AppLauncher.reorderDock(appsSnap, fromI, toI))
                                                }
                                            } else {
                                                const tgt = modelData.target || ""; const args = modelData.args || ""
                                                const run = !!modelData.running
                                                Qt.callLater(() => {
                                                    if (run) WindowTracker.activateOrToggle(tgt)
                                                    else AppLauncher.launch(tgt, args)
                                                })
                                            }
                                        }
                                    }
                                    onCanceled: {
                                        if (m3DockWin.dragFromIdx === index) {
                                            m3DockWin.dragFromIdx = -1
                                            m3DockWin.dragToIdx = -1
                                            m3DockWin.dragDeltaAxis = 0
                                            m3DockWin.dragActive = false
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        id: m3DockDiv2
                        width: m3DockWin.isVert ? 44 : 1
                        height: m3DockWin.isVert ? 1 : 44
                        Rectangle {
                            anchors.centerIn: parent
                            width: m3DockWin.isVert ? 26 : 1
                            height: m3DockWin.isVert ? 1 : 26
                            color: m3Root.colLayer0Border
                        }
                    }

                    // M3 Dock Utility Modules (Files / Timer / Clipboard / DropShelf / Search / Media / Trash)
                    Grid {
                        id: m3DockUtilGrid
                        visible: (m3Root.m3DockUtils || []).length > 0
                        columns: m3DockWin.isVert ? 1 : Math.max(1, (m3Root.m3DockUtils || []).length)
                        rows: m3DockWin.isVert ? Math.max(1, (m3Root.m3DockUtils || []).length) : 1
                        spacing: 4
                        Repeater {
                            model: m3Root.m3DockUtils
                            delegate: Rectangle {
                                id: m3UtilSlot
                                required property var modelData
                                width: 42; height: 42; radius: 16
                                color: modelData.active ? m3Root.colPrimaryContainer : (m3UtilMa.containsMouse ? m3Root.colLayer2 : m3Root.colLayer1)
                                border.width: modelData.active ? 1.5 : 0
                                border.color: m3Root.colPrimary
                                scale: m3UtilMa.pressed ? 0.90 : (m3UtilMa.containsMouse ? 1.07 : 1.0)
                                Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                                Image {
                                    visible: !(m3UtilSlot.modelData.kind === "timer" && m3UtilSlot.modelData.badge !== "")
                                    anchors.centerIn: parent
                                    width: 26; height: 26; sourceSize.width: 56; sourceSize.height: 56; smooth: true
                                    source: m3Root.presetDirUrl + "assets/dock-icons/" + m3UtilSlot.modelData.ic + ".png"
                                }
                                Text {
                                    visible: m3UtilSlot.modelData.kind === "timer" && m3UtilSlot.modelData.badge !== ""
                                    anchors.centerIn: parent
                                    text: m3UtilSlot.modelData.badge
                                    font.family: "Consolas"; font.pixelSize: 10; font.weight: Font.Bold
                                    color: m3Root.colPrimary
                                }
                                Rectangle {
                                    visible: m3UtilSlot.modelData.kind === "trash" && m3UtilSlot.modelData.badge !== ""
                                    anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 1
                                    height: 15; width: Math.max(15, m3UtilTrCnt.implicitWidth + 6); radius: 8
                                    color: m3Root.colPrimary
                                    Text { id: m3UtilTrCnt; anchors.centerIn: parent; text: m3UtilSlot.modelData.badge; font.family: "Consolas"; font.pixelSize: 9; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                                }
                                MouseArea {
                                    id: m3UtilMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onEntered: {
                                        m3DockWin.hoveredLabel = m3UtilSlot.modelData.label
                                        const pt = m3UtilSlot.mapToItem(m3DockWin.contentItem, m3UtilSlot.width * 0.5, m3UtilSlot.height * 0.5)
                                        m3DockWin.hoveredCenterX = pt.x
                                    }
                                    onExited: {
                                        if (m3DockWin.hoveredLabel === m3UtilSlot.modelData.label)
                                            m3DockWin.hoveredLabel = ""
                                    }
                                    onClicked: mouse => {
                                        const pt = m3UtilSlot.mapToItem(m3DockWin.contentItem, m3UtilSlot.width * 0.5, m3UtilSlot.height * 0.5)
                                        m3Root.triggerDockUtil(m3UtilSlot.modelData.kind, mouse.button === Qt.RightButton, m3DockWin.targetX + Math.round(pt.x), m3DockWin.targetY + Math.round(pt.y))
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        visible: (m3Root.m3DockUtils || []).length > 0
                        width: m3DockWin.isVert ? 44 : 1
                        height: m3DockWin.isVert ? 1 : 44
                        Rectangle {
                            anchors.centerIn: parent
                            width: m3DockWin.isVert ? 26 : 1
                            height: m3DockWin.isVert ? 1 : 26
                            color: m3Root.colLayer0Border
                        }
                    }

                    // App Drawer Button
                    Rectangle {
                        id: m3DockAppsBtn
                        width: 44; height: 44; radius: 22
                        color: (m3Root.launcherOpen || m3DockAppsMa.containsMouse) ? m3Root.colPrimary : m3Root.colLayer1
                        Text {
                            anchors.fill: parent
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            font.family: m3Root.iconFontName
                            font.pixelSize: 21
                            text: m3Root.hasSymbols ? "apps" : "⊞"
                            color: (m3Root.launcherOpen || m3DockAppsMa.containsMouse) ? m3Root.colOnPrimary : m3Root.colPrimary
                        }
                        MouseArea {
                            id: m3DockAppsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onEntered: { m3DockWin.hoveredLabel = m3Root.tr("All Apps", "Tất cả ứng dụng"); m3DockWin.hoveredCenterX = m3DockPill.x + m3DockPill.width - 32 }
                            onExited: { if (m3DockWin.hoveredLabel === m3Root.tr("All Apps", "Tất cả ứng dụng")) m3DockWin.hoveredLabel = "" }
                            onClicked: Qt.callLater(() => m3Root.toggleLauncher(false))
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 9. Native end4-pC Right Sidebar (Wi-Fi/BT/Widgets + Reliable Esc Focus)
    // =========================================================================
    PanelWindow {
        id: m3SidebarWin
        property real slideK: m3Root.sidebarOpen ? 1.0 : 0.0
        property bool sbQuitConfirmOpen: false
        Behavior on slideK {
            NumberAnimation { duration: 280; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] }
        }

        visible: (m3Root.sidebarOpen || slideK > 0.01) && !m3Root.fullscreenActive
        readonly property int targetW: 438
        readonly property int targetH: Math.max(500, m3Root.sh - 56)
        readonly property int targetX: m3Root.barPopupX(targetW, "right")
        readonly property int targetY: m3Root.barEdge === "bottom" ? 8 : (m3Root.barVertical ? Math.round((m3Root.sh - targetH) * 0.5) : (m3Root.barThickness + 6))

        function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }
        function fmtSpeed(bps) {
            const b = Math.max(0, Number(bps) || 0)
            if (b >= 1048576) return (b / 1048576).toFixed(1) + " MB/s"
            return Math.round(b / 1024) + " KB/s"
        }

        x: targetX; y: targetY; width: targetW; height: targetH
        blurBehind: false
        color: "transparent"

        Timer {
            id: sbFocusTimer
            interval: 45
            repeat: false
            onTriggered: {
                if (m3Root.sidebarOpen) {
                    m3SidebarWin.focusActivate()
                    sbCard.forceActiveFocus()
                    sbFocusRetryTimer.restart()
                }
            }
        }
        Timer {
            id: sbFocusRetryTimer
            interval: 120
            repeat: false
            onTriggered: {
                if (m3Root.sidebarOpen && m3Root.wifiPwSsid === "" && !sbCard.activeFocus) {
                    m3SidebarWin.focusActivate()
                    sbCard.forceActiveFocus()
                }
            }
        }

        Component.onCompleted: syncGeo()
        onTargetXChanged: syncGeo()
        onTargetYChanged: syncGeo()
        onTargetWChanged: syncGeo()
        onTargetHChanged: syncGeo()
        onVisibleChanged: {
            SystemControl.setNetSpeedActive(visible)
            if (visible) {
                syncGeo()
                focusActivate()
                sbCard.forceActiveFocus()
                sbFocusTimer.restart()
            } else {
                sbFocusTimer.stop()
                sbFocusRetryTimer.stop()
                m3SidebarWin.sbQuitConfirmOpen = false
                if (!m3Root.sidebarOpen)
                    m3Root.sidebarSubView = ""
                m3Root.wifiPwSsid = ""
                m3Root.wifiPwVisible = false
                wifiPwInput.text = ""
            }
        }
        onWindowDeactivated: {
            if (m3Root.sidebarOpen) {
                m3Root.sidebarClosedSubView = m3Root.sidebarSubView
                m3Root.sidebarClosedAt = Date.now()
                m3Root.sidebarOpen = false
            }
        }

        Rectangle {
            id: sbCard
            focus: true
            x: Math.round((1.0 - m3SidebarWin.slideK) * (m3SidebarWin.targetW + 16) * (m3Root.barEdge === "left" ? -1 : 1))
            y: 0
            width: parent.width; height: parent.height
            radius: 26
            color: m3Root.colLayer1
            border.width: 1; border.color: m3Root.colLayer0Border
            clip: true

            Keys.onEscapePressed: {
                if (m3SidebarWin.sbQuitConfirmOpen) {
                    m3SidebarWin.sbQuitConfirmOpen = false
                } else if (m3Root.wifiPwSsid !== "") {
                    m3Root.wifiPwSsid = ""
                    wifiPwInput.text = ""
                } else if (m3Root.sidebarSubView !== "") {
                    m3Root.sidebarSubView = ""
                } else {
                    m3Root.sidebarClosedAt = Date.now()
                    m3Root.sidebarOpen = false
                }
            }

            // ---- MAIN SIDEBAR VIEW ----
            Column {
                visible: m3Root.sidebarSubView === ""
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                        Rectangle {
                            width: 32; height: 32; radius: 16; color: m3Root.colPrimaryContainer
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "bolt" : "⚡"; color: m3Root.colPrimary }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; spacing: -1
                            Text { text: m3Root.tr("Control Center", "Trung tâm điều khiển"); font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            Text {
                                text: m3Root.tr("Up ", "Bật ") + (WindowTracker.uptimeText || "0m") + " • ↓ " + m3SidebarWin.fmtSpeed(SystemControl.downloadBps) + " ↑ " + m3SidebarWin.fmtSpeed(SystemControl.uploadBps)
                                font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        Repeater {
                            model: [
                                { act: "wallpaper", ic: "wallpaper", fb: "🖼" },
                                { act: "widgets", ic: "widgets", fb: "⊞" },
                                { act: "settings", ic: "settings", fb: "⚙" },
                                { act: "quit", ic: "power_settings_new", fb: "⏻" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: 32; height: 32; radius: 16
                                color: (modelData.act === "quit" && m3SidebarWin.sbQuitConfirmOpen)
                                       ? "#93000A"
                                       : (sbHdrMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                                Text {
                                    anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 16
                                    text: m3Root.hasSymbols ? modelData.ic : modelData.fb
                                    color: (modelData.act === "quit" && m3SidebarWin.sbQuitConfirmOpen)
                                           ? "#FFDAD6"
                                           : (modelData.act === "quit" ? "#FFB4AB" : m3Root.colOnLayer0)
                                }
                                MouseArea {
                                    id: sbHdrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const act = modelData.act
                                        Qt.callLater(() => {
                                            if (act === "wallpaper") { m3Root.toggleWallpaperPicker() }
                                            else if (act === "widgets") m3Root.sidebarSubView = "widgets"
                                            else if (act === "quit") m3SidebarWin.sbQuitConfirmOpen = !m3SidebarWin.sbQuitConfirmOpen
                                            else if (act === "settings") {
                                                m3Root.sidebarClosedAt = Date.now()
                                                m3Root.sidebarOpen = false
                                                m3Root.toggleSettingsModal()
                                            }
                                        })
                                    }
                                }
                            }
                        }
                    }
                }

                // 3x2 Quick Toggles
                Grid {
                    width: parent.width; columns: 2; columnSpacing: 8; rowSpacing: 8

                    Rectangle {
                        width: (sbCard.width - 40) * 0.5; height: 54; radius: 27
                        color: SystemControl.wifiEnabled ? m3Root.colPrimary : m3Root.colLayer2
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                            Rectangle {
                                width: 32; height: 32; radius: 16; anchors.verticalCenter: parent.verticalCenter
                                color: SystemControl.wifiEnabled ? Qt.rgba(0, 0, 0, 0.14) : m3Root.colLayer0
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? (SystemControl.wifiEnabled ? "wifi" : "wifi_off") : "📶"; color: SystemControl.wifiEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.toggleWifi()) }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter; width: parent.width - 68; spacing: 0
                                Text { width: parent.width; elide: Text.ElideRight; text: "Wi-Fi"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: SystemControl.wifiEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                Text { width: parent.width; elide: Text.ElideRight; text: SystemControl.wifiStatusText !== "" ? SystemControl.wifiStatusText : (SystemControl.wifiEnabled ? m3Root.tr("Select network...", "Chọn mạng...") : m3Root.tr("Off", "Đã tắt")); font.family: "Segoe UI"; font.pixelSize: 10; color: SystemControl.wifiEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer1; opacity: 0.8 }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "chevron_right" : "›"; color: SystemControl.wifiEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer1 }
                        }
                        MouseArea {
                            anchors.left: parent.left; anchors.leftMargin: 44; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => { m3Root.sidebarSubView = "wifi"; SystemControl.refreshWifi() })
                        }
                    }

                    Rectangle {
                        width: (sbCard.width - 40) * 0.5; height: 54; radius: 27
                        color: SystemControl.bluetoothEnabled ? m3Root.colPrimary : m3Root.colLayer2
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                            Rectangle {
                                width: 32; height: 32; radius: 16; anchors.verticalCenter: parent.verticalCenter
                                color: SystemControl.bluetoothEnabled ? Qt.rgba(0, 0, 0, 0.14) : m3Root.colLayer0
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "bluetooth" : "ᛒ"; color: SystemControl.bluetoothEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.toggleBluetooth()) }
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter; width: parent.width - 68; spacing: 0
                                Text { width: parent.width; elide: Text.ElideRight; text: "Bluetooth"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: SystemControl.bluetoothEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                Text { width: parent.width; elide: Text.ElideRight; text: SystemControl.bluetoothEnabled ? (SystemControl.bluetoothDevices.length + m3Root.tr(" devices", " thiết bị")) : m3Root.tr("Off", "Đã tắt"); font.family: "Segoe UI"; font.pixelSize: 10; color: SystemControl.bluetoothEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer1; opacity: 0.8 }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "chevron_right" : "›"; color: SystemControl.bluetoothEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer1 }
                        }
                        MouseArea {
                            anchors.left: parent.left; anchors.leftMargin: 44; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => { m3Root.sidebarSubView = "bt"; SystemControl.refreshBluetooth() })
                        }
                    }

                    Repeater {
                        model: [
                            { id: "game",    title: GameModeService.autoDetect ? m3Root.tr("Game: ON", "Game: BẬT") : m3Root.tr("Game Mode", "Chế độ Game"), sub: GameModeService.autoDetect ? m3Root.tr("Auto-detect", "Tự phát hiện") : m3Root.tr("Standby", "Chờ"), active: GameModeService.autoDetect, ic: "sports_esports", fb: "🎮" },
                            { id: "awake",   title: m3Root.tr("Keep Awake", "Giữ màn hình"), sub: SystemControl.keepAwake ? m3Root.tr("Always On", "Luôn sáng") : m3Root.tr("Normal", "Bình thường"), active: SystemControl.keepAwake, ic: "coffee", fb: "☕" },
                            { id: "theme",   title: m3Root.tr("Dark Mode", "Chế độ tối"), sub: SystemControl.darkMode ? m3Root.tr("Dark", "Tối") : m3Root.tr("Light", "Sáng"), active: SystemControl.darkMode, ic: "dark_mode", fb: "☾" },
                            { id: "display", title: m3Root.tr("Display", "Hiển thị"), sub: SystemControl.monitors.length + m3Root.tr(" displays ›", " màn hình ›"), active: false, ic: "desktop_windows", fb: "🖥" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: (sbCard.width - 40) * 0.5; height: 54; radius: 27
                            color: modelData.active ? m3Root.colPrimary : m3Root.colLayer2
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 10
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 20; text: m3Root.hasSymbols ? modelData.ic : modelData.fb; color: modelData.active ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter; width: parent.width - 36; spacing: 0
                                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.title; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: modelData.active ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.sub; font.family: "Segoe UI"; font.pixelSize: 10; color: modelData.active ? m3Root.colOnPrimary : m3Root.colOnLayer1; opacity: 0.8 }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const tid = modelData.id
                                    Qt.callLater(() => {
                                        if (tid === "game") GameModeService.autoDetect = !GameModeService.autoDetect
                                        else if (tid === "awake") SystemControl.toggleKeepAwake()
                                        else if (tid === "theme") SystemControl.toggleDarkMode()
                                        else if (tid === "display") m3Root.sidebarSubView = "display"
                                    })
                                }
                            }
                        }
                    }
                }

                // Speaker + Mic + Multi-Monitor Brightness Sliders
                Rectangle {
                    id: sbSlidersCard
                    readonly property int rowCount: 1 + (AudioService.micSupported ? 1 : 0) + (SystemControl.brightnessSupported ? 1 : 0)
                    readonly property var activeMon: {
                        const mons = SystemControl.monitors || []
                        return (m3Root.selMonIdx >= 0 && m3Root.selMonIdx < mons.length) ? mons[m3Root.selMonIdx] : null
                    }
                    readonly property int activeBri: activeMon ? Number(activeMon.brightness || 0) : SystemControl.brightness
                    width: parent.width
                    height: 24 + rowCount * 34 + Math.max(0, rowCount - 1) * 8
                    radius: 22; color: m3Root.colLayer2

                    Column {
                        anchors.fill: parent; anchors.margins: 12; spacing: 8

                        // Speaker row + Mixer button
                        Row {
                            width: parent.width; height: 34; spacing: 8
                            Rectangle {
                                width: parent.width - 42; height: 34; radius: 17; color: m3Root.colLayer0
                                Rectangle { height: parent.height; radius: 17; width: Math.max(34, parent.width * ((AudioService.masterMuted ? 0 : AudioService.masterVolume) / 100.0)); color: AudioService.masterMuted ? "#93000A" : m3Root.colPrimary }
                                Row {
                                    anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                    Text {
                                        font.family: m3Root.iconFontName; font.pixelSize: 17
                                        text: m3Root.hasSymbols ? (AudioService.masterMuted ? "volume_off" : "volume_up") : "🔊"
                                        color: AudioService.masterMuted ? "#FFDAD6" : (AudioService.masterVolume > 18 ? m3Root.colOnPrimary : m3Root.colOnLayer0)
                                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => AudioService.toggleMasterMute()) }
                                    }
                                    Text { text: AudioService.masterMuted ? m3Root.tr("Muted", "Đã tắt tiếng") : (m3Root.tr("Speaker ", "Loa ") + AudioService.masterVolume + "%"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: AudioService.masterMuted ? "#FFDAD6" : (AudioService.masterVolume > 28 ? m3Root.colOnPrimary : m3Root.colOnLayer0) }
                                }
                                MouseArea {
                                    anchors.left: parent.left; anchors.leftMargin: 36; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    preventStealing: true; cursorShape: Qt.PointingHandCursor
                                    property double lastCommitMs: 0
                                    function applyVol(mx, forceCommit) {
                                        const pct = Math.round(Math.max(0, Math.min(1, (mx + 36) / Math.max(1, parent.width))) * 100)
                                        const now = Date.now()
                                        if (forceCommit || (now - lastCommitMs) >= 24) {
                                            lastCommitMs = now
                                            AudioService.setMasterVolume(pct)
                                        }
                                    }
                                    onPressed: mouse => applyVol(mouse.x, true)
                                    onPositionChanged: mouse => { if (pressed) applyVol(mouse.x, false) }
                                    onReleased: mouse => applyVol(mouse.x, true)
                                }
                            }
                            Rectangle {
                                width: 34; height: 34; radius: 17; color: m3Root.colLayer0
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "tune" : "🎚"; color: m3Root.colPrimary }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => {
                                        AudioService.refreshOutputDevices()
                                        AudioService.refreshSessions()
                                        m3Root.sidebarSubView = "audio"
                                    })
                                }
                            }
                        }

                        // Mic row
                        Item {
                            visible: AudioService.micSupported
                            width: parent.width; height: 34
                            Rectangle {
                                anchors.fill: parent; radius: 17; color: m3Root.colLayer0
                                Rectangle { height: parent.height; radius: 17; width: Math.max(34, parent.width * ((AudioService.micMuted ? 0 : AudioService.micVolume) / 100.0)); color: AudioService.micMuted ? "#93000A" : m3Root.colTertiary }
                                Row {
                                    anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                    Text {
                                        font.family: m3Root.iconFontName; font.pixelSize: 17
                                        text: m3Root.hasSymbols ? (AudioService.micMuted ? "mic_off" : "mic") : "🎙"
                                        color: AudioService.micMuted ? "#FFDAD6" : (AudioService.micVolume > 18 ? m3Root.colOnPrimary : m3Root.colOnLayer0)
                                        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => AudioService.toggleMicMute()) }
                                    }
                                    Text { text: AudioService.micMuted ? m3Root.tr("Mic Muted", "Mic đã tắt") : ("Mic " + AudioService.micVolume + "%"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: AudioService.micMuted ? "#FFDAD6" : (AudioService.micVolume > 28 ? m3Root.colOnPrimary : m3Root.colOnLayer0) }
                                }
                                MouseArea {
                                    anchors.left: parent.left; anchors.leftMargin: 36; anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    preventStealing: true; cursorShape: Qt.PointingHandCursor
                                    property double lastCommitMs: 0
                                    function applyMic(mx, forceCommit) {
                                        const pct = Math.round(Math.max(0, Math.min(1, (mx + 36) / Math.max(1, parent.width))) * 100)
                                        const now = Date.now()
                                        if (forceCommit || (now - lastCommitMs) >= 24) {
                                            lastCommitMs = now
                                            AudioService.setMicVolume(pct)
                                        }
                                    }
                                    onPressed: mouse => applyMic(mouse.x, true)
                                    onPositionChanged: mouse => { if (pressed) applyMic(mouse.x, false) }
                                    onReleased: mouse => applyMic(mouse.x, true)
                                }
                            }
                        }

                        // Brightness row (+ M1/M2 monitor chips)
                        Row {
                            visible: SystemControl.brightnessSupported
                            width: parent.width; height: 34; spacing: 6
                            Rectangle {
                                width: parent.width - ((SystemControl.monitors || []).length > 1 ? ((SystemControl.monitors || []).length * 36 + 6) : 0)
                                height: 34; radius: 17; color: m3Root.colLayer0
                                Rectangle { height: parent.height; radius: 17; width: Math.max(34, parent.width * (sbSlidersCard.activeBri / 100.0)); color: m3Root.colSecondary }
                                Row {
                                    anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                                    Text { font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "brightness_6" : "☀"; color: sbSlidersCard.activeBri > 18 ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                    Text { text: m3Root.tr("Brightness ", "Độ sáng ") + sbSlidersCard.activeBri + "%"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: sbSlidersCard.activeBri > 28 ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    function applyBri(mx) {
                                        const pct = Math.round(Math.max(0, Math.min(1, mx / Math.max(1, width))) * 100)
                                        const mon = sbSlidersCard.activeMon
                                        if (mon) Qt.callLater(() => SystemControl.setMonitorBrightness(mon.index, pct))
                                        else Qt.callLater(() => SystemControl.setBrightness(pct))
                                    }
                                    onPressed: mouse => applyBri(mouse.x)
                                    onPositionChanged: mouse => { if (pressed) applyBri(mouse.x) }
                                }
                            }
                            Row {
                                visible: (SystemControl.monitors || []).length > 1
                                spacing: 4
                                Repeater {
                                    model: SystemControl.monitors || []
                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        width: 32; height: 34; radius: 14
                                        color: m3Root.selMonIdx === index ? m3Root.colPrimary : m3Root.colLayer0
                                        Text { anchors.centerIn: parent; text: "M" + (index + 1); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.selMonIdx === index ? m3Root.colOnPrimary : m3Root.colOnLayer1 }
                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.selMonIdx = index }
                                    }
                                }
                            }
                        }
                    }
                }

                // Prominent Desktop Widgets Button + Quick Preset Switcher
                Row {
                    width: parent.width; height: 34; spacing: 6
                    Rectangle {
                        width: 116; height: 34; radius: 17
                        color: sbWidgetsBtnMa.containsMouse ? m3Root.colSecondary : m3Root.colSecondaryContainer
                        Row {
                            anchors.centerIn: parent; spacing: 5
                            Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "widgets" : "⊞"; color: sbWidgetsBtnMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Widget"; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: sbWidgetsBtnMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                        }
                        MouseArea { id: sbWidgetsBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.sidebarSubView = "widgets" }
                    }
                    Repeater {
                        model: ThemeStore.presets
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isCur: ThemeStore.activePreset === modelData.id
                            readonly property bool isInst: !!modelData.installed
                            width: (sbCard.width - 32 - 122 - Math.max(0, ThemeStore.presets.length - 1) * 6) / Math.max(1, ThemeStore.presets.length)
                            height: 34; radius: 17
                            color: isCur ? m3Root.colPrimary : m3Root.colLayer2
                            Text {
                                anchors.centerIn: parent; width: parent.width - 10; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                text: modelData.id === "pjsk" ? "PJSK" : (modelData.id === "material-you" ? "Material You" : (modelData.name || modelData.id))
                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                color: isCur ? m3Root.colOnPrimary : m3Root.colOnLayer0
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const pid = modelData.id; const inst = isInst
                                    Qt.callLater(() => {
                                        m3Root.sidebarClosedAt = Date.now()
                                        m3Root.sidebarOpen = false
                                        if (inst && m3Root.themeHub) {
                                            m3Root.themeHub.requestPresetSwitch(pid)
                                        } else {
                                            m3Root.togglePresetStore()
                                        }
                                    })
                                }
                            }
                        }
                    }
                }

                // Bottom Tabbed Group: Notifications | Calendar | Todo | Pomodoro
                Rectangle {
                    width: parent.width
                    height: Math.max(130, sbCard.height - 294 - sbSlidersCard.height)
                    radius: 22; color: m3Root.colLayer2; clip: true
                    Column {
                        anchors.fill: parent; anchors.margins: 12; spacing: 8

                        // Tab Bar
                        Row {
                            width: parent.width; height: 28; spacing: 4
                            Repeater {
                                model: [
                                    { id: "notifs", lbl: m3Root.tr("Notifs (", "Thông báo (") + NotificationService.notifications.length + ")" },
                                    { id: "calendar", lbl: m3Root.tr("Calendar", "Lịch") },
                                    { id: "todo", lbl: m3Root.tr("Todo", "Việc làm") },
                                    { id: "pomo", lbl: m3Root.pomoRunning ? m3Root.fmtPomo(m3Root.pomoSeconds) : m3Root.tr("Focus", "Tập trung") }
                                ]
                                delegate: Rectangle {
                                    required property var modelData
                                    readonly property bool sel: m3Root.sbBottomTab === modelData.id
                                    width: (parent.width - 12) / 4; height: 28; radius: 14
                                    color: sel ? m3Root.colPrimary : m3Root.colLayer1
                                    Text { anchors.centerIn: parent; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: modelData.lbl; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: sel ? m3Root.colOnPrimary : m3Root.colOnLayer1 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.sbBottomTab = modelData.id }
                                }
                            }
                        }

                        // TAB 1: Notifications
                        Item {
                            visible: m3Root.sbBottomTab === "notifs"
                            width: parent.width; height: parent.height - 36
                            Rectangle {
                                visible: NotificationService.notifications.length > 0; z: 2
                                anchors.right: parent.right; anchors.top: parent.top
                                width: 68; height: 22; radius: 11; color: m3Root.colLayer0
                                Text { anchors.centerIn: parent; text: m3Root.tr("Clear all", "Xóa hết"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: m3Root.colPrimary }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => NotificationService.clearAll()) }
                            }
                            Text { visible: NotificationService.notifications.length === 0; anchors.centerIn: parent; text: m3Root.tr("No new notifications", "Không có thông báo mới"); font.family: "Segoe UI"; font.pixelSize: 13; color: m3Root.colOnLayer1 }
                            ListView {
                                visible: NotificationService.notifications.length > 0
                                anchors.fill: parent; spacing: 6; clip: true
                                model: NotificationService.notifications
                                delegate: Rectangle {
                                    required property var modelData
                                    width: ListView.view.width; height: 52; radius: 14; color: m3Root.colLayer1
                                    Column {
                                        anchors.fill: parent; anchors.margins: 10; spacing: 2
                                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.title || modelData.appName || m3Root.tr("Notification", "Thông báo"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                        Text { width: parent.width; elide: Text.ElideRight; text: modelData.body || ""; font.family: "Segoe UI"; font.pixelSize: 11; color: m3Root.colOnLayer1 }
                                    }
                                }
                            }
                        }

                        // TAB 2: Mini Calendar
                        Column {
                            visible: m3Root.sbBottomTab === "calendar"
                            width: parent.width; height: parent.height - 36; spacing: 4
                            Item {
                                width: parent.width; height: 24
                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: m3Root.viMonthYear(m3Root.calYear, m3Root.calMonth); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                Row {
                                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                                    Rectangle { width: 22; height: 22; radius: 11; color: m3Root.colLayer1; Text { anchors.centerIn: parent; text: "‹"; color: m3Root.colOnLayer0; font.weight: Font.Bold } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (m3Root.calMonth === 0) { m3Root.calMonth = 11; m3Root.calYear -= 1 } else m3Root.calMonth -= 1 } } }
                                    Rectangle { width: 22; height: 22; radius: 11; color: m3Root.colLayer1; Text { anchors.centerIn: parent; text: "›"; color: m3Root.colOnLayer0; font.weight: Font.Bold } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (m3Root.calMonth === 11) { m3Root.calMonth = 0; m3Root.calYear += 1 } else m3Root.calMonth += 1 } } }
                                }
                            }
                            Grid {
                                width: parent.width; columns: 7; rowSpacing: 2; columnSpacing: 2
                                Repeater {
                                    model: m3Root.isVi ? ["T2", "T3", "T4", "T5", "T6", "T7", "CN"] : ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                                    delegate: Text { required property string modelData; width: (parent.width - 12) / 7; horizontalAlignment: Text.AlignHCenter; text: modelData; font.family: "Segoe UI"; font.pixelSize: 9; font.weight: Font.Bold; color: m3Root.colPrimary }
                                }
                                Repeater {
                                    model: m3Root.calendarCells
                                    delegate: Rectangle {
                                        required property var modelData
                                        width: (parent.width - 12) / 7; height: 22; radius: 11
                                        color: modelData.isToday ? m3Root.colPrimary : "transparent"
                                        Text { anchors.centerIn: parent; text: String(modelData.day); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: modelData.isToday ? Font.Bold : Font.Normal; color: modelData.isToday ? m3Root.colOnPrimary : m3Root.colOnLayer0; opacity: modelData.curMonth ? 1.0 : 0.35 }
                                    }
                                }
                            }
                        }

                        // TAB 3: Persistent Todo
                        Column {
                            visible: m3Root.sbBottomTab === "todo"
                            width: parent.width; height: parent.height - 36; spacing: 8
                            Row {
                                width: parent.width; height: 32; spacing: 6
                                Rectangle {
                                    width: parent.width - 62; height: 32; radius: 16; color: m3Root.colLayer0; border.width: 1; border.color: m3Root.colLayer0Border
                                    TextInput {
                                        id: sbTodoInput
                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; verticalAlignment: TextInput.AlignVCenter
                                        font.family: "Segoe UI"; font.pixelSize: 12; color: m3Root.colOnLayer0
                                        Keys.onReturnPressed: { if (text.trim() !== "") { m3Root.addTodo(text); text = "" } }
                                        Text { visible: parent.text === ""; text: m3Root.tr("Add a task...", "Thêm việc cần làm..."); font.family: "Segoe UI"; font.pixelSize: 12; color: m3Root.colOnLayer1; opacity: 0.6 }
                                    }
                                }
                                Rectangle {
                                    width: 56; height: 32; radius: 16; color: m3Root.colPrimary
                                    Text { anchors.centerIn: parent; text: m3Root.tr("Add", "Thêm"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (sbTodoInput.text.trim() !== "") { m3Root.addTodo(sbTodoInput.text); sbTodoInput.text = "" } } }
                                }
                            }
                            ListView {
                                width: parent.width; height: parent.height - 40; spacing: 6; clip: true
                                model: m3Root.m3Todos
                                delegate: Rectangle {
                                    required property var modelData
                                    required property int index
                                    width: ListView.view.width; height: 36; radius: 14; color: m3Root.colLayer1
                                    Row {
                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 8; spacing: 8
                                        Rectangle {
                                            width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter
                                            color: modelData.done ? m3Root.colPrimary : "transparent"; border.width: 2; border.color: m3Root.colPrimary
                                            Text { visible: !!modelData.done; anchors.centerIn: parent; text: "✓"; font.pixelSize: 10; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.toggleTodo(index) }
                                        }
                                        Text {
                                            width: parent.width - 54; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight
                                            text: modelData.text || ""; font.family: "Segoe UI"; font.pixelSize: 12; font.strikeout: !!modelData.done
                                            color: m3Root.colOnLayer0; opacity: modelData.done ? 0.5 : 1.0
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter; text: "✕"; font.pixelSize: 12; color: "#FFB4AB"
                                            MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.removeTodo(index) }
                                        }
                                    }
                                }
                            }
                        }

                        // TAB 4: Pomodoro Focus Timer
                        Column {
                            visible: m3Root.sbBottomTab === "pomo"
                            width: parent.width; height: parent.height - 36; spacing: 10
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter; spacing: 6
                                Rectangle {
                                    width: 96; height: 26; radius: 13; color: !m3Root.pomoBreak ? m3Root.colPrimaryContainer : m3Root.colLayer1
                                    Text { anchors.centerIn: parent; text: m3Root.tr("25m Focus", "Tập trung 25p"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: !m3Root.pomoBreak ? m3Root.colPrimary : m3Root.colOnLayer1 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { m3Root.pomoRunning = false; m3Root.pomoBreak = false; m3Root.pomoSeconds = 25 * 60 } }
                                }
                                Rectangle {
                                    width: 84; height: 26; radius: 13; color: m3Root.pomoBreak ? m3Root.colPrimaryContainer : m3Root.colLayer1
                                    Text { anchors.centerIn: parent; text: m3Root.tr("5m Break", "Nghỉ 5p"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.pomoBreak ? m3Root.colPrimary : m3Root.colOnLayer1 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { m3Root.pomoRunning = false; m3Root.pomoBreak = true; m3Root.pomoSeconds = 5 * 60 } }
                                }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: m3Root.fmtPomo(m3Root.pomoSeconds)
                                font.family: "Segoe UI"; font.pixelSize: 38; font.weight: Font.Black; color: m3Root.colPrimary
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter; spacing: 10
                                Rectangle {
                                    width: 104; height: 34; radius: 17; color: m3Root.colPrimary
                                    Text { anchors.centerIn: parent; text: m3Root.pomoRunning ? m3Root.tr("Pause", "Tạm dừng") : m3Root.tr("Start", "Bắt đầu"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.pomoRunning = !m3Root.pomoRunning }
                                }
                                Rectangle {
                                    width: 82; height: 34; radius: 17; color: m3Root.colLayer1
                                    Text { anchors.centerIn: parent; text: m3Root.tr("Reset", "Đặt lại"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { m3Root.pomoRunning = false; m3Root.pomoSeconds = m3Root.pomoBreak ? 5 * 60 : 25 * 60 } }
                                }
                            }
                        }
                    }
                }
            }

            // ---- SUB-VIEW: WI-FI NETWORKS & PASSWORD ----
            Column {
                visible: m3Root.sidebarSubView === "wifi"
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "arrow_back" : "←"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { m3Root.sidebarSubView = ""; m3Root.wifiPwSsid = ""; sbCard.forceActiveFocus() }) }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: m3Root.tr("Wi-Fi Networks", "Mạng Wi-Fi"); font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            Text { text: SystemControl.wifiScanning ? m3Root.tr("Scanning...", "Đang quét...") : (SystemControl.wifiStatusText || m3Root.tr("Ready", "Sẵn sàng")); font.family: "Segoe UI"; font.pixelSize: 11; color: m3Root.colPrimary }
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "refresh" : "↻"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.refreshWifi()) }
                        }
                        Rectangle {
                            width: 58; height: 34; radius: 17; color: SystemControl.wifiEnabled ? m3Root.colPrimary : m3Root.colLayer2
                            Text { anchors.centerIn: parent; text: SystemControl.wifiEnabled ? m3Root.tr("ON", "BẬT") : m3Root.tr("OFF", "TẮT"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: SystemControl.wifiEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.toggleWifi()) }
                        }
                    }
                }

                Rectangle {
                    visible: m3Root.wifiPwSsid !== ""
                    width: parent.width; height: 112; radius: 18
                    color: m3Root.colLayer2; border.width: 1; border.color: m3Root.colPrimary

                    Column {
                        anchors.fill: parent; anchors.margins: 12; spacing: 8
                        Text { width: parent.width; elide: Text.ElideRight; text: m3Root.tr("Enter password for \"", "Nhập mật khẩu cho \"") + m3Root.wifiPwSsid + "\""; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                        Row {
                            width: parent.width; height: 34; spacing: 8
                            Rectangle {
                                width: parent.width - 134; height: 34; radius: 12; color: m3Root.colLayer0; border.width: 1; border.color: m3Root.colLayer0Border
                                TextInput {
                                    id: wifiPwInput
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 36; verticalAlignment: TextInput.AlignVCenter
                                    font.family: "Segoe UI"; font.pixelSize: 13; color: m3Root.colOnLayer0
                                    echoMode: m3Root.wifiPwVisible ? TextInput.Normal : TextInput.Password
                                    Keys.onEscapePressed: { m3Root.wifiPwSsid = ""; text = ""; sbCard.forceActiveFocus() }
                                    Keys.onReturnPressed: {
                                        const s = m3Root.wifiPwSsid; const pw = wifiPwInput.text
                                        if (pw !== "") { m3Root.wifiPwSsid = ""; wifiPwInput.text = ""; Qt.callLater(() => SystemControl.connectWifiWithPassword(s, pw)) }
                                    }
                                }
                                Rectangle {
                                    anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
                                    width: 28; height: 26; radius: 10; color: "transparent"
                                    Text {
                                        anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 17
                                        text: m3Root.hasSymbols ? (m3Root.wifiPwVisible ? "visibility" : "visibility_off") : (m3Root.wifiPwVisible ? "👁" : "••")
                                        color: m3Root.wifiPwVisible ? m3Root.colPrimary : m3Root.colOnLayer1
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { m3Root.wifiPwVisible = !m3Root.wifiPwVisible } }
                                }
                            }
                            Rectangle {
                                width: 78; height: 34; radius: 12; color: m3Root.colPrimary
                                Text { anchors.centerIn: parent; text: m3Root.tr("Connect", "Kết nối"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const s = m3Root.wifiPwSsid; const pw = wifiPwInput.text
                                        if (pw !== "") { m3Root.wifiPwSsid = ""; wifiPwInput.text = ""; Qt.callLater(() => SystemControl.connectWifiWithPassword(s, pw)) }
                                    }
                                }
                            }
                            Rectangle {
                                width: 40; height: 34; radius: 12; color: m3Root.colLayer0
                                Text { anchors.centerIn: parent; text: "×"; font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { m3Root.wifiPwSsid = ""; wifiPwInput.text = ""; sbCard.forceActiveFocus() } }
                            }
                        }
                    }
                }

                ListView {
                    width: parent.width; height: parent.height - (m3Root.wifiPwSsid !== "" ? 172 : 48)
                    spacing: 6; clip: true; model: SystemControl.wifiNetworks
                    Text { visible: SystemControl.wifiNetworks.length === 0; anchors.centerIn: parent; text: SystemControl.wifiScanning ? m3Root.tr("Scanning nearby networks...", "Đang quét mạng xung quanh...") : m3Root.tr("No networks found", "Không tìm thấy mạng nào"); font.family: "Segoe UI"; font.pixelSize: 13; color: m3Root.colOnLayer1 }
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isConnecting: SystemControl.wifiConnectingSsid !== "" && (SystemControl.wifiConnectingSsid === modelData.ssid || SystemControl.wifiConnectingSsid === modelData.profile)
                        readonly property bool isKnown: !!(modelData.profile && modelData.profile !== "") || !modelData.secured
                        width: ListView.view.width; height: 50; radius: 16
                        color: modelData.connected ? m3Root.colPrimaryContainer : (isConnecting ? m3Root.colSecondaryContainer : m3Root.colLayer2)
                        border.width: modelData.connected ? 1 : 0; border.color: m3Root.colPrimary

                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 10
                            Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 19; text: m3Root.hasSymbols ? "wifi" : "📶"; color: modelData.connected ? m3Root.colPrimary : m3Root.colOnLayer0 }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter; width: parent.width - (isKnown ? 112 : 56); spacing: 1
                                Text { width: parent.width; elide: Text.ElideRight; text: modelData.ssid || m3Root.tr("Hidden Network", "Mạng ẩn"); font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                Text { width: parent.width; elide: Text.ElideRight; text: (modelData.connected ? m3Root.tr("Connected · ", "Đã kết nối · ") : (isConnecting ? m3Root.tr("Connecting... · ", "Đang kết nối... · ") : "")) + (modelData.signal || 0) + "%" + (modelData.secured ? m3Root.tr(" · Secured", " · Bảo mật") : m3Root.tr(" · Open", " · Mở")); font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1 }
                            }
                            Text { visible: !!modelData.secured; anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "lock" : "🔒"; color: m3Root.colOnLayer1 }
                            Rectangle {
                                visible: !!(modelData.profile && modelData.profile !== ""); anchors.verticalCenter: parent.verticalCenter; width: 52; height: 26; radius: 13; color: m3Root.colLayer0
                                Text { anchors.centerIn: parent; text: m3Root.tr("Forget", "Quên"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: "#FFB4AB" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { const prof = modelData.profile; Qt.callLater(() => SystemControl.forgetWifi(prof)) } }
                            }
                        }
                        MouseArea {
                            anchors.left: parent.left; anchors.right: parent.right; anchors.rightMargin: (modelData.profile && modelData.profile !== "") ? 64 : 0
                            anchors.top: parent.top; anchors.bottom: parent.bottom; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const ssid = modelData.ssid || ""; const prof = modelData.profile || ""
                                const sec = !!modelData.secured; const conn = !!modelData.connected
                                if (conn) return
                                if (!sec || prof !== "") { Qt.callLater(() => SystemControl.connectWifi(prof !== "" ? prof : ssid)) }
                                else { m3Root.wifiPwSsid = ssid; m3Root.wifiPwVisible = false; wifiPwInput.text = ""; wifiPwInput.forceActiveFocus() }
                            }
                        }
                    }
                }
            }

            // ---- SUB-VIEW: BLUETOOTH DEVICES ----
            Column {
                visible: m3Root.sidebarSubView === "bt"
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "arrow_back" : "←"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { m3Root.sidebarSubView = ""; sbCard.forceActiveFocus() }) }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: "Bluetooth"; font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            Text { text: SystemControl.btScanning ? m3Root.tr("Scanning...", "Đang quét...") : (SystemControl.bluetoothDevices.length + m3Root.tr(" paired devices", " thiết bị đã ghép đôi")); font.family: "Segoe UI"; font.pixelSize: 11; color: m3Root.colPrimary }
                        }
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "add" : "+"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.openAddDeviceDialog()) }
                        }
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "refresh" : "↻"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.scanBluetooth()) }
                        }
                        Rectangle {
                            width: 58; height: 34; radius: 17; color: SystemControl.bluetoothEnabled ? m3Root.colPrimary : m3Root.colLayer2
                            Text { anchors.centerIn: parent; text: SystemControl.bluetoothEnabled ? m3Root.tr("ON", "BẬT") : m3Root.tr("OFF", "TẮT"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: SystemControl.bluetoothEnabled ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => SystemControl.toggleBluetooth()) }
                        }
                    }
                }

                ListView {
                    width: parent.width; height: parent.height - 48; spacing: 6; clip: true; model: SystemControl.bluetoothDevices
                    Text { visible: SystemControl.bluetoothDevices.length === 0; anchors.centerIn: parent; text: SystemControl.btScanning ? m3Root.tr("Scanning Bluetooth devices...", "Đang quét thiết bị Bluetooth...") : m3Root.tr("No devices · Tap + to pair", "Chưa có thiết bị · Nhấn + để ghép đôi"); font.family: "Segoe UI"; font.pixelSize: 13; color: m3Root.colOnLayer1 }
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool canForget: (modelData.paired !== false) && !!(modelData.address && modelData.address !== "" && modelData.address !== "0")
                        width: ListView.view.width; height: 50; radius: 16; color: modelData.connected ? m3Root.colPrimaryContainer : m3Root.colLayer2
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 10
                            Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 19; text: m3Root.hasSymbols ? "bluetooth" : "ᛒ"; color: modelData.connected ? m3Root.colPrimary : m3Root.colOnLayer0 }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter; width: parent.width - (canForget ? 96 : 36); spacing: 1
                                Text { width: parent.width; elide: Text.ElideRight; text: modelData.name || m3Root.tr("Unknown Device", "Thiết bị không rõ"); font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                Text { width: parent.width; elide: Text.ElideRight; text: modelData.connected ? m3Root.tr("Connected", "Đã kết nối") : (modelData.type || m3Root.tr("Paired", "Đã ghép đôi")); font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1 }
                            }
                            Rectangle {
                                visible: canForget; anchors.verticalCenter: parent.verticalCenter; width: 52; height: 26; radius: 13; color: m3Root.colLayer0
                                Text { anchors.centerIn: parent; text: m3Root.tr("Forget", "Quên"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: "#FFB4AB" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { const addr = modelData.address; Qt.callLater(() => SystemControl.forgetBluetooth(addr)) } }
                            }
                        }
                    }
                }
            }

            // ---- SUB-VIEW: AUDIO OUTPUT & PER-APP MIXER ----
            Column {
                visible: m3Root.sidebarSubView === "audio"
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "arrow_back" : "←"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { m3Root.sidebarSubView = ""; sbCard.forceActiveFocus() }) }
                        }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: m3Root.tr("Audio & Volume Mixer", "Âm thanh & Bộ trộn âm lượng"); font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                    }
                    Rectangle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                        Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "refresh" : "↻"; color: m3Root.colOnLayer0 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { AudioService.refreshOutputDevices(); AudioService.refreshSessions() }) }
                    }
                }

                Text { text: m3Root.tr("Output Devices", "Thiết bị đầu ra"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colPrimary }
                Column {
                    width: parent.width; spacing: 6
                    Repeater {
                        model: AudioService.outputDevices || []
                        delegate: Rectangle {
                            required property var modelData
                            width: sbCard.width - 32; height: 42; radius: 16
                            color: modelData.isDefault ? m3Root.colPrimaryContainer : m3Root.colLayer2
                            border.width: modelData.isDefault ? 1 : 0; border.color: m3Root.colPrimary
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "speaker" : "🔊"; color: modelData.isDefault ? m3Root.colPrimary : m3Root.colOnLayer1 }
                                Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 36; elide: Text.ElideRight; text: modelData.name || m3Root.tr("Output", "Đầu ra"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { const did = modelData.id || ""; if (did !== "") Qt.callLater(() => AudioService.setDefaultOutputDevice(did)) } }
                        }
                    }
                }

                Text { text: m3Root.tr("App Volume Mixer", "Âm lượng từng ứng dụng"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colPrimary }
                ListView {
                    width: parent.width; height: Math.max(120, parent.height - 108 - ((AudioService.outputDevices || []).length * 48))
                    spacing: 8; clip: true; model: AudioService.sessions || []
                    Text { visible: (AudioService.sessions || []).length === 0; anchors.centerIn: parent; text: m3Root.tr("No active audio apps", "Không có ứng dụng đang phát âm thanh"); font.family: "Segoe UI"; font.pixelSize: 12; color: m3Root.colOnLayer1 }
                    delegate: Rectangle {
                        id: appMixDel
                        required property var modelData
                        readonly property string sid: String(modelData.id || "")
                        property int localVol: Number(modelData.volume || 0)
                        property bool localMuted: !!modelData.muted
                        property bool draggingVol: false
                        onModelDataChanged: {
                            if (!draggingVol) {
                                localVol = Number(modelData.volume || 0)
                                localMuted = !!modelData.muted
                            }
                        }
                        Connections {
                            target: AudioService
                            function onSessionVolumeUpdated(sessionId, vol, muted) {
                                if (sessionId === appMixDel.sid && !appMixDel.draggingVol) {
                                    appMixDel.localVol = vol
                                    appMixDel.localMuted = muted
                                }
                            }
                        }

                        width: ListView.view.width; height: 60; radius: 18; color: m3Root.colLayer2
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                            Rectangle {
                                width: 32; height: 32; radius: 16; anchors.verticalCenter: parent.verticalCenter
                                color: appMixDel.localMuted ? "#93000A" : m3Root.colLayer0
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 16; text: m3Root.hasSymbols ? (appMixDel.localMuted ? "volume_off" : "volume_up") : "🔊"; color: appMixDel.localMuted ? "#FFDAD6" : m3Root.colPrimary }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (appMixDel.sid !== "") AudioService.toggleAppMute(appMixDel.sid) } }
                            }
                            Column {
                                width: parent.width - 42; anchors.verticalCenter: parent.verticalCenter; spacing: 3
                                Item {
                                    width: parent.width; height: 16
                                    Text { anchors.left: parent.left; width: parent.width - 42; elide: Text.ElideRight; text: appMixDel.modelData.name || m3Root.tr("App", "Ứng dụng"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                    Text { anchors.right: parent.right; text: appMixDel.localMuted ? m3Root.tr("Muted", "Tắt") : (appMixDel.localVol + "%"); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: appMixDel.localMuted ? "#FCA5A5" : m3Root.colPrimary }
                                }
                                Item {
                                    width: parent.width; height: 26
                                    Rectangle {
                                        id: appMixTrack
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width; height: 10; radius: 5; color: m3Root.colLayer0
                                        Rectangle {
                                            width: Math.max(0, Math.min(parent.width, parent.width * ((appMixDel.localMuted ? 0 : appMixDel.localVol) / 100.0)))
                                            height: parent.height; radius: 5; color: appMixDel.localMuted ? "#94A3B8" : m3Root.colPrimary
                                        }
                                        // Nút kéo trượt rõ ràng, bám sát con trỏ
                                        Rectangle {
                                            readonly property real ratio: Math.max(0.0, Math.min(1.0, (appMixDel.localMuted ? 0 : appMixDel.localVol) / 100.0))
                                            width: appMixDel.draggingVol || appMixMa.containsMouse ? 18 : 14
                                            height: width; radius: width * 0.5
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: Math.max(0, Math.min(parent.width - width, parent.width * ratio - width * 0.5))
                                            color: appMixDel.localMuted ? "#94A3B8" : m3Root.colPrimary
                                            border.width: 2; border.color: m3Root.colLayer2
                                            Behavior on width { NumberAnimation { duration: 100 } }
                                        }
                                    }
                                    WheelHandler {
                                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                        onWheel: event => {
                                            if (appMixDel.sid === "") return
                                            const step = event.angleDelta.y > 0 ? 5 : -5
                                            const next = Math.max(0, Math.min(100, appMixDel.localVol + step))
                                            appMixDel.localVol = next
                                            AudioService.setAppVolume(appMixDel.sid, next)
                                            event.accepted = true
                                        }
                                    }
                                    MouseArea {
                                        id: appMixMa
                                        anchors.fill: parent; hoverEnabled: true; preventStealing: true
                                        cursorShape: Qt.PointingHandCursor
                                        property double lastCommitMs: 0
                                        function commitAt(mx, forceCommit) {
                                            const pct = Math.round(Math.max(0, Math.min(1, mx / Math.max(1, width))) * 100)
                                            appMixDel.localVol = pct
                                            const now = Date.now()
                                            if (appMixDel.sid !== "" && (forceCommit || (now - lastCommitMs) >= 24)) {
                                                lastCommitMs = now
                                                AudioService.setAppVolume(appMixDel.sid, pct)
                                            }
                                        }
                                        onPressed: mouse => { appMixDel.draggingVol = true; commitAt(mouse.x, true) }
                                        onPositionChanged: mouse => { if (pressed) commitAt(mouse.x, false) }
                                        onReleased: mouse => { commitAt(mouse.x, true); appMixDel.draggingVol = false }
                                        onCanceled: { appMixDel.draggingVol = false }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- SUB-VIEW: DISPLAY MODE & MULTI-MONITOR BRIGHTNESS ----
            Column {
                visible: m3Root.sidebarSubView === "display"
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "arrow_back" : "←"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { m3Root.sidebarSubView = ""; sbCard.forceActiveFocus() }) }
                        }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: m3Root.tr("Display & Monitors", "Hiển thị & Màn hình"); font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                    }
                }

                Text { text: m3Root.tr("Projection Mode", "Chế độ trình chiếu"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colPrimary }
                Grid {
                    width: parent.width; columns: 2; columnSpacing: 8; rowSpacing: 8
                    Repeater {
                        model: [
                            { mode: "internal", label: m3Root.tr("PC Screen Only", "Chỉ màn hình PC"), ic: "laptop" },
                            { mode: "clone",    label: m3Root.tr("Duplicate", "Nhân bản"),           ic: "content_copy" },
                            { mode: "extend",   label: m3Root.tr("Extend", "Mở rộng"),              ic: "view_column" },
                            { mode: "external", label: m3Root.tr("Second Screen", "Màn hình phụ"),  ic: "tv" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: (sbCard.width - 40) * 0.5; height: 48; radius: 20; color: m3Root.colLayer2
                            Row {
                                anchors.centerIn: parent; spacing: 8
                                Text { font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? modelData.ic : "🖥"; color: m3Root.colPrimary }
                                Text { text: modelData.label; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { const md = modelData.mode; Qt.callLater(() => SystemControl.setDisplayMode(md)) } }
                        }
                    }
                }

                Text { text: m3Root.tr("Monitor Brightness", "Độ sáng màn hình"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colPrimary }
                Column {
                    width: parent.width; spacing: 8
                    Repeater {
                        model: SystemControl.monitors || []
                        delegate: Rectangle {
                            required property var modelData
                            width: sbCard.width - 32; height: 54; radius: 18; color: m3Root.colLayer2
                            Column {
                                anchors.fill: parent; anchors.margins: 10; spacing: 6
                                Item {
                                    width: parent.width; height: 16
                                    Text { anchors.left: parent.left; text: (modelData.name || (m3Root.tr("Monitor ", "Màn hình ") + (modelData.index + 1))); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                    Text { anchors.right: parent.right; text: (modelData.brightness || 0) + "%"; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colSecondary }
                                }
                                Rectangle {
                                    width: parent.width; height: 10; radius: 5; color: m3Root.colLayer0
                                    Rectangle { width: Math.max(10, parent.width * ((modelData.brightness || 0) / 100.0)); height: parent.height; radius: 5; color: m3Root.colSecondary }
                                    MouseArea {
                                        anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor
                                        function applyM(mx) { const idx = modelData.index; const pct = Math.round(Math.max(0, Math.min(1, mx / Math.max(1, width))) * 100); Qt.callLater(() => SystemControl.setMonitorBrightness(idx, pct)) }
                                        onPressed: mouse => applyM(mouse.x)
                                        onPositionChanged: mouse => { if (pressed) applyM(mouse.x) }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ---- SUB-VIEW: DESKTOP WIDGETS MANAGER ----
            Column {
                visible: m3Root.sidebarSubView === "widgets"
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "arrow_back" : "←"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { m3Root.sidebarSubView = ""; sbCard.forceActiveFocus() }) }
                        }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: m3Root.tr("Desktop Widgets", "Widget màn hình"); font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                    }
                    Rectangle {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 124; height: 34; radius: 17; color: m3Root.colPrimaryContainer
                        Text { anchors.centerIn: parent; text: m3Root.tr("Reset Layout", "Đặt lại bố cục"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colPrimary }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => m3Root.resetWidgetPositions()) }
                    }
                }

                Rectangle {
                    width: parent.width; height: 48; radius: 20
                    color: m3Root.widgetEditMode ? m3Root.colPrimaryContainer : m3Root.colLayer2
                    border.width: m3Root.widgetEditMode ? 1.5 : 1
                    border.color: m3Root.widgetEditMode ? m3Root.colPrimary : m3Root.colLayer0Border

                    Row {
                        anchors.left: parent.left; anchors.leftMargin: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 20
                            text: m3Root.hasSymbols ? "open_with" : "✥"
                            color: m3Root.widgetEditMode ? m3Root.colPrimary : m3Root.colOnLayer1
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; spacing: 1
                            Text {
                                text: m3Root.tr("Widget Edit & Resize Mode", "Chế độ chỉnh sửa & đổi cỡ")
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                color: m3Root.colOnLayer0
                            }
                            Text {
                                text: m3Root.tr("Drag corner to resize  \u00B7  Rotate angle  \u00B7  Unlock click-through", "Kéo góc đổi cỡ  \u00B7  Xoay góc  \u00B7  Mở khóa xuyên chuột")
                                font.family: "Segoe UI"; font.pixelSize: 10
                                color: m3Root.colOnLayer1; opacity: 0.78
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right; anchors.rightMargin: 12; anchors.verticalCenter: parent.verticalCenter
                        width: 44; height: 24; radius: 12
                        color: m3Root.widgetEditMode ? m3Root.colPrimary : m3Root.colSurfaceVariant
                        Rectangle {
                            width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter
                            x: m3Root.widgetEditMode ? 23 : 3
                            color: m3Root.widgetEditMode ? m3Root.colOnPrimary : m3Root.colLayer0
                            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }
                    }

                    MouseArea {
                        id: m3EditModeBannerMa
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: m3Root.widgetEditMode = !m3Root.widgetEditMode
                    }
                }

                // Quick Lock All + Click-Through All controls (Rainmeter style)
                Row {
                    width: parent.width; height: 36; spacing: 8

                    Rectangle {
                        readonly property bool allLocked: m3Root.allWidgetsLocked()
                        width: (parent.width - 8) * 0.5; height: 36; radius: 16
                        color: allLocked ? m3Root.colPrimaryContainer : m3Root.colLayer2
                        border.width: 1
                        border.color: allLocked ? m3Root.colPrimary : m3Root.colLayer0Border
                        Row {
                            anchors.centerIn: parent; spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: m3Root.iconFontName; font.pixelSize: 15
                                text: m3Root.hasSymbols ? (parent.parent.allLocked ? "lock" : "lock_open") : (parent.parent.allLocked ? "🔒" : "🔓")
                                color: parent.parent.allLocked ? m3Root.colPrimary : m3Root.colOnLayer1
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: parent.parent.allLocked ? m3Root.tr("Unlock All", "Mở khóa tất cả") : m3Root.tr("Lock All", "Khóa tất cả")
                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                color: parent.parent.allLocked ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => m3Root.setAllWidgetsLocked(!parent.allLocked))
                        }
                    }

                    Rectangle {
                        readonly property bool allCt: m3Root.allWidgetsClickThrough()
                        width: (parent.width - 8) * 0.5; height: 36; radius: 16
                        color: allCt ? m3Root.colPrimaryContainer : m3Root.colLayer2
                        border.width: 1
                        border.color: allCt ? m3Root.colPrimary : m3Root.colLayer0Border
                        Row {
                            anchors.centerIn: parent; spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: m3Root.iconFontName; font.pixelSize: 15
                                text: m3Root.hasSymbols ? (parent.parent.allCt ? "do_not_touch" : "touch_app") : "👻"
                                color: parent.parent.allCt ? m3Root.colPrimary : m3Root.colOnLayer1
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: m3Root.tr("Click-Through All", "Xuyên chuột tất cả")
                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                color: parent.parent.allCt ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => m3Root.setAllWidgetsClickThrough(!parent.allCt))
                        }
                    }
                }

                ListView {
                    width: parent.width; height: parent.height - 156; spacing: 8; clip: true
                    model: [
                        { key: "userCard",     name: m3Root.tr("User Profile Card", "Thẻ người dùng"),    sub: m3Root.tr("Avatar, uptime & quick action pills", "Ảnh đại diện, thời gian bật máy & nút nhanh"), ic: "account_circle", fb: "👤" },
                        { key: "mondClock",    name: m3Root.tr("Mond Clock", "Đồng hồ Mond"),               sub: m3Root.tr("Minimalist refined desktop timepiece", "Đồng hồ phong cách tối giản thanh lịch"),     ic: "text_fields",    fb: "🕰" },
                        { key: "flipClock",    name: m3Root.tr("Flip Clock", "Đồng hồ lật (Flip)"),         sub: m3Root.tr("Classic flip cards with animated turn", "Thẻ số lật cổ điển kèm hiệu ứng chuyển"),     ic: "flip",           fb: "⏲" },
                        { key: "modularClock", name: "ModularClocks",                                       sub: m3Root.tr("5 styles: Center, Smart, Text, Chart, Ruler", "5 kiểu: Giữa, Thông minh, Chữ, Đồ thị, Thước"), ic: "dashboard", fb: "✦" },
                        { key: "worldClock",   name: m3Root.tr("World Clock", "Giờ thế giới"),              sub: m3Root.tr("Local time & 4 day/night city zones", "Giờ địa phương & 4 múi giờ ngày/đêm"),         ic: "public",         fb: "🌐" },
                        { key: "digitalClock", name: m3Root.tr("Digital Clock", "Đồng hồ số"),              sub: m3Root.tr("Stacked hour / minute & date pill", "Giờ / phút xếp tầng & nhãn ngày tháng"),       ic: "schedule",       fb: "🕒" },
                        { key: "cookieClock",  name: m3Root.tr("Cookie Clock", "Đồng hồ Cookie"),           sub: m3Root.tr("M3 12-scalloped analog clock", "Đồng hồ kim M3 hình bánh quy 12 cạnh"),        ic: "pace",           fb: "🍪" },
                        { key: "media",        name: m3Root.tr("Media Player", "Trình phát nhạc"),          sub: m3Root.tr("Album cover & M3 playback controls", "Ảnh bìa album & nút điều khiển M3"),           ic: "music_note",     fb: "♫" },
                        { key: "weather",      name: m3Root.tr("Weather Card", "Thẻ thời tiết"),            sub: m3Root.tr("Temp, condition & 4 live metrics", "Nhiệt độ, trạng thái & 4 chỉ số thời tiết"),   ic: "cloud",          fb: "☁" },
                        { key: "resources",    name: m3Root.tr("System Resources", "Tài nguyên hệ thống"),  sub: m3Root.tr("CPU, RAM & Temp / Battery gauges", "Thẻ CPU, RAM & Nhiệt độ / Pin"),               ic: "memory",         fb: "⚙" },
                        { key: "calendar",     name: m3Root.tr("Calendar", "Lịch"),                         sub: m3Root.tr("Interactive monthly desktop calendar", "Lịch tháng tương tác trên màn hình"),          ic: "calendar_month", fb: "📅" },
                        { key: "notes",        name: m3Root.tr("Quick Notes", "Ghi chú nhanh"),             sub: m3Root.tr("Editable Material 3 sticky card", "Giấy nhớ Material 3 chỉnh sửa trực tiếp"),     ic: "sticky_note_2",  fb: "📝" },
                        { key: "todo",         name: m3Root.tr("Todo & Focus", "Việc làm & Tập trung"),     sub: m3Root.tr("Synced task list & Pomodoro timer", "Danh sách việc đồng bộ & đồng hồ Pomodoro"),   ic: "checklist",      fb: "☑" }
                    ]
                    delegate: Rectangle {
                        id: wMgrCard
                        required property var modelData
                        readonly property bool shown: m3Root.isWidgetShown(modelData.key)
                        readonly property bool isLocked: m3Root.widgetLocked(modelData.key)
                        readonly property bool isCt: m3Root.widgetClickThrough(modelData.key)
                        width: ListView.view.width; height: 56; radius: 20
                        color: shown ? m3Root.colPrimaryContainer : m3Root.colLayer2
                        border.width: shown ? 1 : 0; border.color: m3Root.colPrimary

                        MouseArea {
                            anchors.fill: parent; z: 0; cursorShape: Qt.PointingHandCursor
                            onClicked: { const k = wMgrCard.modelData.key; const nextOn = !wMgrCard.shown; Qt.callLater(() => m3Root.setWidgetShown(k, nextOn)) }
                        }

                        Row {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 8; z: 1
                            Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 20; text: m3Root.hasSymbols ? wMgrCard.modelData.ic : wMgrCard.modelData.fb; color: wMgrCard.shown ? m3Root.colPrimary : m3Root.colOnLayer1 }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                width: {
                                    const extra = wMgrCard.modelData.key === "userCard" ? (m3Root.userAvatarUrl !== "" ? 72 : 36) : 0
                                    return Math.max(60, (wMgrCard.shown ? parent.width - 148 : parent.width - 78) - extra)
                                }
                                spacing: 1
                                Text { width: parent.width; elide: Text.ElideRight; text: wMgrCard.modelData.name; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                Text { width: parent.width; elide: Text.ElideRight; text: wMgrCard.modelData.sub; font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1 }
                            }
                            Rectangle {
                                visible: wMgrCard.modelData.key === "userCard"
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28; height: 28; radius: 14
                                color: m3Root.userAvatarUrl !== "" ? m3Root.colPrimary : m3Root.colLayer0
                                border.width: 1; border.color: m3Root.userAvatarUrl !== "" ? m3Root.colPrimary : m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName; font.pixelSize: 14
                                    text: m3Root.hasSymbols ? "photo_camera" : "🖼"
                                    color: m3Root.userAvatarUrl !== "" ? m3Root.colOnPrimary : m3Root.colOnLayer1
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => {
                                        const url = SystemControl.pickImageFile(m3Root.tr("Choose Profile Avatar", "Chọn ảnh đại diện"))
                                        if (url !== "")
                                            m3Root.setUserAvatar(url)
                                    })
                                }
                            }
                            Rectangle {
                                visible: wMgrCard.modelData.key === "userCard" && m3Root.userAvatarUrl !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28; height: 28; radius: 14
                                color: m3Root.colLayer0
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName; font.pixelSize: 14
                                    text: m3Root.hasSymbols ? "close" : "×"
                                    color: m3Root.colOnLayer1
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => m3Root.setUserAvatar(""))
                                }
                            }
                            Rectangle {
                                visible: wMgrCard.shown
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28; height: 28; radius: 14
                                color: wMgrCard.isLocked ? m3Root.colPrimary : m3Root.colLayer0
                                border.width: 1; border.color: wMgrCard.isLocked ? m3Root.colPrimary : m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName; font.pixelSize: 14
                                    text: m3Root.hasSymbols ? (wMgrCard.isLocked ? "lock" : "lock_open") : (wMgrCard.isLocked ? "🔒" : "🔓")
                                    color: wMgrCard.isLocked ? m3Root.colOnPrimary : m3Root.colOnLayer1
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { const k = wMgrCard.modelData.key; const nextL = !wMgrCard.isLocked; Qt.callLater(() => m3Root.setWidgetLocked(k, nextL)) }
                                }
                            }
                            Rectangle {
                                visible: wMgrCard.shown
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28; height: 28; radius: 14
                                color: wMgrCard.isCt ? m3Root.colPrimary : m3Root.colLayer0
                                border.width: 1; border.color: wMgrCard.isCt ? m3Root.colPrimary : m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName; font.pixelSize: 14
                                    text: m3Root.hasSymbols ? (wMgrCard.isCt ? "do_not_touch" : "touch_app") : "👻"
                                    color: wMgrCard.isCt ? m3Root.colOnPrimary : m3Root.colOnLayer1
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { const k = wMgrCard.modelData.key; const nextC = !wMgrCard.isCt; Qt.callLater(() => m3Root.setWidgetClickThrough(k, nextC)) }
                                }
                            }
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter; width: 42; height: 24; radius: 12; color: wMgrCard.shown ? m3Root.colPrimary : m3Root.colLayer0
                                Rectangle {
                                    width: 18; height: 18; radius: 9; anchors.verticalCenter: parent.verticalCenter
                                    x: wMgrCard.shown ? 21 : 3; color: wMgrCard.shown ? m3Root.colOnPrimary : m3Root.colOnLayer1
                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }
                }
            }

            // ---- SUB-VIEW: WORLD CLOCK CITIES PICKER ----
            Column {
                visible: m3Root.sidebarSubView === "worldclock"
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 36
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "arrow_back" : "←"; color: m3Root.colOnLayer0 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => { m3Root.sidebarSubView = ""; sbCard.forceActiveFocus() }) }
                        }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: m3Root.tr("World Clock Cities", "Thành phố Giờ thế giới"); font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                    }
                }

                // 4 Slot Selector Chips
                Grid {
                    width: parent.width; columns: 2; columnSpacing: 8; rowSpacing: 8
                    Repeater {
                        model: m3Root.worldCities
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool activeSlot: m3Root.worldClockEditSlot === index
                            width: (sbCard.width - 40) * 0.5; height: 42; radius: 16
                            color: activeSlot ? m3Root.colPrimary : m3Root.colLayer2
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 10; spacing: 6
                                Text { anchors.verticalCenter: parent.verticalCenter; text: "#" + (index + 1); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: activeSlot ? m3Root.colOnPrimary : m3Root.colPrimary }
                                Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 28; elide: Text.ElideRight; text: modelData.city; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: activeSlot ? m3Root.colOnPrimary : m3Root.colOnLayer0 }
                            }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.worldClockEditSlot = index }
                        }
                    }
                }

                Text { text: m3Root.tr("Select City for Slot #", "Chọn thành phố cho Ô #") + (m3Root.worldClockEditSlot + 1); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colPrimary }

                ListView {
                    width: parent.width; height: parent.height - 178; spacing: 6; clip: true
                    model: m3Root.worldCityPresets
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool isSelectedHere: m3Root.worldCities[m3Root.worldClockEditSlot] && m3Root.worldCities[m3Root.worldClockEditSlot].city === modelData.city
                        width: ListView.view.width; height: 44; radius: 14
                        color: isSelectedHere ? m3Root.colPrimaryContainer : m3Root.colLayer2
                        border.width: isSelectedHere ? 1 : 0; border.color: m3Root.colPrimary
                        Row {
                            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 8
                            Text { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 70; elide: Text.ElideRight; text: modelData.city; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            Text { anchors.verticalCenter: parent.verticalCenter; width: 62; horizontalAlignment: Text.AlignRight; text: "UTC " + modelData.tz; font.family: "Consolas"; font.pixelSize: 11; color: m3Root.colPrimary }
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: { const ent = modelData; Qt.callLater(() => m3Root.setWorldCity(m3Root.worldClockEditSlot, ent)) }
                        }
                    }
                }
            }

            // ---- IN-CARD QUIT CONFIRMATION OVERLAY ----
            Rectangle {
                id: sbQuitOverlay
                visible: m3SidebarWin.sbQuitConfirmOpen
                anchors.fill: parent
                z: 40
                radius: 26
                color: Qt.rgba(0, 0, 0, 0.58)

                MouseArea {
                    anchors.fill: parent
                    onClicked: m3SidebarWin.sbQuitConfirmOpen = false
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width - 56
                    height: sbQuitDialogCol.implicitHeight + 36
                    radius: 24
                    color: m3Root.colLayer1
                    border.width: 1; border.color: m3Root.colLayer0Border

                    MouseArea { anchors.fill: parent }

                    Column {
                        id: sbQuitDialogCol
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                        spacing: 12

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 48; height: 48; radius: 24
                            color: "#93000A"
                            Text {
                                anchors.centerIn: parent
                                font.family: m3Root.iconFontName; font.pixelSize: 22
                                text: m3Root.hasSymbols ? "power_settings_new" : "⏻"
                                color: "#FFDAD6"
                            }
                        }

                        Column {
                            width: parent.width; spacing: 4
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: m3Root.tr("Quit SekaiDesk?", "Thoát SekaiDesk?")
                                font.family: "Segoe UI"; font.pixelSize: 16; font.weight: Font.Bold
                                color: m3Root.colOnLayer0
                            }
                            Text {
                                width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap
                                text: m3Root.tr("Restores Windows taskbar and exits the app.", "Khôi phục thanh tác vụ Windows và thoát ứng dụng.")
                                font.family: "Segoe UI"; font.pixelSize: 11
                                color: m3Root.colOnLayer1; opacity: 0.85
                            }
                        }

                        Row {
                            width: parent.width; spacing: 10
                            Rectangle {
                                width: (parent.width - 10) * 0.5; height: 38; radius: 19
                                color: sbQuitCancelMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("Cancel", "Hủy")
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                    color: m3Root.colOnLayer0
                                }
                                MouseArea {
                                    id: sbQuitCancelMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: m3SidebarWin.sbQuitConfirmOpen = false
                                }
                            }
                            Rectangle {
                                width: (parent.width - 10) * 0.5; height: 38; radius: 19
                                color: sbQuitConfirmMa.containsMouse ? "#FFDAD6" : "#FFB4AB"
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("Quit App", "Thoát")
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                    color: "#690005"
                                }
                                MouseArea {
                                    id: sbQuitConfirmMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        m3SidebarWin.sbQuitConfirmOpen = false
                                        m3Root.sidebarClosedAt = Date.now()
                                        m3Root.sidebarOpen = false
                                        Qt.callLater(() => SystemControl.quitApp())
                                    }
                                }
                            }
                        }

                        Item {
                            width: parent.width; height: 22
                            Text {
                                anchors.centerIn: parent
                                text: m3Root.tr("PC Power Menu (Lock / Sleep / Restart) ›", "Menu nguồn PC (Khóa / Ngủ / Khởi động lại) ›")
                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                                color: sbPowerMenuLinkMa.containsMouse ? m3Root.colPrimary : m3Root.colOnLayer1
                            }
                            MouseArea {
                                id: sbPowerMenuLinkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    m3SidebarWin.sbQuitConfirmOpen = false
                                    Qt.callLater(() => m3Root.toggleSessionScreen())
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 10. TopBar Weather Forecast Popup
    // =========================================================================
    PanelWindow {
        id: m3WeatherPopupWin
        property real popK: m3Root.weatherPopupOpen ? 1.0 : 0.0
        Behavior on popK { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        visible: (m3Root.weatherPopupOpen || popK > 0.01) && !m3Root.fullscreenActive
        readonly property int targetW: 344
        readonly property int targetH: 292
        readonly property int targetX: m3Root.barPopupX(targetW, "center")
        readonly property int targetY: m3Root.barEdge === "bottom" ? Math.max(12, m3Root.sh - targetH - m3Root.barThickness - 8) : (m3Root.barVertical ? 14 : (m3Root.barThickness + 6))

        function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }

        x: targetX; y: targetY; width: targetW; height: targetH
        blurBehind: false; color: "transparent"

        Timer {
            id: wthFocusTimer; interval: 45; repeat: false
            onTriggered: { if (m3Root.weatherPopupOpen) { m3WeatherPopupWin.focusActivate(); wthPopCard.forceActiveFocus() } }
        }

        Component.onCompleted: syncGeo()
        onTargetXChanged: syncGeo()
        onTargetYChanged: syncGeo()
        onVisibleChanged: {
            if (visible) { syncGeo(); focusActivate(); wthPopCard.forceActiveFocus(); wthFocusTimer.restart() }
            else wthFocusTimer.stop()
        }
        onWindowDeactivated: {
            if (m3Root.weatherPopupOpen) { m3Root.weatherClosedAt = Date.now(); m3Root.weatherPopupOpen = false }
        }

        Rectangle {
            id: wthPopCard
            focus: true
            anchors.fill: parent; radius: 26
            color: m3Root.colLayer1; border.width: 1; border.color: m3Root.colLayer0Border
            opacity: m3WeatherPopupWin.popK; scale: 0.94 + 0.06 * m3WeatherPopupWin.popK
            Keys.onEscapePressed: { m3Root.weatherClosedAt = Date.now(); m3Root.weatherPopupOpen = false }

            Column {
                anchors.fill: parent; anchors.margins: 16; spacing: 12

                Item {
                    width: parent.width; height: 58
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 12
                        Text { anchors.verticalCenter: parent.verticalCenter; text: WeatherService.ready ? (WeatherService.temperature + "°C") : "--°C"; font.family: "Segoe UI"; font.pixelSize: 40; font.weight: Font.Bold; color: m3Root.colPrimary }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; spacing: 1
                            Text { text: WeatherService.conditionText || m3Root.tr("Weather", "Thời tiết"); font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            Text { text: (WeatherService.city || "--") + m3Root.tr(" · Feels like ", " · Cảm giác như ") + WeatherService.feelsLike + "°C"; font.family: "Segoe UI"; font.pixelSize: 11; color: m3Root.colOnLayer1 }
                        }
                    }
                    MaterialShapeBadge {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        shape: MaterialShape.Shape.Cookie12Sided; color: m3Root.colPrimary; colSymbol: m3Root.colOnPrimary
                        iconFontFamily: m3Root.iconFontName; useSymbolFont: m3Root.hasSymbols
                        text: m3Root.wmoSymbol(WeatherService.weatherCode); fallbackText: "☁"
                        iconSize: 24; padding: 10; implicitWidth: 46; implicitHeight: 46
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => WeatherService.refresh()) }
                    }
                }

                Grid {
                    width: parent.width; columns: 2; columnSpacing: 8; rowSpacing: 8
                    Repeater {
                        model: [
                            { ic: "humidity_mid", fb: "💧", k: m3Root.tr("Humidity", "Độ ẩm"), v: WeatherService.humidity + "%" },
                            { ic: "rainy",        fb: "🌧", k: m3Root.tr("Precipitation", "Khả năng mưa"), v: WeatherService.precipProb + "%" },
                            { ic: "air",          fb: "💨", k: m3Root.tr("Wind", "Gió"), v: WeatherService.windSpeed + " km/h " + (WeatherService.windDirection || "") },
                            { ic: "wb_sunny",     fb: "☀",  k: m3Root.tr("UV Index · H/L", "Tia UV · Cao/Thấp"), v: "UV " + WeatherService.uvIndex + " · " + WeatherService.tempMax + "°/" + WeatherService.tempMin + "°" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            width: (wthPopCard.width - 40) * 0.5; height: 58; radius: 18; color: m3Root.colLayer2
                            Row {
                                anchors.fill: parent; anchors.margins: 10; spacing: 8
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? modelData.ic : modelData.fb; color: m3Root.colPrimary }
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter; width: parent.width - 30; spacing: 1
                                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.k; font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: modelData.v; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width; height: 40; radius: 20; color: m3Root.colPrimaryContainer
                    Item {
                        anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16
                        Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: m3Root.tr("☀ Sunrise ", "☀ Bình minh ") + (WeatherService.sunrise || "--") + m3Root.tr("   🌙 Sunset ", "   🌙 Hoàng hôn ") + (WeatherService.sunset || "--"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold; color: m3Root.colOnPrimaryContainer }
                        Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: m3Root.tr("↻ Refresh", "↻ Làm mới"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colPrimary }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => WeatherService.refresh()) }
                }
            }
        }
    }

    // =========================================================================
    // 11. TopBar Interactive Calendar Popup
    // =========================================================================
    PanelWindow {
        id: m3CalendarPopupWin
        property real popK: m3Root.calendarPopupOpen ? 1.0 : 0.0
        Behavior on popK { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        visible: (m3Root.calendarPopupOpen || popK > 0.01) && !m3Root.fullscreenActive
        readonly property int targetW: 328
        readonly property int targetH: 368
        readonly property int targetX: m3Root.barPopupX(targetW, "center")
        readonly property int targetY: m3Root.barEdge === "bottom" ? Math.max(12, m3Root.sh - targetH - m3Root.barThickness - 8) : (m3Root.barVertical ? Math.round((m3Root.sh - targetH) * 0.5) : (m3Root.barThickness + 6))

        function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }

        x: targetX; y: targetY; width: targetW; height: targetH
        blurBehind: false; color: "transparent"

        Timer {
            id: calFocusTimer; interval: 45; repeat: false
            onTriggered: { if (m3Root.calendarPopupOpen) { m3CalendarPopupWin.focusActivate(); calPopCard.forceActiveFocus() } }
        }

        Component.onCompleted: syncGeo()
        onTargetXChanged: syncGeo()
        onTargetYChanged: syncGeo()
        onVisibleChanged: {
            if (visible) { syncGeo(); focusActivate(); calPopCard.forceActiveFocus(); calFocusTimer.restart() }
            else calFocusTimer.stop()
        }
        onWindowDeactivated: {
            if (m3Root.calendarPopupOpen) { m3Root.calendarClosedAt = Date.now(); m3Root.calendarPopupOpen = false }
        }

        Rectangle {
            id: calPopCard
            focus: true
            anchors.fill: parent; radius: 26
            color: m3Root.colLayer1; border.width: 1; border.color: m3Root.colLayer0Border
            opacity: m3CalendarPopupWin.popK; scale: 0.94 + 0.06 * m3CalendarPopupWin.popK
            Keys.onEscapePressed: { m3Root.calendarClosedAt = Date.now(); m3Root.calendarPopupOpen = false }

            Column {
                anchors.fill: parent; anchors.margins: 16; spacing: 10

                // Live Clock + Date Header
                Column {
                    width: parent.width; spacing: 1
                    Text { text: m3Root.isVi ? Qt.formatDateTime(m3Root.nowDate, "HH:mm:ss") : Qt.formatDateTime(m3Root.nowDate, "hh:mm:ss AP"); font.family: "Segoe UI"; font.pixelSize: 26; font.weight: Font.Bold; color: m3Root.colPrimary }
                    Text { text: m3Root.viFullDate(m3Root.nowDate); font.family: "Segoe UI"; font.pixelSize: 12; color: m3Root.colOnLayer1 }
                }

                // Month Navigation
                Item {
                    width: parent.width; height: 32
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: m3Root.viMonthYear(m3Root.calYear, m3Root.calMonth)
                        font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold; color: m3Root.colOnLayer0
                    }
                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        Rectangle {
                            width: 28; height: 28; radius: 14; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; text: "‹"; font.pixelSize: 16; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (m3Root.calMonth === 0) { m3Root.calMonth = 11; m3Root.calYear -= 1 }
                                    else m3Root.calMonth -= 1
                                }
                            }
                        }
                        Rectangle {
                            width: 64; height: 28; radius: 14; color: m3Root.colPrimaryContainer
                            Text { anchors.centerIn: parent; text: m3Root.tr("Today", "Hôm nay"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colPrimary }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { m3Root.calYear = m3Root.nowDate.getFullYear(); m3Root.calMonth = m3Root.nowDate.getMonth() }
                            }
                        }
                        Rectangle {
                            width: 28; height: 28; radius: 14; color: m3Root.colLayer2
                            Text { anchors.centerIn: parent; text: "›"; font.pixelSize: 16; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (m3Root.calMonth === 11) { m3Root.calMonth = 0; m3Root.calYear += 1 }
                                    else m3Root.calMonth += 1
                                }
                            }
                        }
                    }
                }

                // Weekday Labels
                Row {
                    width: parent.width; height: 22
                    Repeater {
                        model: m3Root.isVi ? ["T2", "T3", "T4", "T5", "T6", "T7", "CN"] : ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
                        delegate: Text {
                            required property string modelData
                            width: (calPopCard.width - 32) / 7
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: m3Root.colPrimary
                        }
                    }
                }

                // 6x7 Month Grid
                Grid {
                    width: parent.width; columns: 7; rowSpacing: 4
                    Repeater {
                        model: m3Root.calendarCells
                        delegate: Item {
                            required property var modelData
                            width: (calPopCard.width - 32) / 7
                            height: 32
                            Rectangle {
                                anchors.centerIn: parent; width: 30; height: 30; radius: 15
                                color: modelData.isToday ? m3Root.colPrimary : "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.day
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: modelData.isToday ? Font.Black : Font.DemiBold
                                    color: modelData.isToday ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                    opacity: modelData.isToday ? 1.0 : (modelData.curMonth ? 0.92 : 0.30)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 12. Material 3 Expressive App Launcher (Alt+Space / Dock Apps Button)
    // =========================================================================
    M3LauncherModal { m3Root: shellRef }

    // =========================================================================
    // 11. Material 3 Wallpaper Picker (GridView + Folder + Random + Apply)
    // =========================================================================
    PanelWindow {
        id: m3WallpaperWin
        visible: m3Root.wallpaperPickerOpen && !m3Root.fullscreenActive
        readonly property int targetW: 740
        readonly property int targetH: 480
        readonly property int targetX: Math.round((m3Root.sw - targetW) * 0.5)
        readonly property int targetY: Math.round((m3Root.sh - targetH) * 0.48)

        function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }

        x: targetX; y: targetY; width: targetW; height: targetH
        blurBehind: false
        color: "transparent"

        Timer {
            id: wpFocusTimer
            interval: 45
            repeat: false
            onTriggered: {
                if (m3Root.wallpaperPickerOpen) {
                    m3WallpaperWin.focusActivate()
                    wpCard.forceActiveFocus()
                    wpFocusRetryTimer.restart()
                }
            }
        }
        Timer {
            id: wpFocusRetryTimer
            interval: 120
            repeat: false
            onTriggered: {
                if (m3Root.wallpaperPickerOpen && !wpCard.activeFocus) {
                    m3WallpaperWin.focusActivate()
                    wpCard.forceActiveFocus()
                }
            }
        }

        Component.onCompleted: syncGeo()
        onTargetXChanged: syncGeo()
        onTargetYChanged: syncGeo()
        onTargetWChanged: syncGeo()
        onTargetHChanged: syncGeo()
        onVisibleChanged: {
            if (visible) {
                syncGeo()
                focusActivate()
                wpCard.forceActiveFocus()
                wpFocusTimer.restart()
            } else {
                wpFocusTimer.stop()
                wpFocusRetryTimer.stop()
            }
        }
        onWindowDeactivated: {
            if (m3Root.wallpaperPickerOpen) {
                m3Root.wallpaperClosedAt = Date.now()
                m3Root.wallpaperPickerOpen = false
            }
        }

        Rectangle {
            id: wpCard
            focus: true
            anchors.fill: parent
            radius: 28
            color: m3Root.colLayer1
            border.width: 1; border.color: m3Root.colLayer0Border
            clip: true

            Keys.onEscapePressed: {
                m3Root.wallpaperClosedAt = Date.now()
                m3Root.wallpaperPickerOpen = false
            }

            Column {
                anchors.fill: parent; anchors.margins: 18; spacing: 14

                Item {
                    width: parent.width; height: 38
                    Row {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                        Rectangle {
                            width: 34; height: 34; radius: 17; color: m3Root.colPrimaryContainer
                            Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 18; text: m3Root.hasSymbols ? "wallpaper" : "🖼"; color: m3Root.colPrimary }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; spacing: -1
                            Text { text: m3Root.tr("Wallpapers", "Hình nền"); font.family: "Segoe UI"; font.pixelSize: 16; font.weight: Font.Bold; color: m3Root.colOnLayer0 }
                            Text {
                                width: 320; elide: Text.ElideMiddle
                                text: (WallpaperService.directoryShort || m3Root.tr("Pictures", "Hình ảnh")) + " • " + ((WallpaperService.wallpapers || []).length) + m3Root.tr(" images", " ảnh")
                                font.family: "Segoe UI"; font.pixelSize: 11; color: m3Root.colOnLayer1
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                        Repeater {
                            model: [
                                { act: "folder", ic: "folder_open", fb: "📁" },
                                { act: "random", ic: "shuffle", fb: "🔀" },
                                { act: "refresh", ic: "refresh", fb: "↻" },
                                { act: "close", ic: "close", fb: "✕" }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: 32; height: 32; radius: 16
                                color: wpHdrMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 16; text: m3Root.hasSymbols ? modelData.ic : modelData.fb; color: m3Root.colOnLayer0 }
                                MouseArea {
                                    id: wpHdrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const act = modelData.act
                                        Qt.callLater(() => {
                                            if (act === "folder") WallpaperService.pickFolder()
                                            else if (act === "random") WallpaperService.nextRandomWallpaper()
                                            else if (act === "refresh") WallpaperService.refresh()
                                            else if (act === "close") { m3Root.wallpaperClosedAt = Date.now(); m3Root.wallpaperPickerOpen = false }
                                        })
                                    }
                                }
                            }
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: parent.height - 52

                    Column {
                        visible: (WallpaperService.wallpapers || []).length === 0
                        anchors.centerIn: parent; spacing: 12
                        Text { anchors.horizontalCenter: parent.horizontalCenter; font.family: m3Root.iconFontName; font.pixelSize: 38; text: m3Root.hasSymbols ? "photo_library" : "🖼"; color: m3Root.colOnLayer1; opacity: 0.7 }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: m3Root.tr("No wallpapers found in this folder", "Không tìm thấy hình nền trong thư mục này"); font.family: "Segoe UI"; font.pixelSize: 13; color: m3Root.colOnLayer1 }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 146; height: 36; radius: 18
                            color: m3Root.colPrimary
                            Text { anchors.centerIn: parent; text: m3Root.tr("Choose Folder", "Chọn thư mục"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: m3Root.colOnPrimary }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => WallpaperService.pickFolder()) }
                        }
                    }

                    GridView {
                        id: m3WpGridView
                        visible: (WallpaperService.wallpapers || []).length > 0
                        anchors.fill: parent
                        cellWidth: 230
                        cellHeight: 138
                        cacheBuffer: 420
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: WallpaperService.wallpapers || []

                        delegate: Item {
                            required property var modelData
                            readonly property bool isCurrent: WallpaperService.currentWallpaper === modelData.path
                            width: m3WpGridView.cellWidth
                            height: m3WpGridView.cellHeight

                            Rectangle {
                                anchors.fill: parent; anchors.margins: 5; radius: 16
                                color: m3Root.colLayer2
                                border.width: isCurrent ? 3 : (wpTileMa.containsMouse ? 2 : 1)
                                border.color: isCurrent ? m3Root.colPrimary : (wpTileMa.containsMouse ? m3Root.colSecondary : m3Root.colLayer0Border)
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    source: modelData.fileUrl || ""
                                    sourceSize: Qt.size(280, 160)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                    smooth: true
                                }

                                Rectangle {
                                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                                    height: 34
                                    gradient: Gradient {
                                        GradientStop { position: 0.0; color: "transparent" }
                                        GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.78) }
                                    }
                                    Text {
                                        anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; bottom: parent.bottom; bottomMargin: 6 }
                                        elide: Text.ElideRight
                                        text: modelData.name || ""
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                                        color: "#FFFFFF"
                                    }
                                }

                                Rectangle {
                                    visible: isCurrent
                                    anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 8
                                    width: 24; height: 24; radius: 12
                                    color: m3Root.colPrimary
                                    Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 15; text: m3Root.hasSymbols ? "check" : "✓"; color: m3Root.colOnPrimary }
                                }

                                MouseArea {
                                    id: wpTileMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const p = modelData.path || ""
                                        if (p !== "")
                                            Qt.callLater(() => WallpaperService.requestWallpaperChange(p))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 12. Extra Draggable Desktop Widgets (CookieClock, Calendar, Notes, Todo)
    // =========================================================================
    M3DraggableWidget {
        id: wCookieClock
        widgetKey: "cookieClock"
        widgetTitle: "Cookie Clock"
        defaultX: Math.round(m3Root.sw - 420 * m3Root.uiScale)
        defaultY: 50
        baseW: 184
        baseH: 184

        M3CookieClock {
            m3Root: shellRef
        }
    }

    Loader {
        active: m3Root.isWidgetShown("mondClock")
        sourceComponent: Component {
            M3DraggableWidget {
                id: wMondClock
                widgetKey: "mondClock"
                widgetTitle: "Mond Clock"
                defaultX: Math.round((m3Root.sw - 540 * m3Root.uiScale) * 0.5)
                defaultY: 74
                baseW: 540
                baseH: 156

                M3MondClock {
                    m3Root: shellRef
                }
            }
        }
    }

    Loader {
        active: m3Root.isWidgetShown("flipClock")
        sourceComponent: Component {
            M3DraggableWidget {
                id: wFlipClock
                widgetKey: "flipClock"
                widgetTitle: "Flip Clock"
                defaultX: Math.round((m3Root.sw - 344 * m3Root.uiScale) * 0.5)
                defaultY: 248
                baseW: ConfigStore.boolValue("m3.clock.flip.showSeconds", false) ? 464 : 344
                baseH: 152

                M3FlipClock {
                    id: m3FlipInner
                    m3Root: shellRef
                    onWidthChanged: wFlipClock.baseW = width
                }
            }
        }
    }

    Loader {
        active: m3Root.isWidgetShown("modularClock")
        sourceComponent: Component {
            M3DraggableWidget {
                id: wModularClock
                widgetKey: "modularClock"
                widgetTitle: "ModularClocks"
                defaultX: Math.round((m3Root.sw - 400 * m3Root.uiScale) * 0.5)
                defaultY: 160
                baseW: 400
                baseH: 224

                M3ModularClock {
                    m3Root: shellRef
                }
            }
        }
    }

    Loader {
        active: m3Root.isWidgetShown("calendar")
        sourceComponent: Component {
            M3DraggableWidget {
                id: wCalendar
                widgetKey: "calendar"
                widgetTitle: "Calendar"
                defaultX: Math.round(310 * m3Root.uiScale)
                defaultY: 50
                baseW: 276
                baseH: 260

                Rectangle {
                    width: 276; height: 260; radius: 28
                    color: Qt.rgba(wCalendar.pal.layer1.r, wCalendar.pal.layer1.g, wCalendar.pal.layer1.b, 0.78)
                    border.width: 1; border.color: wCalendar.pal.border

                    Column {
                        anchors.fill: parent; anchors.margins: 16; spacing: 8
                        Item {
                            width: parent.width; height: 26
                            Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(new Date(m3Root.calYear, m3Root.calMonth, 1), "MMMM yyyy"); font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: wCalendar.pal.onLayer0 }
                            Row {
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                                Rectangle { width: 24; height: 24; radius: 12; color: wCalendar.pal.layer2; Text { anchors.centerIn: parent; text: "‹"; color: wCalendar.pal.onLayer0; font.weight: Font.Bold } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (m3Root.calMonth === 0) { m3Root.calMonth = 11; m3Root.calYear -= 1 } else m3Root.calMonth -= 1 } } }
                                Rectangle { width: 24; height: 24; radius: 12; color: wCalendar.pal.layer2; Text { anchors.centerIn: parent; text: "›"; color: wCalendar.pal.onLayer0; font.weight: Font.Bold } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (m3Root.calMonth === 11) { m3Root.calMonth = 0; m3Root.calYear += 1 } else m3Root.calMonth += 1 } } }
                            }
                        }
                        Grid {
                            width: parent.width; columns: 7; rowSpacing: 4; columnSpacing: 2
                            Repeater {
                                model: ["M", "T", "W", "T", "F", "S", "S"]
                                delegate: Text { required property string modelData; width: (parent.width - 12) / 7; horizontalAlignment: Text.AlignHCenter; text: modelData; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: wCalendar.pal.primary }
                            }
                            Repeater {
                                model: m3Root.calendarCells
                                delegate: Rectangle {
                                    required property var modelData
                                    width: (parent.width - 12) / 7; height: 25; radius: 12
                                    color: modelData.isToday ? wCalendar.pal.primary : "transparent"
                                    Text { anchors.centerIn: parent; text: String(modelData.day); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: modelData.isToday ? Font.Bold : Font.Normal; color: modelData.isToday ? wCalendar.pal.onPrimary : wCalendar.pal.onLayer0; opacity: modelData.curMonth ? 1.0 : 0.35 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Loader {
        active: m3Root.isWidgetShown("notes")
        sourceComponent: Component {
            M3DraggableWidget {
                id: m3NotesWidget
                widgetKey: "notes"
                widgetTitle: "Quick Notes"
                allowFocus: true
                defaultX: Math.round(310 * m3Root.uiScale)
                defaultY: Math.round(330 * m3Root.uiScale)
                baseW: 276
                baseH: 210

                Rectangle {
                    width: 276; height: 210; radius: 28
                    color: Qt.rgba(m3NotesWidget.pal.layer1.r, m3NotesWidget.pal.layer1.g, m3NotesWidget.pal.layer1.b, 0.78)
                    border.width: 1; border.color: m3NotesWidget.pal.border

                    Column {
                        anchors.fill: parent; anchors.margins: 16; spacing: 8
                        Row {
                            spacing: 8
                            Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "sticky_note_2" : "📝"; color: m3NotesWidget.pal.primary }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: "Quick Notes"; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: m3NotesWidget.pal.onLayer0 }
                        }
                        Rectangle {
                            width: parent.width; height: parent.height - 32; radius: 16; color: m3NotesWidget.pal.layer0; clip: true
                            border.width: m3NotesEdit.activeFocus ? 1 : 0; border.color: m3NotesWidget.pal.primary

                            MouseArea {
                                anchors.fill: parent
                                z: 2
                                cursorShape: Qt.IBeamCursor
                                onPressed: mouse => {
                                    mouse.accepted = false
                                    m3NotesWidget.focusActivate()
                                    m3NotesEdit.forceActiveFocus()
                                }
                            }

                            TextEdit {
                                id: m3NotesEdit
                                anchors.fill: parent; anchors.margins: 10
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                activeFocusOnPress: true
                                font.family: "Segoe UI"; font.pixelSize: 12; color: m3NotesWidget.pal.onLayer0
                                text: ConfigStore.stringValue("m3.notes.text", "")
                                onTextChanged: ConfigStore.set("m3.notes.text", text)
                                Text { visible: parent.text === ""; text: "Click to write..."; font.family: "Segoe UI"; font.pixelSize: 12; color: m3NotesWidget.pal.onLayer1; opacity: 0.5 }
                            }
                        }
                    }
                }
            }
        }
    }

    Loader {
        active: m3Root.isWidgetShown("todo")
        sourceComponent: Component {
            M3DraggableWidget {
                id: wTodo
                widgetKey: "todo"
                widgetTitle: "Todo & Pomodoro"
                defaultX: Math.round(310 * m3Root.uiScale)
                defaultY: Math.round(560 * m3Root.uiScale)
                baseW: 276
                baseH: 240

                Rectangle {
                    width: 276; height: 240; radius: 28
                    color: Qt.rgba(wTodo.pal.layer1.r, wTodo.pal.layer1.g, wTodo.pal.layer1.b, 0.78)
                    border.width: 1; border.color: wTodo.pal.border

                    Column {
                        anchors.fill: parent; anchors.margins: 16; spacing: 8
                        Item {
                            width: parent.width; height: 26
                            Row {
                                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                                Text { anchors.verticalCenter: parent.verticalCenter; font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "checklist" : "☑"; color: wTodo.pal.primary }
                                Text { anchors.verticalCenter: parent.verticalCenter; text: "Todo (" + m3Root.m3Todos.length + ")"; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: wTodo.pal.onLayer0 }
                            }
                            Rectangle {
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                width: 72; height: 24; radius: 12; color: m3Root.pomoRunning ? wTodo.pal.primary : wTodo.pal.layer2
                                Text { anchors.centerIn: parent; text: m3Root.fmtPomo(m3Root.pomoSeconds); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: m3Root.pomoRunning ? wTodo.pal.onPrimary : wTodo.pal.onLayer0 }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.pomoRunning = !m3Root.pomoRunning }
                            }
                        }
                        ListView {
                            width: parent.width; height: parent.height - 34; spacing: 5; clip: true
                            model: m3Root.m3Todos
                            Text { visible: m3Root.m3Todos.length === 0; anchors.centerIn: parent; text: "Add tasks in Control Center"; font.family: "Segoe UI"; font.pixelSize: 11; color: wTodo.pal.onLayer1; opacity: 0.7 }
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                width: ListView.view.width; height: 32; radius: 12; color: wTodo.pal.layer2
                                Row {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                                    Rectangle {
                                        width: 16; height: 16; radius: 8; anchors.verticalCenter: parent.verticalCenter
                                        color: modelData.done ? wTodo.pal.primary : "transparent"; border.width: 2; border.color: wTodo.pal.primary
                                        Text { visible: !!modelData.done; anchors.centerIn: parent; text: "✓"; font.pixelSize: 9; font.weight: Font.Bold; color: wTodo.pal.onPrimary }
                                        MouseArea { anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor; onClicked: m3Root.toggleTodo(index) }
                                    }
                                    Text { width: parent.width - 26; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: modelData.text || ""; font.family: "Segoe UI"; font.pixelSize: 11; font.strikeout: !!modelData.done; color: wTodo.pal.onLayer0; opacity: modelData.done ? 0.5 : 1.0 }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 13. Material 3 Expressive Overlays (On-demand lazy popups + OSD/Toasts/Corners)
    // =========================================================================
    Loader { active: m3Root.sessionScreenOpen; sourceComponent: Component { M3SessionScreen { m3Root: shellRef } } }
    Loader { active: m3Root.mediaPopupOpen; sourceComponent: Component { M3MediaPopup { m3Root: shellRef } } }
    Loader { active: m3Root.clipboardPopupOpen; sourceComponent: Component { M3ClipboardPopup { m3Root: shellRef } } }
    Loader { active: m3Root.trayPopupOpen; sourceComponent: Component { M3TrayPopup { m3Root: shellRef } } }
    Loader { active: m3Root.colorModalOpen; sourceComponent: Component { M3WidgetColorModal { m3Root: shellRef } } }
    Loader { active: m3Root.settingsModalOpen; sourceComponent: Component { M3SettingsModal { m3Root: shellRef } } }
    Loader { active: m3Root.presetStoreMounted; sourceComponent: Component { M3PresetStoreModal { m3Root: shellRef } } }
    Loader { active: m3Root.dockMenuMounted; sourceComponent: Component { M3DockMenuPopup { m3Root: shellRef } } }
    Loader { active: m3Root.previewMounted; sourceComponent: Component { M3DockPreviewPopup { m3Root: shellRef } } }
    M3OsdPopup { m3Root: shellRef }
    M3NotifPopup { m3Root: shellRef }
    M3ScreenCorners { m3Root: shellRef }
    Loader {
        id: m3ExtraCardsLoader
        function tryLoad() {
            if (status !== Loader.Null || !m3Root.themeHub) return
            setSource("qrc:/qml/DockExtraCards.qml", {
                "themeHub": m3Root.themeHub,
                "dockWindow": m3Root.unifiedBarDock ? m3BarWin : m3DockWin,
                "fullscreenActive": m3Root.fullscreenActive
            })
        }
        Component.onCompleted: tryLoad()
        Connections {
            target: m3Root
            function onThemeHubChanged() { m3ExtraCardsLoader.tryLoad() }
        }
    }
    Binding {
        target: m3ExtraCardsLoader.item
        property: "dockWindow"
        value: m3Root.unifiedBarDock ? m3BarWin : m3DockWin
        when: !!m3ExtraCardsLoader.item
    }
    Binding {
        target: m3ExtraCardsLoader.item
        property: "fullscreenActive"
        value: m3Root.fullscreenActive
        when: !!m3ExtraCardsLoader.item
    }
    Loader {
        id: m3DropShelfLoader
        function tryLoad() {
            if (status !== Loader.Null || !m3Root.themeHub) return
            setSource("qrc:/qml/DropShelfBookshelf.qml", {
                "themeHub": m3Root.themeHub,
                "dockWindow": m3Root.unifiedBarDock ? m3BarWin : m3DockWin,
                "fullscreenActive": m3Root.fullscreenActive
            })
        }
        Component.onCompleted: tryLoad()
        Connections {
            target: m3Root
            function onThemeHubChanged() { m3DropShelfLoader.tryLoad() }
        }
    }
    Binding {
        target: m3DropShelfLoader.item
        property: "dockWindow"
        value: m3Root.unifiedBarDock ? m3BarWin : m3DockWin
        when: !!m3DropShelfLoader.item
    }
    Binding {
        target: m3DropShelfLoader.item
        property: "fullscreenActive"
        value: m3Root.fullscreenActive
        when: !!m3DropShelfLoader.item
    }
    Loader { active: m3Root.handlesAltTab && !!SystemControl.customAltTabEnabled; sourceComponent: Component { M3SlantedAltTab { m3Root: shellRef } } }
    Loader { active: m3Root.handlesDesktopMenu; sourceComponent: Component { M3DesktopMenuPopup { m3Root: shellRef } } }
}
