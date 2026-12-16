import QtQuick
import Quickshell
import SekaiDesk

// #8: DockTimerCard (Timer / Stopwatch / Pomodoro with persistent running ticker)
//     & DockFilesCard (Quick Folder Stack for Downloads / Desktop / Pictures / Documents)
Item {
    id: cardsRoot
    visible: false

    required property var themeHub
    required property var dockWindow
    property bool fullscreenActive: false
    property int anchorScreenX: -1
    property int anchorScreenY: -1

    readonly property bool isM3: !!(themeHub && themeHub.activePresetId === "material-you")
    readonly property color cCard: isM3 ? "#131722" : (themeHub ? themeHub.phoneCardBg : "#FFFFFF")
    readonly property color cScreen: isM3 ? "#181E2C" : (themeHub ? themeHub.phoneScreenBg : "#F3F6FD")
    readonly property color cPill: isM3 ? "#222A3B" : (themeHub ? themeHub.phonePillBg : "#F1F5F9")
    readonly property color cBorder: isM3 ? "#334155" : (themeHub ? themeHub.phoneBorder : "#1A1B2E")
    readonly property color cInk: isM3 ? "#F8FAFC" : (themeHub ? themeHub.phoneInk : "#1A1B2E")
    readonly property color cMuted: isM3 ? "#94A3B8" : (themeHub ? themeHub.phoneMutedInk : "#64748B")
    readonly property color cHover: isM3 ? "#2B354A" : (themeHub ? themeHub.hoverTint : "#E0F2FE")
    readonly property color cAccentA: themeHub ? themeHub.accentA : "#86EFAC"
    readonly property color cAccentB: themeHub ? themeHub.accentB : "#7DD3FC"
    function loc(enTxt, viTxt) { return themeHub ? themeHub.tr(enTxt, viTxt) : enTxt }

    property bool timerOpen: false
    property bool filesOpen: false

    // =========================================================================
    // Persistent Timer / Stopwatch / Pomodoro State
    // =========================================================================
    property string timerTab: "timer" // "timer" | "stopwatch" | "pomodoro"
    property int timerPresetSec: 300
    property real timerLeft: 300
    property bool timerRunning: false
    property bool timerPaused: false

    property real swElapsed: 0
    property bool swRunning: false
    property var swLaps: []

    property int pomWorkMin: 25
    property int pomShortMin: 5
    property int pomLongMin: 15
    property int pomRounds: 4
    property string pomPhase: "focus" // "focus" | "short" | "long"
    property int pomRound: 1
    property real pomLeft: 25 * 60
    property bool pomRunning: false

    readonly property bool anyTimerActive: timerRunning || swRunning || pomRunning
    readonly property string timerBadgeText: {
        if (timerRunning)
            return fmtClock(timerLeft, false)
        if (pomRunning)
            return fmtClock(pomLeft, false)
        if (swRunning)
            return fmtClock(swElapsed, false)
        return ""
    }

    function fmtClock(sec, showTenths) {
        const s = Math.max(0, sec)
        const whole = Math.floor(s)
        const h = Math.floor(whole / 3600)
        const m = Math.floor((whole % 3600) / 60)
        const r = whole % 60
        const pad2 = n => (n < 10 ? "0" + n : "" + n)
        if (showTenths) {
            const tenth = Math.floor((s - whole) * 10)
            return (h > 0 ? (h + ":") : "") + pad2(m) + ":" + pad2(r) + "." + tenth
        }
        return h > 0 ? (h + ":" + pad2(m) + ":" + pad2(r)) : (pad2(m) + ":" + pad2(r))
    }

    function toggleTimer() {
        if (timerRunning) {
            timerRunning = false
            timerPaused = true
        } else {
            if (timerLeft <= 0.1)
                timerLeft = timerPresetSec
            timerRunning = true
            timerPaused = false
        }
    }

    function resetTimer() {
        timerRunning = false
        timerPaused = false
        timerLeft = timerPresetSec
    }

    function setPomPhaseDuration(ph) {
        pomPhase = ph
        if (ph === "short")
            pomLeft = pomShortMin * 60
        else if (ph === "long")
            pomLeft = pomLongMin * 60
        else
            pomLeft = pomWorkMin * 60
    }

    Timer {
        interval: 100
        repeat: true
        running: cardsRoot.anyTimerActive
        onTriggered: {
            if (cardsRoot.timerRunning) {
                cardsRoot.timerLeft = Math.max(0, cardsRoot.timerLeft - 0.1)
                if (cardsRoot.timerLeft <= 0.01) {
                    cardsRoot.timerRunning = false
                    cardsRoot.timerPaused = false
                    cardsRoot.timerOpen = true
                    NotificationService.emitTestNotification()
                }
            }
            if (cardsRoot.swRunning) {
                cardsRoot.swElapsed += 0.1
            }
            if (cardsRoot.pomRunning) {
                cardsRoot.pomLeft = Math.max(0, cardsRoot.pomLeft - 0.1)
                if (cardsRoot.pomLeft <= 0.01) {
                    if (cardsRoot.pomPhase === "focus") {
                        if (cardsRoot.pomRound >= cardsRoot.pomRounds) {
                            cardsRoot.pomRound = 1
                            cardsRoot.setPomPhaseDuration("long")
                        } else {
                            cardsRoot.setPomPhaseDuration("short")
                        }
                    } else {
                        cardsRoot.pomRound += 1
                        cardsRoot.setPomPhaseDuration("focus")
                    }
                    cardsRoot.pomRunning = false
                    cardsRoot.timerOpen = true
                }
            }
        }
    }

    function cardAnchorX(w) {
        const scrW = (cardsRoot.themeHub && cardsRoot.themeHub.screenW > 0) ? cardsRoot.themeHub.screenW : 1920
        if (cardsRoot.dockWindow) {
            if (cardsRoot.dockWindow.isLeft)
                return Math.min(scrW - w - 12, cardsRoot.dockWindow.x + cardsRoot.dockWindow.width + 8)
            if (cardsRoot.dockWindow.isRight)
                return Math.max(12, cardsRoot.dockWindow.x - w - 8)
        }
        if (cardsRoot.anchorScreenX >= 0)
            return Math.max(12, Math.min(scrW - w - 12, Math.round(cardsRoot.anchorScreenX - w * 0.5)))
        return Math.max(12, Math.min(scrW - w - 12, Math.round((scrW - w) * 0.5)))
    }

    function cardAnchorY(h) {
        const scrH = (cardsRoot.themeHub && cardsRoot.themeHub.screenH > 0) ? cardsRoot.themeHub.screenH : 1080
        if (cardsRoot.dockWindow) {
            if (cardsRoot.dockWindow.isTop)
                return Math.min(scrH - h - 12, cardsRoot.dockWindow.y + cardsRoot.dockWindow.height + 8)
            if (cardsRoot.dockWindow.isVertical) {
                if (cardsRoot.anchorScreenY >= 0)
                    return Math.max(12, Math.min(scrH - h - 12, Math.round(cardsRoot.anchorScreenY - h * 0.5)))
                return Math.max(12, Math.min(scrH - h - 12, Math.round((scrH - h) * 0.5)))
            }
            return Math.max(12, cardsRoot.dockWindow.y - h + (cardsRoot.isM3 ? 12 : 6))
        }
        return Math.max(12, Math.min(scrH - h - 12, Math.round((scrH - h) * 0.5)))
    }

    // =========================================================================
    // 1) DockTimerCard Window
    // =========================================================================
    PanelWindow {
        id: timerWin
        visible: cardsRoot.timerOpen && !cardsRoot.fullscreenActive
        clickThrough: false
        color: "transparent"

        readonly property int cardShadow: cardsRoot.isM3 ? 0 : 4
        property double openedAt: 0

        width: 356 + cardShadow
        height: 304 + cardShadow
        x: cardsRoot.cardAnchorX(width)
        y: cardsRoot.cardAnchorY(height)
        function syncGeo() { setPanelGeometry(x, y, width, height) }
        Component.onCompleted: syncGeo()
        onXChanged: if (visible) syncGeo()
        onYChanged: if (visible) syncGeo()

        onVisibleChanged: {
            if (visible) {
                syncGeo()
                openedAt = Date.now()
                if (cardsRoot.pomRunning)
                    cardsRoot.timerTab = "pomodoro"
                else if (cardsRoot.swRunning)
                    cardsRoot.timerTab = "stopwatch"
                else if (cardsRoot.timerRunning)
                    cardsRoot.timerTab = "timer"
                focusActivate()
            }
        }

        Timer {
            interval: 60
            repeat: true
            running: timerWin.visible
            onTriggered: {
                if ((Date.now() - timerWin.openedAt) > 220 && timerWin.isPointerOutsideAndPressed())
                    cardsRoot.timerOpen = false
            }
        }

        Rectangle {
            visible: timerWin.cardShadow > 0
            x: timerWin.cardShadow; y: timerWin.cardShadow
            width: timerWin.width - timerWin.cardShadow
            height: timerWin.height - timerWin.cardShadow
            radius: 18; color: "#1A1B2E"
        }

        Rectangle {
            width: timerWin.width - timerWin.cardShadow
            height: timerWin.height - timerWin.cardShadow
            radius: 18; color: cardsRoot.cCard
            border.width: cardsRoot.isM3 ? 1 : 2.5; border.color: cardsRoot.cBorder

            Rectangle {
                anchors.fill: parent; anchors.margins: cardsRoot.isM3 ? 1 : 3; radius: 15
                color: cardsRoot.cScreen

                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 10

                    // Tabs row
                    Row {
                        width: parent.width; spacing: 6
                        Repeater {
                            model: [
                                { id: "timer",     en: "Timer",     vi: "Hẹn giờ" },
                                { id: "stopwatch", en: "Stopwatch", vi: "Bấm giờ" },
                                { id: "pomodoro",  en: "Pomodoro",  vi: "Pomodoro" }
                            ]
                            delegate: Rectangle {
                                id: timerTabBtn
                                required property var modelData
                                readonly property bool sel: cardsRoot.timerTab === modelData.id
                                width: (parent.width - 12) / 3; height: 32; radius: 10
                                color: sel ? cardsRoot.cAccentA : (tTabMa.containsMouse ? cardsRoot.cHover : cardsRoot.cCard)
                                border.width: cardsRoot.isM3 ? 1 : 2; border.color: (sel || tTabMa.containsMouse) ? cardsRoot.cAccentA : cardsRoot.cBorder
                                Text {
                                    anchors.centerIn: parent; text: cardsRoot.loc(modelData.en, modelData.vi)
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black
                                    color: (sel || (!cardsRoot.isM3 && tTabMa.containsMouse)) ? "#1A1B2E" : cardsRoot.cInk
                                }
                                MouseArea {
                                    id: tTabMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: cardsRoot.timerTab = modelData.id
                                }
                            }
                        }
                    }

                    // --- TAB A: COUNTDOWN TIMER ---
                    Column {
                        visible: cardsRoot.timerTab === "timer"
                        width: parent.width; spacing: 12

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: cardsRoot.fmtClock(cardsRoot.timerLeft, false)
                            font.family: "Consolas"; font.pixelSize: 48; font.weight: Font.Black
                            color: cardsRoot.timerRunning ? cardsRoot.cInk : cardsRoot.cMuted
                        }

                        // Progress Bar
                        Rectangle {
                            width: parent.width; height: 10; radius: 5
                            color: cardsRoot.cPill; border.width: 1; border.color: cardsRoot.cBorder
                            Rectangle {
                                x: 2; y: 2; height: 6; radius: 3
                                width: Math.max(0, (parent.width - 4) * Math.min(1, cardsRoot.timerPresetSec > 0 ? (cardsRoot.timerLeft / cardsRoot.timerPresetSec) : 0))
                                color: cardsRoot.cAccentB
                            }
                        }

                        // Quick presets
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 6
                            Repeater {
                                model: [1, 5, 10, 15, 25, 45]
                                delegate: Rectangle {
                                    required property int modelData
                                    readonly property bool act: cardsRoot.timerPresetSec === modelData * 60
                                    width: 48; height: 28; radius: 9
                                    color: act ? cardsRoot.cAccentB : cardsRoot.cCard
                                    border.width: 1; border.color: act ? cardsRoot.cAccentB : cardsRoot.cBorder
                                    Text { anchors.centerIn: parent; text: modelData + cardsRoot.loc("m", "p"); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Black; color: act ? "#1A1B2E" : cardsRoot.cInk }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            cardsRoot.timerRunning = false
                                            cardsRoot.timerPaused = false
                                            cardsRoot.timerPresetSec = modelData * 60
                                            cardsRoot.timerLeft = cardsRoot.timerPresetSec
                                        }
                                    }
                                }
                            }
                        }

                        // Action buttons
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                            Rectangle {
                                width: 126; height: 38; radius: 12
                                color: cardsRoot.timerRunning ? "#FDE68A" : cardsRoot.cAccentA
                                border.width: cardsRoot.isM3 ? 0 : 2; border.color: "#1A1B2E"
                                Text {
                                    anchors.centerIn: parent
                                    text: cardsRoot.timerRunning
                                        ? cardsRoot.loc("❚❚ PAUSE", "❚❚ TẠM DỪNG")
                                        : (cardsRoot.timerPaused ? cardsRoot.loc("▶ RESUME", "▶ TIẾP TỤC") : cardsRoot.loc("▶ START", "▶ BẮT ĐẦU"))
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: "#1A1B2E"
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cardsRoot.toggleTimer() }
                            }
                            Rectangle {
                                width: 76; height: 38; radius: 12; color: cardsRoot.cCard; border.width: 1.5; border.color: cardsRoot.cBorder
                                Text { anchors.centerIn: parent; text: cardsRoot.loc("+1m", "+1p"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: cardsRoot.cInk }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        cardsRoot.timerLeft += 60
                                        if (!cardsRoot.timerRunning)
                                            cardsRoot.timerPresetSec = Math.round(cardsRoot.timerLeft)
                                    }
                                }
                            }
                            Rectangle {
                                width: 76; height: 38; radius: 12; color: "#FFE4E6"; border.width: cardsRoot.isM3 ? 0 : 2; border.color: "#1A1B2E"
                                Text { anchors.centerIn: parent; text: cardsRoot.loc("RESET", "ĐẶT LẠI"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: "#1A1B2E" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cardsRoot.resetTimer() }
                            }
                        }
                    }

                    // --- TAB B: STOPWATCH ---
                    Column {
                        visible: cardsRoot.timerTab === "stopwatch"
                        width: parent.width; spacing: 10

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: cardsRoot.fmtClock(cardsRoot.swElapsed, true)
                            font.family: "Consolas"; font.pixelSize: 44; font.weight: Font.Black
                            color: cardsRoot.swRunning ? cardsRoot.cInk : cardsRoot.cMuted
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                            Rectangle {
                                width: 120; height: 36; radius: 11
                                color: cardsRoot.swRunning ? "#FDE68A" : cardsRoot.cAccentA
                                border.width: cardsRoot.isM3 ? 0 : 2; border.color: "#1A1B2E"
                                Text { anchors.centerIn: parent; text: cardsRoot.swRunning ? cardsRoot.loc("❚❚ PAUSE", "❚❚ TẠM DỪNG") : cardsRoot.loc("▶ START", "▶ BẮT ĐẦU"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: "#1A1B2E" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cardsRoot.swRunning = !cardsRoot.swRunning }
                            }
                            Rectangle {
                                width: 78; height: 36; radius: 11; color: cardsRoot.cCard; border.width: 1.5; border.color: cardsRoot.cBorder
                                Text { anchors.centerIn: parent; text: cardsRoot.loc("LAP", "VÒNG"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: cardsRoot.cInk }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (cardsRoot.swElapsed <= 0.05)
                                            return
                                        const nxt = cardsRoot.swLaps.slice()
                                        nxt.unshift("#" + (nxt.length + 1) + "  " + cardsRoot.fmtClock(cardsRoot.swElapsed, true))
                                        if (nxt.length > 10) nxt.length = 10
                                        cardsRoot.swLaps = nxt
                                    }
                                }
                            }
                            Rectangle {
                                width: 78; height: 36; radius: 11; color: "#FFE4E6"; border.width: cardsRoot.isM3 ? 0 : 2; border.color: "#1A1B2E"
                                Text { anchors.centerIn: parent; text: cardsRoot.loc("RESET", "ĐẶT LẠI"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: "#1A1B2E" }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { cardsRoot.swRunning = false; cardsRoot.swElapsed = 0; cardsRoot.swLaps = [] }
                                }
                            }
                        }

                        Flickable {
                            width: parent.width; height: 96
                            contentWidth: width; contentHeight: lapCol.implicitHeight
                            clip: true
                            Column {
                                id: lapCol; width: parent.width; spacing: 4
                                Text {
                                    visible: cardsRoot.swLaps.length === 0
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: cardsRoot.loc("Press LAP to record split times", "Nhấn VÒNG để ghi lại mốc thời gian")
                                    font.family: "Segoe UI"; font.pixelSize: 11; color: cardsRoot.cMuted
                                }
                                Repeater {
                                    model: cardsRoot.swLaps
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: lapCol.width; height: 24; radius: 8
                                        color: cardsRoot.cCard; border.width: 1; border.color: cardsRoot.cBorder
                                        Text { anchors.centerIn: parent; text: modelData; font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: cardsRoot.cInk }
                                    }
                                }
                            }
                        }
                    }

                    // --- TAB C: POMODORO ---
                    Column {
                        visible: cardsRoot.timerTab === "pomodoro"
                        width: parent.width; spacing: 10

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 6
                            Repeater {
                                model: [
                                    { id: "focus", en: "Focus 25m", vi: "Tập trung 25p" },
                                    { id: "short", en: "Short 5m",  vi: "Nghỉ ngắn 5p" },
                                    { id: "long",  en: "Long 15m",  vi: "Nghỉ dài 15p" }
                                ]
                                delegate: Rectangle {
                                    id: pomPhaseBtn
                                    required property var modelData
                                    readonly property bool sel: cardsRoot.pomPhase === modelData.id
                                    width: 96; height: 26; radius: 9
                                    color: sel ? cardsRoot.cAccentB : cardsRoot.cCard
                                    border.width: 1; border.color: sel ? cardsRoot.cAccentB : cardsRoot.cBorder
                                    Text { anchors.centerIn: parent; text: cardsRoot.loc(modelData.en, modelData.vi); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Black; color: sel ? "#1A1B2E" : cardsRoot.cInk }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: { cardsRoot.pomRunning = false; cardsRoot.setPomPhaseDuration(modelData.id) }
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: cardsRoot.fmtClock(cardsRoot.pomLeft, false)
                            font.family: "Consolas"; font.pixelSize: 48; font.weight: Font.Black
                            color: cardsRoot.pomRunning ? cardsRoot.cInk : cardsRoot.cMuted
                        }

                        // Round diamonds
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                            Repeater {
                                model: cardsRoot.pomRounds
                                delegate: Rectangle {
                                    required property int index
                                    width: 12; height: 12; rotation: 45; radius: 2
                                    color: (index + 1) <= cardsRoot.pomRound ? cardsRoot.cAccentA : cardsRoot.cPill
                                    border.width: 1; border.color: cardsRoot.cBorder
                                }
                            }
                        }

                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 8
                            Rectangle {
                                width: 148; height: 38; radius: 12
                                color: cardsRoot.pomRunning ? "#FDE68A" : cardsRoot.cAccentA
                                border.width: cardsRoot.isM3 ? 0 : 2; border.color: "#1A1B2E"
                                Text { anchors.centerIn: parent; text: cardsRoot.pomRunning ? cardsRoot.loc("❚❚ PAUSE FOCUS", "❚❚ TẠM DỪNG") : cardsRoot.loc("▶ START FOCUS", "▶ TẬP TRUNG"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: "#1A1B2E" }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cardsRoot.pomRunning = !cardsRoot.pomRunning }
                            }
                            Rectangle {
                                width: 92; height: 38; radius: 12; color: "#FFE4E6"; border.width: cardsRoot.isM3 ? 0 : 2; border.color: "#1A1B2E"
                                Text { anchors.centerIn: parent; text: cardsRoot.loc("RESET", "ĐẶT LẠI"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: "#1A1B2E" }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: { cardsRoot.pomRunning = false; cardsRoot.pomRound = 1; cardsRoot.setPomPhaseDuration("focus") }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // 2) DockFilesCard Window (Quick Folder Stack)
    // =========================================================================
    PanelWindow {
        id: filesWin
        visible: cardsRoot.filesOpen && !cardsRoot.fullscreenActive
        clickThrough: false
        color: "transparent"

        readonly property int cardShadow: cardsRoot.isM3 ? 0 : 4
        property double openedAt: 0
        property string activePlace: "downloads"
        property string currentFolderPath: ""
        property var trail: []
        property string viewMode: "grid" // "grid" | "list"
        property string searchQuery: ""
        property var allFiles: []

        readonly property var filteredFiles: {
            const q = searchQuery.trim().toLowerCase()
            if (q === "")
                return allFiles || []
            const out = []
            for (let i = 0; i < allFiles.length; ++i) {
                const it = allFiles[i]
                if (String(it.name || "").toLowerCase().indexOf(q) >= 0)
                    out.push(it)
            }
            return out
        }

        function loadPlace(place) {
            activePlace = place
            trail = []
            currentFolderPath = WindowTracker.resolveFolderPath(place)
            allFiles = WindowTracker.listFolderFiles(currentFolderPath, 60)
        }

        function enterFolder(folderPath) {
            trail = trail.concat([currentFolderPath])
            currentFolderPath = folderPath
            allFiles = WindowTracker.listFolderFiles(currentFolderPath, 60)
        }

        function goBack() {
            if (trail.length === 0)
                return
            currentFolderPath = trail[trail.length - 1]
            trail = trail.slice(0, -1)
            allFiles = WindowTracker.listFolderFiles(currentFolderPath, 60)
        }

        width: 492 + cardShadow
        height: 416 + cardShadow
        x: cardsRoot.cardAnchorX(width)
        y: cardsRoot.cardAnchorY(height)
        function syncGeo() { setPanelGeometry(x, y, width, height) }
        Component.onCompleted: syncGeo()
        onXChanged: if (visible) syncGeo()
        onYChanged: if (visible) syncGeo()

        onVisibleChanged: {
            if (visible) {
                syncGeo()
                openedAt = Date.now()
                loadPlace(activePlace)
                focusActivate()
            }
        }

        Timer {
            interval: 60
            repeat: true
            running: filesWin.visible
            onTriggered: {
                if ((Date.now() - filesWin.openedAt) > 220 && filesWin.isPointerOutsideAndPressed())
                    cardsRoot.filesOpen = false
            }
        }

        Rectangle {
            visible: filesWin.cardShadow > 0
            x: filesWin.cardShadow; y: filesWin.cardShadow
            width: filesWin.width - filesWin.cardShadow
            height: filesWin.height - filesWin.cardShadow
            radius: 18; color: "#1A1B2E"
        }

        Rectangle {
            width: filesWin.width - filesWin.cardShadow
            height: filesWin.height - filesWin.cardShadow
            radius: 18; color: cardsRoot.cCard
            border.width: cardsRoot.isM3 ? 1 : 2.5; border.color: cardsRoot.cBorder

            Rectangle {
                anchors.fill: parent; anchors.margins: cardsRoot.isM3 ? 1 : 3; radius: 15
                color: cardsRoot.cScreen

                Column {
                    anchors.fill: parent; anchors.margins: 12; spacing: 8

                    // Header row: Back button + Title/Path + View toggle + Refresh
                    Item {
                        width: parent.width; height: 30
                        Row {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                            Rectangle {
                                visible: filesWin.trail.length > 0
                                width: (cardsRoot.themeHub && cardsRoot.themeHub.isVi) ? 72 : 54; height: 26; radius: 9; color: cardsRoot.cCard; border.width: 1; border.color: cardsRoot.cBorder
                                Text { anchors.centerIn: parent; text: cardsRoot.loc("← Back", "← Quay lại"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Black; color: cardsRoot.cInk }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: filesWin.goBack() }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: (cardsRoot.themeHub && cardsRoot.themeHub.isVi) ? 224 : 250; elide: Text.ElideMiddle
                                text: filesWin.currentFolderPath !== "" ? filesWin.currentFolderPath : cardsRoot.loc("Files", "Tệp tin")
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; color: cardsRoot.cInk
                            }
                        }

                        Row {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                            Rectangle {
                                width: (cardsRoot.themeHub && cardsRoot.themeHub.isVi) ? 72 : 52; height: 26; radius: 9
                                color: cardsRoot.cAccentB; border.width: cardsRoot.isM3 ? 0 : 1.5; border.color: "#1A1B2E"
                                Text { anchors.centerIn: parent; text: filesWin.viewMode === "grid" ? cardsRoot.loc("GRID", "LƯỚI") : cardsRoot.loc("LIST", "DANH SÁCH"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Black; color: "#1A1B2E" }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: filesWin.viewMode = (filesWin.viewMode === "grid" ? "list" : "grid")
                                }
                            }
                            Rectangle {
                                width: 28; height: 26; radius: 9; color: cardsRoot.cCard; border.width: 1; border.color: cardsRoot.cBorder
                                Text { anchors.centerIn: parent; text: "↻"; font.pixelSize: 13; font.weight: Font.Black; color: cardsRoot.cInk }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: filesWin.allFiles = WindowTracker.listFolderFiles(filesWin.currentFolderPath, 60)
                                }
                            }
                        }
                    }

                    // Place quick pills + Search filter
                    Row {
                        width: parent.width; spacing: 6
                        Repeater {
                            model: [
                                { k: "downloads", en: "Downloads", vi: "Tải xuống" },
                                { k: "desktop",   en: "Desktop",   vi: "Màn hình" },
                                { k: "pictures",  en: "Pictures",  vi: "Hình ảnh" },
                                { k: "documents", en: "Docs",      vi: "Tài liệu" }
                            ]
                            delegate: Rectangle {
                                id: placePillBtn
                                required property var modelData
                                readonly property bool sel: filesWin.activePlace === modelData.k && filesWin.trail.length === 0
                                width: (parent.width - 134) / 4; height: 28; radius: 9
                                color: sel ? cardsRoot.cAccentA : cardsRoot.cCard
                                border.width: 1; border.color: sel ? cardsRoot.cAccentA : cardsRoot.cBorder
                                Text { anchors.centerIn: parent; text: cardsRoot.loc(modelData.en, modelData.vi); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Black; color: sel ? "#1A1B2E" : cardsRoot.cInk }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: filesWin.loadPlace(modelData.k) }
                            }
                        }
                        Rectangle {
                            width: 110; height: 28; radius: 9; color: cardsRoot.cPill; border.width: 1; border.color: cardsRoot.cBorder
                            clip: true
                            TextInput {
                                id: filesSearchInput
                                anchors.fill: parent; anchors.margins: 6
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: "Segoe UI"; font.pixelSize: 10; color: cardsRoot.cInk
                                onTextChanged: filesWin.searchQuery = text
                                Text {
                                    visible: parent.text === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: cardsRoot.loc("Filter...", "Lọc tệp...")
                                    font.family: "Segoe UI"; font.pixelSize: 10; color: cardsRoot.cMuted
                                }
                            }
                        }
                    }

                    // Files Grid / List Area
                    Item {
                        width: parent.width; height: parent.height - 108

                        Text {
                            visible: filesWin.filteredFiles.length === 0
                            anchors.centerIn: parent
                            text: cardsRoot.loc("Folder is empty", "Thư mục trống")
                            font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: cardsRoot.cMuted
                        }

                        GridView {
                            visible: filesWin.viewMode === "grid" && filesWin.filteredFiles.length > 0
                            anchors.fill: parent
                            clip: true
                            cellWidth: 92
                            cellHeight: 96
                            cacheBuffer: 200
                            model: filesWin.filteredFiles
                            delegate: Item {
                                required property var modelData
                                width: 90; height: 92
                                Rectangle {
                                    anchors.fill: parent; anchors.margins: 2; radius: 12
                                    color: gTileMa.containsMouse ? cardsRoot.cHover : cardsRoot.cCard
                                    border.width: 1; border.color: gTileMa.containsMouse ? cardsRoot.cAccentA : cardsRoot.cBorder

                                    Column {
                                        anchors.fill: parent; anchors.margins: 6; spacing: 4
                                        Rectangle {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 48; height: 48; radius: 10
                                            color: modelData.isDir ? "#FEF3C7" : "#EFF6FF"
                                            border.width: 1; border.color: "#1A1B2E"
                                            clip: true
                                            Image {
                                                anchors.fill: parent
                                                visible: modelData.isImage
                                                source: modelData.isImage ? (modelData.fileUrl || "") : ""
                                                fillMode: Image.PreserveAspectCrop
                                                asynchronous: true
                                                sourceSize.width: 96
                                                sourceSize.height: 96
                                            }
                                            Image {
                                                anchors.centerIn: parent
                                                visible: !modelData.isImage && modelData.isDir
                                                width: 24; height: 24; sourceSize.width: 48; sourceSize.height: 48
                                                source: "qrc:/qml/icons/folder-2-dark.svg"
                                            }
                                            Text {
                                                visible: !modelData.isImage && !modelData.isDir
                                                anchors.centerIn: parent
                                                text: String(modelData.ext || cardsRoot.loc("FILE", "TỆP")).slice(0, 4)
                                                font.family: "Consolas"; font.pixelSize: 10; font.weight: Font.Black; color: "#1A1B2E"
                                            }
                                        }
                                        Text {
                                            width: parent.width; elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter
                                            text: modelData.name || ""
                                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                            color: (gTileMa.containsMouse && !cardsRoot.isM3) ? "#1A1B2E" : cardsRoot.cInk
                                        }
                                    }
                                    MouseArea {
                                        id: gTileMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (modelData.isDir) {
                                                filesWin.enterFolder(modelData.path)
                                            } else {
                                                WindowTracker.openPath(modelData.path)
                                                cardsRoot.filesOpen = false
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        ListView {
                            visible: filesWin.viewMode === "list" && filesWin.filteredFiles.length > 0
                            anchors.fill: parent
                            clip: true
                            spacing: 4
                            model: filesWin.filteredFiles
                            delegate: Rectangle {
                                required property var modelData
                                width: ListView.view.width; height: 34; radius: 10
                                color: lRowMa.containsMouse ? cardsRoot.cHover : cardsRoot.cCard
                                border.width: 1; border.color: lRowMa.containsMouse ? cardsRoot.cAccentA : cardsRoot.cBorder
                                Row {
                                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 8
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 34; height: 22; radius: 6
                                        color: modelData.isDir ? "#FEF3C7" : cardsRoot.cAccentB
                                        border.width: 1; border.color: "#1A1B2E"
                                        Text { anchors.centerIn: parent; text: String(modelData.ext || cardsRoot.loc("FILE", "TỆP")).slice(0, 4); font.family: "Consolas"; font.pixelSize: 9; font.weight: Font.Black; color: "#1A1B2E" }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 150; elide: Text.ElideRight
                                        text: modelData.name || ""
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                        color: (lRowMa.containsMouse && !cardsRoot.isM3) ? "#1A1B2E" : cardsRoot.cInk
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 96; horizontalAlignment: Text.AlignRight
                                        text: modelData.sizeText || ""
                                        font.family: "Consolas"; font.pixelSize: 10
                                        color: (lRowMa.containsMouse && !cardsRoot.isM3) ? "#1A1B2E" : cardsRoot.cMuted
                                    }
                                }
                                MouseArea {
                                    id: lRowMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (modelData.isDir) {
                                            filesWin.enterFolder(modelData.path)
                                        } else {
                                            WindowTracker.openPath(modelData.path)
                                            cardsRoot.filesOpen = false
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Footer: Open Folder in Explorer
                    Rectangle {
                        width: parent.width; height: 28; radius: 10
                        color: expBtnMa.containsMouse ? cardsRoot.cAccentA : cardsRoot.cCard
                        border.width: 1; border.color: expBtnMa.containsMouse ? cardsRoot.cAccentA : cardsRoot.cBorder
                        Text { anchors.centerIn: parent; text: cardsRoot.loc("Open in Explorer", "Mở trong Explorer"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Black; color: expBtnMa.containsMouse ? "#1A1B2E" : cardsRoot.cInk }
                        MouseArea {
                            id: expBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                WindowTracker.openPath(filesWin.currentFolderPath)
                                cardsRoot.filesOpen = false
                            }
                        }
                    }
                }
            }
        }
    }
}
