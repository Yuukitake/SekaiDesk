import QtQuick
import Quickshell
import SekaiDesk

// =============================================================================
// OnboardingOverlay — Studio Thiết Lập Tương Tác (Clean Sidebar Layout)
// Bố cục 2-3 cột tối giản tương phản cao: Sidebar 5 bước | Cấu hình tách biệt
// PJSK vs Material You | Xem trước Desktop thật + Confetti khi hoàn tất.
// =============================================================================
PanelWindow {
    id: win
    required property var themeHub

    property bool modalOpen: false
    property int currentStep: 0
    readonly property int totalSteps: 5
    property string selectedPreset: ThemeStore.activePreset || "pjsk"
    property bool celebrating: false
    property int heroShowcaseIdx: (ThemeStore.activePreset === "material-you") ? 1 : 0
    property int uiTick: 0

    property real popK: modalOpen ? 1.0 : 0.0
    Behavior on popK {
        NumberAnimation {
            duration: win.modalOpen ? 320 : 210
            easing.type: win.modalOpen ? Easing.OutBack : Easing.InCubic
            easing.overshoot: 1.04
        }
    }

    property real stepSlideK: 1.0
    NumberAnimation {
        id: stepSlideAnim
        target: win
        property: "stepSlideK"
        from: 0.0
        to: 1.0
        duration: 240
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]
    }

    function goToStep(idx) {
        const clamped = Math.max(0, Math.min(totalSteps - 1, idx))
        if (clamped === currentStep)
            return
        currentStep = clamped
        stepSlideAnim.restart()
    }

    function openTour(forceReplay) {
        selectedPreset = ThemeStore.activePreset || "pjsk"
        heroShowcaseIdx = (selectedPreset === "material-you") ? 1 : 0
        celebrating = false
        currentStep = 0
        stepSlideK = 1.0
        modalOpen = true
        focusActivate()
        cardHost.forceActiveFocus()
        focusRetryTimer.restart()
    }

    function finishTour() {
        ConfigStore.set("app.onboardingDone", true)
        ConfigStore.set("app.whatsNewSeenVersion", UpdateService.currentVersion)
        celebrating = true
        confettiEngine.spawnBurst()
        finishCloseTimer.restart()
    }

    function skipTour() {
        ConfigStore.set("app.onboardingDone", true)
        ConfigStore.set("app.whatsNewSeenVersion", UpdateService.currentVersion)
        modalOpen = false
    }

    function switchPresetLive(id) {
        selectedPreset = id
        heroShowcaseIdx = (id === "material-you") ? 1 : 0
        if (ThemeStore.activePreset !== id) {
            ThemeStore.applyPreset(id)
        }
    }

    function edgeLabel(e) {
        if (e === "bottom") return tx("Bottom", "Dưới")
        if (e === "left") return tx("Left", "Trái")
        if (e === "right") return tx("Right", "Phải")
        return tx("Top", "Trên")
    }

    function tx(enTxt, viTxt) {
        return (themeHub && typeof themeHub.tr === "function") ? themeHub.tr(enTxt, viTxt) : enTxt
    }

    function m3Set(key, val) {
        ConfigStore.set(key, val)
        uiTick += 1
        if (themeHub && typeof themeHub.notifyM3PrefsChanged === "function")
            themeHub.notifyM3PrefsChanged()
    }

    visible: (modalOpen || popK > 0.01) && !GameModeService.active
    clickThrough: false
    color: "transparent"

    width: Math.min(1100, Math.max(820, themeHub.screenW - 48))
    height: Math.min(690, Math.max(560, themeHub.screenH - 56))
    x: Math.round((themeHub.screenW - width) * 0.5)
    y: Math.round((themeHub.screenH - height) * 0.48)
    mask: [{ x: 0, y: 0, width: width, height: height }]

    function syncGeo() {
        setPanelGeometry(x, y, width, height)
    }

    Component.onCompleted: syncGeo()
    onXChanged: if (visible) syncGeo()
    onYChanged: if (visible) syncGeo()
    onWidthChanged: if (visible) syncGeo()
    onHeightChanged: if (visible) syncGeo()
    onVisibleChanged: {
        if (visible) {
            selectedPreset = ThemeStore.activePreset || "pjsk"
            syncGeo()
            focusActivate()
            cardHost.forceActiveFocus()
            focusRetryTimer.restart()
        } else {
            focusRetryTimer.stop()
        }
    }

    Connections {
        target: ThemeStore
        function onActivePresetChanged() {
            win.selectedPreset = ThemeStore.activePreset || "pjsk"
        }
    }

    // Tự bật cho máy cài mới lần đầu hoàn toàn
    Timer {
        id: firstRunBootTimer
        interval: 1200
        repeat: false
        running: true
        onTriggered: {
            const done = ConfigStore.boolValue("app.onboardingDone", false)
            const seen = ConfigStore.stringValue("app.whatsNewSeenVersion", "")
            if (!done && seen === "") {
                win.openTour(false)
            }
        }
    }

    Timer {
        id: focusRetryTimer
        interval: 80
        repeat: false
        onTriggered: {
            if (win.modalOpen) {
                win.focusActivate()
                cardHost.forceActiveFocus()
            }
        }
    }

    Timer {
        id: finishCloseTimer
        interval: 760
        repeat: false
        onTriggered: {
            win.celebrating = false
            win.modalOpen = false
        }
    }

    Connections {
        target: win.themeHub
        function onReplayOnboardingRequested() {
            win.openTour(true)
        }
    }

    readonly property bool isM3Preview: selectedPreset === "material-you"
    property color glowA: isM3Preview ? "#3B82F6" : win.themeHub.accentA
    property color glowB: isM3Preview ? "#86EFAC" : win.themeHub.accentB
    property color glowC: isM3Preview ? "#A78BFA" : "#FFA51F"

    Behavior on glowA { ColorAnimation { duration: 280 } }
    Behavior on glowB { ColorAnimation { duration: 280 } }
    Behavior on glowC { ColorAnimation { duration: 280 } }

    Timer {
        id: confettiTick
        interval: 16
        repeat: true
        running: win.visible && win.celebrating
        onTriggered: {
            confettiEngine.step()
            confettiCanvas.requestPaint()
        }
    }

    QtObject {
        id: confettiEngine
        property var confetti: []

        function spawnBurst() {
            const palette = [String(win.glowA), String(win.glowB), String(win.glowC), "#FFFFFF", "#F472B6"]
            const list = []
            const cx = win.width * 0.58
            const cy = win.height * 0.55
            for (let i = 0; i < 68; ++i) {
                const ang = Math.random() * Math.PI * 2
                const spd = 3.4 + Math.random() * 8.6
                list.push({
                    x: cx, y: cy,
                    vx: Math.cos(ang) * spd,
                    vy: Math.sin(ang) * spd - 3.2,
                    size: 4 + Math.random() * 6,
                    rot: Math.random() * 6.28,
                    vr: (Math.random() - 0.5) * 0.28,
                    alpha: 1.0,
                    color: palette[i % palette.length]
                })
            }
            confetti = list
        }

        function step() {
            if (confetti.length === 0)
                return
            const next = []
            for (let i = 0; i < confetti.length; ++i) {
                const c = confetti[i]
                c.x += c.vx
                c.y += c.vy
                c.vy += 0.24
                c.vx *= 0.985
                c.rot += c.vr
                c.alpha -= 0.017
                if (c.alpha > 0.02)
                    next.push(c)
            }
            confetti = next
        }
    }

    // Switch pill sạch sẽ đồng bộ mẫu thiết kế
    component StudioSwitch: Rectangle {
        id: studioSwRoot
        property bool checked: false
        width: 42; height: 22; radius: 11
        color: checked ? (win.isM3Preview ? "#2563EB" : win.glowA) : "#2C303A"
        NumberAnimation {
            id: studioSwAnim
            target: studioSwKnob
            property: "x"
            duration: 150
            easing.type: Easing.OutCubic
        }
        onCheckedChanged: {
            studioSwAnim.stop()
            studioSwAnim.from = studioSwKnob.x
            studioSwAnim.to = checked ? 23 : 3
            studioSwAnim.start()
        }
        Rectangle {
            id: studioSwKnob
            width: 16; height: 16; radius: 8
            anchors.verticalCenter: parent.verticalCenter
            x: 3
            Component.onCompleted: x = studioSwRoot.checked ? 23 : 3
            color: "#FFFFFF"
        }
    }

    // 4 ô chọn vị trí trực quan (Trên / Dưới / Trái / Phải)
    component EdgeOptionTile: Rectangle {
        id: edgeOptRoot
        property string edgeKey: "top"
        property string label: win.tx("Top", "Trên")
        property bool selected: false
        property color accentColor: win.glowA
        signal picked()

        height: 58; radius: 11
        color: selected
            ? Qt.rgba(accentColor.r, accentColor.g, accentColor.b, 0.16)
            : (edgeOptMa.containsMouse ? "#252932" : "#1C1F26")
        border.width: selected ? 1.5 : 1
        border.color: selected ? accentColor : "#2E333E"

        Column {
            anchors.centerIn: parent; spacing: 5
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 34; height: 21; radius: 4
                color: "#101216"
                border.width: 1; border.color: edgeOptRoot.selected ? edgeOptRoot.accentColor : "#3A404D"
                Rectangle {
                    radius: 2
                    color: edgeOptRoot.selected ? edgeOptRoot.accentColor : "#8E96A4"
                    x: edgeOptRoot.edgeKey === "right" ? parent.width - 7 : 3
                    y: edgeOptRoot.edgeKey === "bottom" ? parent.height - 7 : 3
                    width: (edgeOptRoot.edgeKey === "left" || edgeOptRoot.edgeKey === "right") ? 4 : parent.width - 6
                    height: (edgeOptRoot.edgeKey === "top" || edgeOptRoot.edgeKey === "bottom") ? 4 : parent.height - 6
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: edgeOptRoot.selected ? ("✓ " + edgeOptRoot.label) : edgeOptRoot.label
                font.family: "Segoe UI"; font.pixelSize: 11
                font.weight: edgeOptRoot.selected ? Font.Bold : Font.DemiBold
                color: edgeOptRoot.selected ? "#FFFFFF" : "#C4CAD4"
            }
        }
        MouseArea {
            id: edgeOptMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
            onClicked: edgeOptRoot.picked()
        }
    }

    Item {
        id: cardHost
        anchors.fill: parent
        focus: true
        opacity: win.popK
        scale: 0.94 + 0.06 * win.popK

        Keys.onEscapePressed: win.skipTour()
        Keys.onRightPressed: if (win.currentStep < win.totalSteps - 1) win.goToStep(win.currentStep + 1)
        Keys.onLeftPressed: if (win.currentStep > 0) win.goToStep(win.currentStep - 1)

        // Khung bóng đổ viền tối giản sạch sẽ
        Rectangle {
            anchors.fill: mainCard
            anchors.margins: -2
            radius: 22
            color: "transparent"
            border.width: 2
            border.color: Qt.rgba(0, 0, 0, 0.45)
        }

        Rectangle {
            id: mainCard
            anchors.fill: parent
            anchors.margins: 14
            radius: 20
            color: "#16181D"
            border.width: 1
            border.color: "#2B2F3A"
            clip: true

            // =================================================================
            // BỐ CỤC CHÍNH: CỘT SIDEBAR TRÁI + PHẦN NỘI DUNG STUDIO BÊN PHẢI
            // =================================================================
            Row {
                anchors.fill: parent
                spacing: 0

                // -------------------------------------------------------------
                // SIDEBAR TRÁI (220px): THƯƠNG HIỆU + 5 BƯỚC + ĐÓNG
                // -------------------------------------------------------------
                Rectangle {
                    id: sideRail
                    width: 220
                    height: parent.height
                    color: "#121418"

                    // Viền phân cách phải
                    Rectangle {
                        anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                        width: 1; color: "#242730"
                    }

                    // Header thương hiệu
                    Row {
                        id: brandRow
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                        spacing: 10
                        Image {
                            width: 30; height: 30; smooth: true; mipmap: true; anchors.verticalCenter: parent.verticalCenter
                            source: "qrc:/qml/icons/sekai-app-icon.png"
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; spacing: 1
                            Text {
                                text: "SEKAIDESK STUDIO"
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Black; font.letterSpacing: 0.4
                                color: "#F8FAFC"
                            }
                            Text {
                                text: "v" + UpdateService.currentVersion
                                font.family: "Consolas"; font.pixelSize: 11
                                color: "#8B93A1"
                            }
                        }
                    }

                    Rectangle {
                        id: brandDiv
                        anchors { top: brandRow.bottom; topMargin: 16; left: parent.left; right: parent.right }
                        height: 1; color: "#242730"
                    }

                    // 5 nút bước dọc
                    Column {
                        anchors { top: brandDiv.bottom; topMargin: 16; left: parent.left; right: parent.right; leftMargin: 12; rightMargin: 12 }
                        spacing: 4
                        Repeater {
                            model: [
                                { idx: 0, lbl: win.tx("1. Welcome",       "1. Chào mừng") },
                                { idx: 1, lbl: win.tx("2. Theme & Color", "2. Theme & Màu") },
                                { idx: 2, lbl: win.tx("3. Bar & Dock",    "3. Bar & Dock") },
                                { idx: 3, lbl: win.tx("4. Modules",       "4. Bật/Tắt Cụm") },
                                { idx: 4, lbl: win.tx("5. System",        "5. Hệ thống") }
                            ]
                            delegate: Rectangle {
                                id: navStepDel
                                required property var modelData
                                readonly property bool active: win.currentStep === modelData.idx
                                readonly property bool passed: win.currentStep > modelData.idx
                                width: parent.width; height: 38; radius: 9
                                color: active ? "#242730" : (navStepMa.containsMouse ? "#1B1E25" : "transparent")
                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors { left: parent.left; leftMargin: 12; right: checkGlyph.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                    elide: Text.ElideRight
                                    text: navStepDel.modelData.lbl
                                    font.family: "Segoe UI"; font.pixelSize: 13
                                    font.weight: navStepDel.active ? Font.DemiBold : Font.Normal
                                    color: navStepDel.active ? "#FFFFFF" : (navStepDel.passed ? "#CBD5E1" : "#8B93A1")
                                }
                                Text {
                                    id: checkGlyph
                                    visible: navStepDel.passed
                                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    text: "✓"
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                    color: "#8B93A1"
                                }
                                MouseArea {
                                    id: navStepMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: win.goToStep(navStepDel.modelData.idx)
                                }
                            }
                        }
                    }

                    // Bộ chọn ngôn ngữ EN / VI + Đường kẻ đáy + Nút Đóng
                    Row {
                        id: langSwitchRow
                        anchors { bottom: sideBottomDiv.top; bottomMargin: 10; left: parent.left; right: parent.right; leftMargin: 12; rightMargin: 12 }
                        spacing: 6
                        Repeater {
                            model: [
                                { code: "en", lbl: "English" },
                                { code: "vi", lbl: "Tiếng Việt" }
                            ]
                            delegate: Rectangle {
                                id: onbLangDel
                                required property var modelData
                                readonly property bool sel: (win.themeHub ? win.themeHub.uiLanguage : "en") === modelData.code
                                width: (parent.width - 6) * 0.5; height: 28; radius: 7
                                color: sel ? "#252934" : "transparent"
                                border.width: 1; border.color: sel ? win.glowA : "#242730"
                                Text {
                                    anchors.centerIn: parent; text: onbLangDel.modelData.lbl
                                    font.family: "Segoe UI"; font.pixelSize: 10
                                    font.weight: onbLangDel.sel ? Font.Bold : Font.Medium
                                    color: onbLangDel.sel ? "#FFFFFF" : "#8B93A1"
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: if (win.themeHub && typeof win.themeHub.setUiLanguage === "function") win.themeHub.setUiLanguage(onbLangDel.modelData.code)
                                }
                            }
                        }
                    }
                    Rectangle {
                        id: sideBottomDiv
                        anchors { bottom: closeSideBtn.top; bottomMargin: 10; left: parent.left; right: parent.right }
                        height: 1; color: "#242730"
                    }
                    Rectangle {
                        id: closeSideBtn
                        anchors { bottom: parent.bottom; bottomMargin: 14; left: parent.left; right: parent.right; leftMargin: 12; rightMargin: 12 }
                        height: 36; radius: 9
                        color: skipMa.containsMouse ? "#242730" : "transparent"
                        Row {
                            anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 9
                            Text { text: "↦"; font.family: "Segoe UI"; font.pixelSize: 13; color: "#9CA3AF"; anchors.verticalCenter: parent.verticalCenter }
                            Text { text: win.tx("Close", "Đóng"); font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Medium; color: "#CBD5E1"; anchors.verticalCenter: parent.verticalCenter }
                        }
                        MouseArea {
                            id: skipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: win.skipTour()
                        }
                    }
                }

                // -------------------------------------------------------------
                // VÙNG NỘI DUNG PHẢI
                // -------------------------------------------------------------
                Item {
                    id: rightMainPane
                    width: parent.width - sideRail.width
                    height: parent.height

                    // =========================================================
                    // BƯỚC 1: CHÀO MỪNG (2 CỘT SẠCH SẼ)
                    // =========================================================
                    Item {
                        visible: win.currentStep === 0
                        anchors.fill: parent
                        anchors.margins: 36
                        opacity: win.stepSlideK
                        transform: Translate { x: (1.0 - win.stepSlideK) * 18 }

                        Row {
                            anchors.centerIn: parent
                            width: parent.width
                            spacing: 32

                            // Cột trái: Tiêu đề + Mô tả + Ngôn ngữ + Chạy cùng Windows + Nút Bắt đầu
                            Column {
                                width: Math.round(parent.width * 0.48)
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 14

                                Text {
                                    text: win.tx("INITIAL SETUP · STEP 1 / 5", "THIẾT LẬP BAN ĐẦU · BƯỚC 1 / 5")
                                    font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; font.letterSpacing: 0.8
                                    color: "#8B93A1"
                                }
                                Text {
                                    width: parent.width; wrapMode: Text.WordWrap
                                    text: win.tx("Welcome to SekaiDesk", "Chào mừng tới SekaiDesk")
                                    font.family: "Segoe UI"; font.pixelSize: 30; font.weight: Font.Black
                                    color: "#FFFFFF"
                                    lineHeight: 1.12
                                }
                                Text {
                                    width: parent.width; wrapMode: Text.WordWrap
                                    text: win.tx("Pick a theme, place your bar and dock, and toggle the widgets you actually use. Every change applies live.",
                                                "Chọn giao diện, đặt Bar & Dock đúng chỗ, và bật tắt các widget bạn thực sự dùng. Mọi thay đổi áp dụng tức thì.")
                                    font.family: "Segoe UI"; font.pixelSize: 13
                                    color: "#A3AAB8"
                                    lineHeight: 1.45
                                }

                                // Chọn ngôn ngữ hiển thị (EN / VI)
                                Rectangle {
                                    width: parent.width; height: 42; radius: 10
                                    color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                    Item {
                                        anchors { fill: parent; leftMargin: 12; rightMargin: 8 }
                                        Text {
                                            anchors { left: parent.left; right: heroLangRow.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                            elide: Text.ElideRight
                                            text: win.tx("Language", "Ngôn ngữ")
                                            font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                            color: "#CBD5E1"
                                        }
                                        Row {
                                            id: heroLangRow
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: 5
                                            Repeater {
                                                model: [
                                                    { code: "en", lbl: "English" },
                                                    { code: "vi", lbl: "Tiếng Việt" }
                                                ]
                                                delegate: Rectangle {
                                                    id: heroLangDel
                                                    required property var modelData
                                                    readonly property bool sel: (win.themeHub ? win.themeHub.uiLanguage : "en") === modelData.code
                                                    width: 74; height: 26; radius: 7
                                                    color: sel ? "#282D38" : "transparent"
                                                    border.width: 1; border.color: sel ? win.glowA : "#2A2E38"
                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: heroLangDel.modelData.lbl
                                                        font.family: "Segoe UI"; font.pixelSize: 11
                                                        font.weight: heroLangDel.sel ? Font.Bold : Font.Normal
                                                        color: heroLangDel.sel ? "#FFFFFF" : "#8B93A1"
                                                    }
                                                    MouseArea {
                                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                        onClicked: if (win.themeHub && typeof win.themeHub.setUiLanguage === "function") win.themeHub.setUiLanguage(heroLangDel.modelData.code)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Ô tích Chạy cùng Windows
                                Rectangle {
                                    width: parent.width; height: 42; radius: 10
                                    color: startupHeroMa.containsMouse ? "#20232B" : "#1B1D23"
                                    border.width: 1; border.color: SystemControl.launchAtStartup ? win.glowA : "#2C303A"
                                    Row {
                                        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                        spacing: 10
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 18; height: 18; radius: 5
                                            color: SystemControl.launchAtStartup ? win.glowA : "transparent"
                                            border.width: 1.5; border.color: SystemControl.launchAtStartup ? win.glowA : "#525866"
                                            Text {
                                                visible: SystemControl.launchAtStartup
                                                anchors.centerIn: parent
                                                text: "✓"
                                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Black
                                                color: "#0F172A"
                                            }
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: win.tx("Start with Windows", "Chạy cùng Windows")
                                            font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                            color: "#E2E8F0"
                                        }
                                    }
                                    MouseArea {
                                        id: startupHeroMa
                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: SystemControl.toggleLaunchAtStartup()
                                    }
                                }

                                Item { width: 1; height: 2 }

                                Column {
                                    width: parent.width
                                    spacing: 8
                                    Rectangle {
                                        width: startBtnRow.implicitWidth + 36; height: 42; radius: 10
                                        color: startHeroMa.containsMouse ? "#E2E8F0" : "#FFFFFF"
                                        scale: startHeroMa.pressed ? 0.97 : 1.0
                                        Behavior on scale { NumberAnimation { duration: 100 } }
                                        Row {
                                            id: startBtnRow; anchors.centerIn: parent; spacing: 8
                                            Text { text: win.tx("Get started", "Bắt đầu ngay"); font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: "#0F172A" }
                                            Text { text: "→"; font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold; color: "#0F172A" }
                                        }
                                        MouseArea {
                                            id: startHeroMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: win.goToStep(1)
                                        }
                                    }
                                    Text {
                                        width: parent.width; wrapMode: Text.WordWrap
                                        text: win.tx("Takes ~30 seconds · Everything can be changed later.", "Mất ~30 giây · Có thể chỉnh lại mọi thứ bất kỳ lúc nào.")
                                        font.family: "Segoe UI"; font.pixelSize: 11
                                        color: "#7C8496"
                                    }
                                }
                            }

                            // Cột phải: Khung Showcase Ảnh Desktop Thực Tế (Chuyển xem PJSK / Material You)
                            Column {
                                width: parent.width - Math.round(parent.width * 0.48) - 32
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 10

                                Rectangle {
                                    width: parent.width
                                    height: Math.round(width * 9.0 / 16.0)
                                    radius: 14
                                    color: "#0C0E12"
                                    border.width: 2; border.color: "#2C313D"
                                    clip: true

                                    Image {
                                        anchors.fill: parent; anchors.margins: 3
                                        source: win.heroShowcaseIdx === 1
                                            ? "qrc:/qml/onboarding/m3-preview.jpg"
                                            : "qrc:/qml/onboarding/pjsk-preview.jpg"
                                        fillMode: Image.PreserveAspectCrop
                                        smooth: true; mipmap: true
                                    }
                                    Rectangle {
                                        anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
                                        height: 24; width: heroTagTxt.implicitWidth + 16; radius: 8
                                        color: Qt.rgba(16/255, 18/255, 24/255, 0.85)
                                        border.width: 1; border.color: "#363C4A"
                                        Text {
                                            id: heroTagTxt; anchors.centerIn: parent
                                            text: win.heroShowcaseIdx === 1 ? "Material You (End-4)" : "PJSK (SekaiPop)"
                                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: "#F8FAFC"
                                        }
                                    }
                                }

                                // 2 nút nhỏ chuyển xem thử 2 bộ ảnh thực tế
                                Row {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 8
                                    Repeater {
                                        model: [
                                            { i: 0, lbl: win.tx("Preview PJSK (SekaiPop)", "Xem PJSK (SekaiPop)") },
                                            { i: 1, lbl: win.tx("Preview Material You",    "Xem Material You") }
                                        ]
                                        delegate: Rectangle {
                                            id: heroSwDel
                                            required property var modelData
                                            readonly property bool act: win.heroShowcaseIdx === modelData.i
                                            height: 26; width: heroSwTxt.implicitWidth + 18; radius: 8
                                            color: act ? "#262A35" : "transparent"
                                            border.width: 1; border.color: act ? "#4B5263" : "#252934"
                                            Text { id: heroSwTxt; anchors.centerIn: parent; text: heroSwDel.modelData.lbl; font.family: "Segoe UI"; font.pixelSize: 11; color: act ? "#FFFFFF" : "#8B93A1" }
                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.heroShowcaseIdx = heroSwDel.modelData.i }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // =========================================================
                    // BƯỚC 2..5: CỘT GIỮA TÙY CHỈNH + CỘT PHẢI MÔ PHỎNG DESKTOP
                    // =========================================================
                    Row {
                        visible: win.currentStep > 0
                        anchors.fill: parent
                        anchors.margins: 22
                        spacing: 20
                        opacity: win.stepSlideK
                        transform: Translate { x: (1.0 - win.stepSlideK) * 14 }

                        // -----------------------------------------------------
                        // CỘT GIỮA: TÙY CHỈNH + FOOTER ĐIỀU HƯỚNG
                        // -----------------------------------------------------
                        Item {
                            id: centerPane
                            width: parent.width - previewCol.width - 20
                            height: parent.height

                            // KHU VỰC CUỘN CỦA TỪNG BƯỚC
                            Item {
                                anchors { top: parent.top; left: parent.left; right: parent.right; bottom: centerFooter.top; bottomMargin: 12 }

                                // === BƯỚC 2: THEME & MÀU (MATCH MOCKUP 2) ===
                                Flickable {
                                    visible: win.currentStep === 1
                                    anchors.fill: parent
                                    clip: true; boundsBehavior: Flickable.StopAtBounds
                                    contentWidth: width; contentHeight: step1Col.implicitHeight + 8

                                    Column {
                                        id: step1Col
                                        width: parent.width
                                        spacing: 14

                                        Column {
                                            width: parent.width; spacing: 3
                                            Text { text: win.tx("Theme & Color", "Theme & Màu"); font.family: "Segoe UI"; font.pixelSize: 21; font.weight: Font.Bold; color: "#FFFFFF" }
                                            Text { text: win.tx("Switch themes live, then match colors or light/dark styling to your setup.", "Chọn Theme để đổi trực tiếp ngay, sau đó phối màu hoặc Sáng/Tối theo gu của bạn."); font.family: "Segoe UI"; font.pixelSize: 12; color: "#9BA3B4" }
                                        }

                                        // 2 Thẻ Theme kèm ảnh chụp desktop thực tế
                                        Row {
                                            width: parent.width; spacing: 12
                                            Repeater {
                                                model: [
                                                    {
                                                        id: "pjsk",
                                                        title: "PJSK (SekaiPop)",
                                                        tag: win.tx("Pop-Comic · Built-in", "Pop-Comic · Mặc định"),
                                                        desc: win.tx("Neon ink strokes, 2.5D Quick Panel, 7 Unit Band palettes, sticker widgets & full tray.",
                                                                    "Viền Neon rực rỡ, QuickPanel 2.5D, 7 nhóm Unit Band, Widget Sticker & Khay hệ thống đầy đủ."),
                                                        thumb: "qrc:/qml/onboarding/pjsk-preview.jpg",
                                                        acc: "#04FEEE"
                                                    },
                                                    {
                                                        id: "material-you",
                                                        title: "Material You (End-4)",
                                                        tag: win.tx("M3 Expressive · Minimal", "M3 Expressive · Tối giản"),
                                                        desc: win.tx("Frosted glass cards, dynamic wallpaper palette extraction & 4-edge Unified Bar + Dock.",
                                                                    "Kính mờ thanh lịch, tự hút bảng màu động theo hình nền tĩnh/động & gộp Bar+Dock 4 cạnh."),
                                                        thumb: "qrc:/qml/onboarding/m3-preview.jpg",
                                                        acc: "#86EFAC"
                                                    }
                                                ]
                                                delegate: Rectangle {
                                                    id: presetPickDel
                                                    required property var modelData
                                                    readonly property bool picked: win.selectedPreset === modelData.id
                                                    width: (parent.width - 12) * 0.5
                                                    height: 222; radius: 14
                                                    color: picked ? "#1D2028" : "#181A20"
                                                    border.width: picked ? 1.5 : 1
                                                    border.color: picked ? "#CBD5E1" : "#292D38"

                                                    Column {
                                                        anchors.fill: parent; anchors.margins: 12; spacing: 8

                                                        Item {
                                                            width: parent.width; height: 34
                                                            Column {
                                                                anchors { left: parent.left; right: pickedBadge.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                                                spacing: 1
                                                                Text { width: parent.width; elide: Text.ElideRight; text: presetPickDel.modelData.title; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: "#FFFFFF" }
                                                                Text { width: parent.width; elide: Text.ElideRight; text: presetPickDel.modelData.tag; font.family: "Segoe UI"; font.pixelSize: 10; color: presetPickDel.modelData.acc }
                                                            }
                                                            Rectangle {
                                                                id: pickedBadge
                                                                visible: presetPickDel.picked
                                                                anchors { right: parent.right; top: parent.top }
                                                                height: 22; width: pkBadgeTxt.implicitWidth + 14; radius: 6
                                                                color: "#2C303A"
                                                                border.width: 1; border.color: "#434957"
                                                                Text { id: pkBadgeTxt; anchors.centerIn: parent; text: win.tx("Active", "Đang chọn"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: "#FFFFFF" }
                                                            }
                                                        }

                                                        // Thumbnail ảnh thực tế của từng theme
                                                        Rectangle {
                                                            width: parent.width; height: 110; radius: 9
                                                            color: "#0E1014"; border.width: 1; border.color: "#2D313C"; clip: true
                                                            Image {
                                                                anchors.fill: parent
                                                                source: presetPickDel.modelData.thumb
                                                                fillMode: Image.PreserveAspectCrop
                                                                smooth: true; mipmap: true
                                                            }
                                                        }

                                                        Text {
                                                            width: parent.width; wrapMode: Text.WordWrap; maximumLineCount: 3; elide: Text.ElideRight
                                                            text: presetPickDel.modelData.desc
                                                            font.family: "Segoe UI"; font.pixelSize: 10; color: "#9CA3AF"; lineHeight: 1.25
                                                        }
                                                    }

                                                    MouseArea {
                                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                        onClicked: win.switchPresetLive(presetPickDel.modelData.id)
                                                    }
                                                }
                                            }
                                        }

                                        // Đầu mục Màu + nút Lấy màu hình nền
                                        Row {
                                            width: parent.width; height: 28
                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - extractBtn.width - 8
                                                text: win.isM3Preview
                                                    ? win.tx("Material You Dynamic Colors (from wallpaper)", "Màu động Material You (theo hình nền)")
                                                    : win.tx("Unit Band Palette (SekaiPop)", "Bảng màu Unit Band (SekaiPop)")
                                                font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold; color: "#FFFFFF"
                                            }
                                            Rectangle {
                                                id: extractBtn
                                                height: 28; width: extTxt.implicitWidth + 18; radius: 7
                                                color: extMa.containsMouse ? "#282C36" : "#1C1E24"
                                                border.width: 1; border.color: "#383D4A"
                                                Text { id: extTxt; anchors.centerIn: parent; text: win.tx("Sync Wallpaper", "Lấy màu hình nền"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold; color: "#F1F5F9" }
                                                MouseArea {
                                                    id: extMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        const pal = WallpaperService.extractCurrentPalette()
                                                        if (pal && pal.accentA) win.themeHub.applyWallpaperPalette(pal)
                                                    }
                                                }
                                            }
                                        }

                                        // (CHỈ PJSK) Chọn 7 Unit Band
                                        Flow {
                                            visible: !win.isM3Preview
                                            width: parent.width; spacing: 7
                                            Repeater {
                                                model: win.themeHub.bands
                                                delegate: Rectangle {
                                                    id: bandDotDel
                                                    required property var modelData
                                                    readonly property bool sel: !win.themeHub.useCustomPalette && win.themeHub.bandId === modelData.id
                                                    height: 30; width: bandDotTxt.implicitWidth + 26; radius: 8
                                                    color: sel ? "#252934" : "#1B1D23"
                                                    border.width: 1; border.color: sel ? modelData.A : "#2D313B"
                                                    Row {
                                                        anchors.centerIn: parent; spacing: 6
                                                        Rectangle { width: 9; height: 9; radius: 5; anchors.verticalCenter: parent.verticalCenter; color: bandDotDel.modelData.A }
                                                        Text { id: bandDotTxt; anchors.verticalCenter: parent.verticalCenter; text: bandDotDel.modelData.name; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: sel ? Font.Bold : Font.Normal; color: "#F8FAFC" }
                                                    }
                                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setBand(bandDotDel.modelData.id) }
                                                }
                                            }
                                        }

                                        // Các dòng công tắc kiểu hairline sạch sẽ (riêng theo Theme)
                                        Column {
                                            width: parent.width; spacing: 0

                                            // Material You: Live Wallpaper
                                            Item {
                                                visible: win.isM3Preview
                                                width: parent.width; height: 42
                                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: win.tx("Live Wallpaper Sync (Wallpaper Engine / Lively)", "Đồng bộ Wallpaper Engine / Lively"); font.family: "Segoe UI"; font.pixelSize: 12; color: "#E2E8F0" }
                                                StudioSwitch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: WallpaperService.liveWallpaperSync }
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#242730" }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: WallpaperService.setLiveWallpaperSync(!WallpaperService.liveWallpaperSync) }
                                            }
                                            // Material You: Bo góc 18px
                                            Item {
                                                visible: win.isM3Preview
                                                readonly property bool crn: { const _ = win.uiTick; return ConfigStore.boolValue("m3.corners.enabled", true) }
                                                width: parent.width; height: 42
                                                Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: win.tx("Rounded Screen Corners (18px)", "Bo góc màn hình 18px"); font.family: "Segoe UI"; font.pixelSize: 12; color: "#E2E8F0" }
                                                StudioSwitch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: parent.crn }
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#242730" }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.m3Set("m3.corners.enabled", !ConfigStore.boolValue("m3.corners.enabled", true)) }
                                            }
                                            // Material You: Tự ẩn Widget nhạc
                                            Item {
                                                visible: win.isM3Preview
                                                readonly property bool m3MedHide: { const _ = win.uiTick; return ConfigStore.boolValue("m3.media.autoHide", true) }
                                                width: parent.width; height: 48
                                                Column {
                                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                                    Text { text: win.tx("Auto-hide Music Widget (M3)", "Tự động ẩn Widget nhạc (M3)"); font.family: "Segoe UI"; font.pixelSize: 12; color: "#E2E8F0" }
                                                    Text { text: win.tx("Show only while playing audio or on hover", "Chỉ hiện khi đang phát nhạc hoặc rê chuột"); font.family: "Segoe UI"; font.pixelSize: 10; color: "#8B93A1" }
                                                }
                                                StudioSwitch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: parent.m3MedHide }
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#242730" }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.m3Set("m3.media.autoHide", !ConfigStore.boolValue("m3.media.autoHide", true)) }
                                            }
                                            // SekaiPop: Dark Mode
                                            Item {
                                                visible: !win.isM3Preview
                                                width: parent.width; height: 48
                                                Column {
                                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                                    Text { text: win.tx("SekaiPop Dark Theme", "Giao diện Tối SekaiPop"); font.family: "Segoe UI"; font.pixelSize: 12; color: "#E2E8F0" }
                                                    Text { text: win.tx("Darken the 2.5D phone panel, settings & popups", "Làm tối điện thoại 2.5D, cài đặt & popup"); font.family: "Segoe UI"; font.pixelSize: 10; color: "#8B93A1" }
                                                }
                                                StudioSwitch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: win.themeHub.phoneDarkMode }
                                                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#242730" }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setPhoneDarkMode(!win.themeHub.phoneDarkMode) }
                                            }
                                            // Chung: Windows Dark Mode
                                            Item {
                                                width: parent.width; height: 48
                                                Column {
                                                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                                    Text { text: win.tx("Windows Dark Mode", "Chế độ Tối Windows"); font.family: "Segoe UI"; font.pixelSize: 12; color: "#E2E8F0" }
                                                    Text { text: win.tx("Sync system-wide Windows Dark/Light mode", "Đồng bộ Dark/Light Mode toàn hệ thống"); font.family: "Segoe UI"; font.pixelSize: 10; color: "#8B93A1" }
                                                }
                                                StudioSwitch { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: SystemControl.darkMode }
                                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SystemControl.toggleDarkMode() }
                                            }
                                        }
                                    }
                                }

                                // === BƯỚC 3: VỊ TRÍ & KIỂU THANH BAR + DOCK ===
                                Flickable {
                                    visible: win.currentStep === 2
                                    anchors.fill: parent
                                    clip: true; boundsBehavior: Flickable.StopAtBounds
                                    contentWidth: width; contentHeight: step2Col.implicitHeight + 8

                                    Column {
                                        id: step2Col
                                        width: parent.width
                                        spacing: 12

                                        Row {
                                            width: parent.width
                                            Column {
                                                width: parent.width - mergePresetBtn.width - 10; spacing: 2
                                                Text { text: "Bar & Dock (" + (win.isM3Preview ? "Material You" : "SekaiPop") + ")"; font.family: "Segoe UI"; font.pixelSize: 21; font.weight: Font.Bold; color: "#FFFFFF" }
                                                Text { text: win.tx("Pick 1 of 4 screen edges per bar (same edge merges them cleanly).", "Chọn 1 trong 4 cạnh cho mỗi thanh (trùng cạnh sẽ gộp thành 1 dải)."); font.family: "Segoe UI"; font.pixelSize: 11; color: "#9BA3B4" }
                                            }
                                            Rectangle {
                                                id: mergePresetBtn
                                                anchors.verticalCenter: parent.verticalCenter
                                                height: 30; width: mrgTxt.implicitWidth + 18; radius: 8
                                                color: win.themeHub.unifiedBarDock ? win.glowB : "#22252D"
                                                border.width: 1; border.color: win.themeHub.unifiedBarDock ? win.glowB : "#343946"
                                                Text {
                                                    id: mrgTxt; anchors.centerIn: parent
                                                    text: win.themeHub.unifiedBarDock ? win.tx("✓ Unified · Split", "✓ Đang Gộp chung · Tách ra") : win.tx("⚡ Merge Bar + Dock", "⚡ Gộp Bar + Dock")
                                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                                    color: win.themeHub.unifiedBarDock ? "#0F172A" : "#F8FAFC"
                                                }
                                                MouseArea {
                                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                    onClicked: {
                                                        if (win.themeHub.unifiedBarDock) {
                                                            win.themeHub.setDockEdge(win.themeHub.barEdge === "bottom" ? "top" : "bottom")
                                                        } else {
                                                            win.themeHub.setDockEdge(win.themeHub.barEdge)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Khối 1: Thanh Trạng thái (Status Bar)
                                        Rectangle {
                                            width: parent.width; height: barCfgCol.implicitHeight + 22; radius: 14
                                            color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                            Column {
                                                id: barCfgCol
                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 13 }
                                                spacing: 9

                                                Row {
                                                    width: parent.width; spacing: 8
                                                    Text { text: win.tx("STATUS BAR", "THANH TRẠNG THÁI (STATUS BAR)"); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: win.glowA; anchors.verticalCenter: parent.verticalCenter; width: parent.width - barAhPill.width - 8 }
                                                    Rectangle {
                                                        id: barAhPill
                                                        height: 24; width: barAhTxt.implicitWidth + 14; radius: 7
                                                        color: win.themeHub.barAutoHide ? Qt.rgba(win.glowA.r, win.glowA.g, win.glowA.b, 0.18) : "#242833"
                                                        border.width: 1; border.color: win.themeHub.barAutoHide ? win.glowA : "#353A47"
                                                        Text { id: barAhTxt; anchors.centerIn: parent; text: win.themeHub.barAutoHide ? win.tx("Auto-hide on app focus: On", "Tự động ẩn khi focus app: Bật") : win.tx("Auto-hide on app focus: Off", "Tự động ẩn khi focus app: Tắt"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: "#F8FAFC" }
                                                        MouseArea {
                                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                win.themeHub.setBarAutoHide(!win.themeHub.barAutoHide)
                                                            }
                                                        }
                                                    }
                                                }

                                                Text { text: win.tx("Bar Position (pick 1 of 4 edges)", "Vị trí Thanh Bar (chọn 1 trong 4 cạnh)"); font.family: "Segoe UI"; font.pixelSize: 11; color: "#A3AAB8" }
                                                Row {
                                                    width: parent.width; spacing: 8
                                                    Repeater {
                                                        model: [
                                                            { k: "top",    lbl: win.tx("Top",    "Trên") },
                                                            { k: "bottom", lbl: win.tx("Bottom", "Dưới") },
                                                            { k: "left",   lbl: win.tx("Left",   "Trái") },
                                                            { k: "right",  lbl: win.tx("Right",  "Phải") }
                                                        ]
                                                        delegate: EdgeOptionTile {
                                                            id: barEdgePickDel
                                                            required property var modelData
                                                            width: (parent.width - 24) / 4
                                                            edgeKey: modelData.k; label: modelData.lbl
                                                            selected: win.themeHub.barEdge === modelData.k
                                                            accentColor: win.glowA
                                                            onPicked: win.themeHub.setBarEdge(barEdgePickDel.modelData.k)
                                                        }
                                                    }
                                                }

                                                Row {
                                                    visible: !win.isM3Preview
                                                    width: parent.width; spacing: 8
                                                    Repeater {
                                                        model: [
                                                            { k: "transparent", lbl: win.tx("Transparent (Islands)", "Trong suốt (Đảo nổi)") },
                                                            { k: "blur",        lbl: win.tx("Frosted Glass (Blur)",  "Kính mờ (Blur)") },
                                                            { k: "straight",    lbl: win.tx("Solid",                 "Nền đặc (Solid)") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: barStylePickDel
                                                            required property var modelData
                                                            readonly property bool sel: win.themeHub.barStyle === modelData.k
                                                            width: (parent.width - 16) / 3; height: 32; radius: 8
                                                            color: sel ? "#282D38" : "#16181D"
                                                            border.width: 1; border.color: sel ? win.glowA : "#2D313B"
                                                            Text { anchors.centerIn: parent; text: barStylePickDel.modelData.lbl; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: sel ? Font.Bold : Font.Normal; color: "#F8FAFC" }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setBarStyle(barStylePickDel.modelData.k) }
                                                        }
                                                    }
                                                }

                                                Rectangle {
                                                    visible: win.isM3Preview
                                                    readonly property bool pinOn: { const _ = win.uiTick; return ConfigStore.boolValue("m3.bar.showPinButton", false) }
                                                    width: parent.width; height: 38; radius: 9
                                                    color: "#16181D"; border.width: 1; border.color: pinOn ? win.glowA : "#2D313B"
                                                    Row {
                                                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                                        Text { width: parent.width - 46; anchors.verticalCenter: parent.verticalCenter; text: win.tx("Show auto-hide lock button on Bar / Unified", "Hiện nút khóa tự động ẩn trên Bar / Gộp Dock"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Medium; color: "#F8FAFC" }
                                                        StudioSwitch { anchors.verticalCenter: parent.verticalCenter; checked: parent.parent.pinOn }
                                                    }
                                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.m3Set("m3.bar.showPinButton", !ConfigStore.boolValue("m3.bar.showPinButton", false)) }
                                                }
                                            }
                                        }

                                        // Khối 2: Thanh Ứng dụng (Dock)
                                        Rectangle {
                                            width: parent.width; height: dockCfgCol.implicitHeight + 22; radius: 14
                                            color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                            Column {
                                                id: dockCfgCol
                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 13 }
                                                spacing: 9

                                                Row {
                                                    width: parent.width; spacing: 8
                                                    Text { text: win.tx("APP DOCK", "THANH DOCK ỨNG DỤNG"); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: win.glowB; anchors.verticalCenter: parent.verticalCenter; width: parent.width - dockAhPill.width - (win.isM3Preview ? 0 : dockMagPill.width + 8) - 8 }
                                                    Rectangle {
                                                        id: dockMagPill
                                                        visible: !win.isM3Preview
                                                        height: 24; width: dockMagTxt.implicitWidth + 14; radius: 7
                                                        color: win.themeHub.dockMagnify ? Qt.rgba(win.glowB.r, win.glowB.g, win.glowB.b, 0.18) : "#242833"
                                                        border.width: 1; border.color: win.themeHub.dockMagnify ? win.glowB : "#353A47"
                                                        Text { id: dockMagTxt; anchors.centerIn: parent; text: win.themeHub.dockMagnify ? win.tx("Magnify: On", "Phóng to: Bật") : win.tx("Magnify: Off", "Phóng to: Tắt"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: "#F8FAFC" }
                                                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setDockMagnify(!win.themeHub.dockMagnify) }
                                                    }
                                                    Rectangle {
                                                        id: dockAhPill
                                                        height: 24; width: dockAhTxt.implicitWidth + 14; radius: 7
                                                        color: win.themeHub.dockAutoHide ? Qt.rgba(win.glowB.r, win.glowB.g, win.glowB.b, 0.18) : "#242833"
                                                        border.width: 1; border.color: win.themeHub.dockAutoHide ? win.glowB : "#353A47"
                                                        Text { id: dockAhTxt; anchors.centerIn: parent; text: win.themeHub.dockAutoHide ? win.tx("Auto-hide on app focus: On", "Tự động ẩn khi focus app: Bật") : win.tx("Auto-hide on app focus: Off", "Tự động ẩn khi focus app: Tắt"); font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: "#F8FAFC" }
                                                        MouseArea {
                                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                            onClicked: {
                                                                win.themeHub.setDockAutoHide(!win.themeHub.dockAutoHide)
                                                            }
                                                        }
                                                    }
                                                }

                                                Text { text: win.tx("Dock Position (pick 1 of 4 edges)", "Vị trí Thanh Dock (chọn 1 trong 4 cạnh)"); font.family: "Segoe UI"; font.pixelSize: 11; color: "#A3AAB8" }
                                                Row {
                                                    width: parent.width; spacing: 8
                                                    Repeater {
                                                        model: [
                                                            { k: "bottom", lbl: win.tx("Bottom", "Dưới") },
                                                            { k: "top",    lbl: win.tx("Top",    "Trên") },
                                                            { k: "left",   lbl: win.tx("Left",   "Trái") },
                                                            { k: "right",  lbl: win.tx("Right",  "Phải") }
                                                        ]
                                                        delegate: EdgeOptionTile {
                                                            id: dockEdgePickDel
                                                            required property var modelData
                                                            width: (parent.width - 24) / 4
                                                            edgeKey: modelData.k; label: modelData.lbl
                                                            selected: win.themeHub.dockEdge === modelData.k
                                                            accentColor: win.glowB
                                                            onPicked: win.themeHub.setDockEdge(dockEdgePickDel.modelData.k)
                                                        }
                                                    }
                                                }

                                                // Chỉ SekaiPop: 4 kiểu Dock + Icon Shape + Size
                                                Row {
                                                    visible: !win.isM3Preview
                                                    width: parent.width; spacing: 6
                                                    Repeater {
                                                        model: [
                                                            { k: "float",       lbl: win.tx("Float",        "Nổi tách") },
                                                            { k: "capsule",     lbl: win.tx("Capsule",      "Viên cong") },
                                                            { k: "blur",        lbl: win.tx("Blur Glass",   "Kính mờ (Blur)") },
                                                            { k: "transparent", lbl: win.tx("Transparent",  "Trong suốt") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: dockStylePickDel
                                                            required property var modelData
                                                            readonly property bool sel: win.themeHub.dockStyle === modelData.k
                                                            width: (parent.width - 18) / 4; height: 32; radius: 8
                                                            color: sel ? "#282D38" : "#16181D"
                                                            border.width: 1; border.color: sel ? win.glowB : "#2D313B"
                                                            Text { anchors.centerIn: parent; text: dockStylePickDel.modelData.lbl; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: sel ? Font.Bold : Font.Normal; color: "#F8FAFC" }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setDockStyle(dockStylePickDel.modelData.k) }
                                                        }
                                                    }
                                                }

                                                // Material You: 3 kiểu Dock (Viên thuốc / Kính mờ / Trong suốt)
                                                Row {
                                                    visible: win.isM3Preview
                                                    width: parent.width; spacing: 8
                                                    Repeater {
                                                        model: [
                                                            { k: "capsule",     lbl: win.tx("Pill",        "Viên thuốc") },
                                                            { k: "blur",        lbl: win.tx("Blur Glass",  "Kính mờ") },
                                                            { k: "transparent", lbl: win.tx("Transparent", "Trong suốt") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: m3DockStylePickDel
                                                            required property var modelData
                                                            readonly property bool sel: (modelData.k === "capsule" && win.themeHub.dockStyle !== "blur" && win.themeHub.dockStyle !== "transparent") || (win.themeHub.dockStyle === modelData.k)
                                                            width: (parent.width - 16) / 3; height: 32; radius: 8
                                                            color: sel ? "#282D38" : "#16181D"
                                                            border.width: 1; border.color: sel ? win.glowB : "#2D313B"
                                                            Text { anchors.centerIn: parent; text: m3DockStylePickDel.modelData.lbl; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: sel ? Font.Bold : Font.Normal; color: "#F8FAFC" }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setDockStyle(m3DockStylePickDel.modelData.k) }
                                                        }
                                                    }
                                                }

                                                Row {
                                                    visible: !win.isM3Preview
                                                    width: parent.width; spacing: 6
                                                    Repeater {
                                                        model: [
                                                            { k: "auto",   lbl: win.tx("Icon: Auto", "Icon: Tự động") },
                                                            { k: "circle", lbl: win.tx("Circle",     "Bo tròn") },
                                                            { k: "square", lbl: win.tx("Square",     "Phím vuông") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: dockShapeDel
                                                            required property var modelData
                                                            readonly property bool sel: win.themeHub.dockIconShape === modelData.k
                                                            width: Math.floor((parent.width - 164) / 3); height: 30; radius: 8
                                                            color: sel ? "#282D38" : "#16181D"
                                                            border.width: 1; border.color: sel ? win.glowB : "#2D313B"
                                                            Text { anchors.centerIn: parent; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: dockShapeDel.modelData.lbl; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: sel ? Font.Bold : Font.Normal; color: "#F8FAFC" }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setDockIconShape(dockShapeDel.modelData.k) }
                                                        }
                                                    }
                                                    Repeater {
                                                        model: [44, 48, 54, 60]
                                                        delegate: Rectangle {
                                                            id: dockSzDel
                                                            required property int modelData
                                                            readonly property bool sel: win.themeHub.dockTileSize === modelData
                                                            width: 32; height: 30; radius: 8
                                                            color: sel ? win.glowB : "#16181D"
                                                            border.width: 1; border.color: sel ? win.glowB : "#2D313B"
                                                            Text { anchors.centerIn: parent; text: String(dockSzDel.modelData); font.family: "Consolas"; font.pixelSize: 10; font.weight: Font.Bold; color: sel ? "#0F172A" : "#CBD5E1" }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setDockTileSize(dockSzDel.modelData) }
                                                        }
                                                    }
                                                }

                                                // Removed stray DWM Preview switches from Step 3 (moved cleanly to Step 4)
                                            }
                                        }
                                    }
                                }

                                // === BƯỚC 4: BẬT / TẮT TỪNG CỤM & WIDGET ===
                                Flickable {
                                    visible: win.currentStep === 3
                                    anchors.fill: parent
                                    clip: true; boundsBehavior: Flickable.StopAtBounds
                                    contentWidth: width; contentHeight: step3Col.implicitHeight + 8

                                    Column {
                                        id: step3Col
                                        width: parent.width
                                        spacing: 12

                                        Column {
                                            width: parent.width; spacing: 3
                                            Text { text: win.isM3Preview ? win.tx("Widgets & Extras (Material You)", "Widget & Tiện ích (Material You)") : win.tx("Bar, Dock & Widgets (SekaiPop)", "Cụm Bar, Dock & Widget (SekaiPop)"); font.family: "Segoe UI"; font.pixelSize: 21; font.weight: Font.Bold; color: "#FFFFFF" }
                                            Text { text: win.tx("Only shows components supported by your selected theme — toggle anytime.", "Chỉ hiển thị đúng các thành phần có trong giao diện bạn đang chọn — bật tắt trực tiếp ngay."); font.family: "Segoe UI"; font.pixelSize: 12; color: "#9BA3B4" }
                                        }

                                        Rectangle {
                                            visible: !win.isM3Preview
                                            width: parent.width; height: barModsCol.implicitHeight + 22; radius: 14
                                            color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                            Column {
                                                id: barModsCol
                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 13 }
                                                spacing: 8
                                                Text { text: win.tx("STATUS BAR MODULES (SEKAIPOP BAR)", "CỤM TRÊN THANH TRẠNG THÁI (SEKAIPOP BAR)"); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: win.glowA }
                                                Flow {
                                                    width: parent.width; spacing: 7
                                                    Repeater {
                                                        model: [
                                                            { k: "win",     l: win.tx("Active Window",   "Ứng dụng đang mở") },
                                                            { k: "media",   l: win.tx("Media Player",    "Trình phát nhạc") },
                                                            { k: "stats",   l: "CPU / GPU / RAM" },
                                                            { k: "tray",    l: win.tx("System Tray",     "Khay hệ thống") },
                                                            { k: "weather", l: win.tx("Temp & Weather",  "Nhiệt độ & Thời tiết") },
                                                            { k: "clock",   l: win.tx("Date & Clock",    "Ngày & Đồng hồ") },
                                                            { k: "bat",     l: win.tx("Laptop Battery",  "Pin Laptop") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: bmDel
                                                            required property var modelData
                                                            readonly property bool on: {
                                                                if (modelData.k === "win") return win.themeHub.barShowActiveWindow
                                                                if (modelData.k === "media") return win.themeHub.barShowMedia
                                                                if (modelData.k === "stats") return win.themeHub.barShowStats
                                                                if (modelData.k === "tray") return win.themeHub.barShowTray
                                                                if (modelData.k === "weather") return win.themeHub.barShowWeather
                                                                if (modelData.k === "clock") return win.themeHub.barShowClock
                                                                return win.themeHub.barShowBattery
                                                            }
                                                            height: 32; width: bmTxt.implicitWidth + 24; radius: 9
                                                            color: on ? Qt.rgba(win.glowA.r, win.glowA.g, win.glowA.b, 0.16) : "#16181D"
                                                            border.width: 1; border.color: on ? win.glowA : "#2D313B"
                                                            Text { id: bmTxt; anchors.centerIn: parent; text: (on ? "✓ " : "○ ") + bmDel.modelData.l; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: on ? Font.Bold : Font.Normal; color: on ? "#FFFFFF" : "#9CA3AF" }
                                                            MouseArea {
                                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    const k = bmDel.modelData.k
                                                                    if (k === "win") win.themeHub.setBarShowActiveWindow(!win.themeHub.barShowActiveWindow)
                                                                    else if (k === "media") win.themeHub.setBarShowMedia(!win.themeHub.barShowMedia)
                                                                    else if (k === "stats") win.themeHub.setBarShowStats(!win.themeHub.barShowStats)
                                                                    else if (k === "tray") win.themeHub.setBarShowTray(!win.themeHub.barShowTray)
                                                                    else if (k === "weather") win.themeHub.setBarShowWeather(!win.themeHub.barShowWeather)
                                                                    else if (k === "clock") win.themeHub.setBarShowClock(!win.themeHub.barShowClock)
                                                                    else win.themeHub.setBarShowBattery(!win.themeHub.barShowBattery)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle {
                                            visible: !win.isM3Preview
                                            width: parent.width; height: dockModsCol.implicitHeight + 22; radius: 14
                                            color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                            Column {
                                                id: dockModsCol
                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 13 }
                                                spacing: 8
                                                Text { text: win.tx("DOCK UTILITIES (SEKAIPOP)", "NÚT TIỆN ÍCH TRÊN DOCK (SEKAIPOP)"); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: win.glowB }
                                                Flow {
                                                    width: parent.width; spacing: 7
                                                    Repeater {
                                                        model: [
                                                            { k: "finder", l: "Spotlight" },
                                                            { k: "clip",   l: "Clipboard" },
                                                            { k: "drop",   l: win.tx("Drop Shelf",   "Kệ thả tệp") },
                                                            { k: "timer",  l: win.tx("Timer",        "Hẹn giờ") },
                                                            { k: "files",  l: win.tx("Quick Files",  "Tệp nhanh") },
                                                            { k: "trash",  l: win.tx("Recycle Bin",  "Thùng rác") },
                                                            { k: "media",  l: win.tx("Music Button", "Nút Nhạc") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: dmDel
                                                            required property var modelData
                                                            readonly property bool on: {
                                                                if (modelData.k === "finder") return win.themeHub.dockShowFinder
                                                                if (modelData.k === "clip") return win.themeHub.dockShowClipboard
                                                                if (modelData.k === "drop") return win.themeHub.dockShowDropShelf
                                                                if (modelData.k === "timer") return win.themeHub.dockShowTimer
                                                                if (modelData.k === "files") return win.themeHub.dockShowFiles
                                                                if (modelData.k === "trash") return win.themeHub.dockShowTrash
                                                                return win.themeHub.dockShowMedia
                                                            }
                                                            height: 32; width: dmTxt.implicitWidth + 24; radius: 9
                                                            color: on ? Qt.rgba(win.glowB.r, win.glowB.g, win.glowB.b, 0.16) : "#16181D"
                                                            border.width: 1; border.color: on ? win.glowB : "#2D313B"
                                                            Text { id: dmTxt; anchors.centerIn: parent; text: (on ? "✓ " : "○ ") + dmDel.modelData.l; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: on ? Font.Bold : Font.Normal; color: on ? "#FFFFFF" : "#9CA3AF" }
                                                            MouseArea {
                                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    const k = dmDel.modelData.k
                                                                    if (k === "finder") win.themeHub.setDockShowFinder(!win.themeHub.dockShowFinder)
                                                                    else if (k === "clip") win.themeHub.setDockShowClipboard(!win.themeHub.dockShowClipboard)
                                                                    else if (k === "drop") win.themeHub.setDockShowDropShelf(!win.themeHub.dockShowDropShelf)
                                                                    else if (k === "timer") win.themeHub.setDockShowTimer(!win.themeHub.dockShowTimer)
                                                                    else if (k === "files") win.themeHub.setDockShowFiles(!win.themeHub.dockShowFiles)
                                                                    else if (k === "trash") win.themeHub.setDockShowTrash(!win.themeHub.dockShowTrash)
                                                                    else win.themeHub.setDockShowMedia(!win.themeHub.dockShowMedia)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle {
                                            width: parent.width; height: wgtModsCol.implicitHeight + 22; radius: 14
                                            color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                            Column {
                                                id: wgtModsCol
                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 13 }
                                                spacing: 8
                                                Text {
                                                    text: win.isM3Preview ? win.tx("MATERIAL YOU WIDGETS (DESKTOP)", "WIDGET MATERIAL YOU (MÀN HÌNH NỀN)") : win.tx("DESKTOP WIDGETS & VISUALIZER (SEKAIPOP)", "WIDGET MÀN HÌNH & SÓNG NHẠC (SEKAIPOP)")
                                                    font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: win.glowC
                                                }
                                                Flow {
                                                    width: parent.width; spacing: 7
                                                    Repeater {
                                                        model: win.isM3Preview
                                                            ? [
                                                                { k: "clock",    l: win.tx("M3 Clock",     "Đồng hồ M3") },
                                                                { k: "weather",  l: win.tx("Weather",      "Thời tiết") },
                                                                { k: "calendar", l: win.tx("Calendar",     "Lịch") },
                                                                { k: "todo",     l: win.tx("To-Do",        "Việc cần làm") },
                                                                { k: "notes",    l: win.tx("Sticky Notes", "Ghi chú") },
                                                                { k: "lyrics",   l: win.tx("Lyrics",       "Lời bài hát") }
                                                            ]
                                                            : [
                                                                { k: "clock",    l: win.tx("Clock",        "Đồng hồ") },
                                                                { k: "weather",  l: win.tx("Weather",      "Thời tiết") },
                                                                { k: "calendar", l: win.tx("Calendar",     "Lịch") },
                                                                { k: "profile",  l: win.tx("Profile",      "Hồ sơ") },
                                                                { k: "todo",     l: win.tx("To-Do",        "Việc cần làm") },
                                                                { k: "notes",    l: win.tx("Sticky Notes", "Ghi chú") },
                                                                { k: "lyrics",   l: win.tx("Lyrics",       "Lời bài hát") },
                                                                { k: "__vis",    l: win.tx("Visualizer",   "Sóng nhạc nền") },
                                                                { k: "__osd",    l: win.tx("Floating OSD", "Thanh OSD nổi") }
                                                            ]
                                                        delegate: Rectangle {
                                                            id: wmDel
                                                            required property var modelData
                                                            readonly property bool on: {
                                                                const _ = win.uiTick
                                                                if (modelData.k === "__vis") return VisualizerService.enabled
                                                                if (modelData.k === "__osd") return win.themeHub.osdEnabled
                                                                return win.isM3Preview
                                                                    ? ConfigStore.boolValue("m3.widget." + modelData.k + ".visible", modelData.k === "clock")
                                                                    : win.themeHub.widgetVisible(modelData.k)
                                                            }
                                                            height: 32; width: wmTxt.implicitWidth + 24; radius: 9
                                                            color: on ? Qt.rgba(win.glowC.r, win.glowC.g, win.glowC.b, 0.16) : "#16181D"
                                                            border.width: 1; border.color: on ? win.glowC : "#2D313B"
                                                            Text { id: wmTxt; anchors.centerIn: parent; text: (on ? "✓ " : "○ ") + wmDel.modelData.l; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: on ? Font.Bold : Font.Normal; color: on ? "#FFFFFF" : "#9CA3AF" }
                                                            MouseArea {
                                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    const k = wmDel.modelData.k
                                                                    if (k === "__vis") VisualizerService.enabled = !VisualizerService.enabled
                                                                    else if (k === "__osd") win.themeHub.setOsdEnabled(!win.themeHub.osdEnabled)
                                                                    else if (win.isM3Preview) {
                                                                        const defV = (k === "clock")
                                                                        win.m3Set("m3.widget." + k + ".visible", !ConfigStore.boolValue("m3.widget." + k + ".visible", defV))
                                                                    } else {
                                                                        win.themeHub.setWidgetVisible(k, !win.themeHub.widgetVisible(k))
                                                                    }
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle {
                                            visible: win.isM3Preview
                                            width: parent.width; height: m3ExtrasCol.implicitHeight + 22; radius: 14
                                            color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                            Column {
                                                id: m3ExtrasCol
                                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 13 }
                                                spacing: 8
                                                Text { text: win.tx("UTILITIES, PREVIEWS & TERMINAL (MATERIAL YOU)", "TIỆN ÍCH, XEM TRƯỚC & TERMINAL (MATERIAL YOU)"); font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: win.glowB }
                                                Flow {
                                                    width: parent.width; spacing: 7
                                                    Repeater {
                                                        model: [
                                                            { k: "medHide",  l: win.tx("Auto-hide Media",          "Tự ẩn Widget nhạc") },
                                                            { k: "corners",  l: win.tx("18px Screen Corners",      "Bo góc màn hình 18px") },
                                                            { k: "pinBtn",   l: win.tx("Auto-hide Lock Button",    "Nút khóa ẩn trên Bar") },
                                                            { k: "prevStd",  l: win.tx("DWM Preview (Dock)",       "Xem trước DWM (Dock riêng)") },
                                                            { k: "prevUni",  l: win.tx("DWM Preview (Unified)",    "Xem trước DWM (Gộp Dock)") },
                                                            { k: "termSync", l: win.tx("Sync Terminal Palette",    "Đồng bộ màu Terminal") },
                                                            { k: "termBdl",  l: win.tx("Borderless Terminal",      "Terminal không viền") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: m3ExDel
                                                            required property var modelData
                                                            readonly property bool on: {
                                                                const _ = win.uiTick
                                                                if (modelData.k === "medHide") return ConfigStore.boolValue("m3.media.autoHide", true)
                                                                if (modelData.k === "corners") return ConfigStore.boolValue("m3.corners.enabled", true)
                                                                if (modelData.k === "pinBtn")  return ConfigStore.boolValue("m3.bar.showPinButton", false)
                                                                if (modelData.k === "prevStd") return ConfigStore.boolValue("m3.dock.previewStandalone", false)
                                                                if (modelData.k === "prevUni") return ConfigStore.boolValue("m3.dock.previewUnified", false)
                                                                if (modelData.k === "termSync") return typeof TerminalService !== "undefined" && TerminalService.syncColorsEnabled
                                                                return typeof TerminalService !== "undefined" && !!TerminalService.borderless
                                                            }
                                                            height: 32; width: m3ExTxt.implicitWidth + 24; radius: 9
                                                            color: on ? Qt.rgba(win.glowB.r, win.glowB.g, win.glowB.b, 0.16) : "#16181D"
                                                            border.width: 1; border.color: on ? win.glowB : "#2D313B"
                                                            Text { id: m3ExTxt; anchors.centerIn: parent; text: (on ? "✓ " : "○ ") + m3ExDel.modelData.l; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: on ? Font.Bold : Font.Normal; color: on ? "#FFFFFF" : "#9CA3AF" }
                                                            MouseArea {
                                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                                onClicked: {
                                                                    const k = m3ExDel.modelData.k
                                                                    if (k === "medHide") win.m3Set("m3.media.autoHide", !ConfigStore.boolValue("m3.media.autoHide", true))
                                                                    else if (k === "corners") win.m3Set("m3.corners.enabled", !ConfigStore.boolValue("m3.corners.enabled", true))
                                                                    else if (k === "pinBtn") win.m3Set("m3.bar.showPinButton", !ConfigStore.boolValue("m3.bar.showPinButton", false))
                                                                    else if (k === "prevStd") win.m3Set("m3.dock.previewStandalone", !ConfigStore.boolValue("m3.dock.previewStandalone", false))
                                                                    else if (k === "prevUni") win.m3Set("m3.dock.previewUnified", !ConfigStore.boolValue("m3.dock.previewUnified", false))
                                                                    else if (k === "termSync" && typeof TerminalService !== "undefined") TerminalService.setSyncColorsEnabled(!TerminalService.syncColorsEnabled)
                                                                    else if (k === "termBdl" && typeof TerminalService !== "undefined" && TerminalService.borderless !== undefined) TerminalService.setBorderless(!TerminalService.borderless)
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // === BƯỚC 5: HỆ THỐNG, GAME MODE & PHÍM TẮT ===
                                Flickable {
                                    visible: win.currentStep === 4
                                    anchors.fill: parent
                                    clip: true; boundsBehavior: Flickable.StopAtBounds
                                    contentWidth: width; contentHeight: step4Col.implicitHeight + 8

                                    Column {
                                        id: step4Col
                                        width: parent.width
                                        spacing: 12

                                        Column {
                                            width: parent.width; spacing: 3
                                            Text { text: win.tx("System, Game Mode & Shortcuts", "Hệ thống, Chơi game & Phím tắt"); font.family: "Segoe UI"; font.pixelSize: 21; font.weight: Font.Bold; color: "#FFFFFF" }
                                            Text { text: win.tx("Tune performance behavior and review essential global hotkeys.", "Cấu hình trải nghiệm mượt nhất và ghi nhớ 4 phím tắt dùng hằng ngày."); font.family: "Segoe UI"; font.pixelSize: 12; color: "#9BA3B4" }
                                        }

                                        Grid {
                                            width: parent.width; columns: 2; columnSpacing: 10; rowSpacing: 10
                                            Repeater {
                                                model: [
                                                    { k: "startup",  t: win.tx("Launch at Windows Startup",   "Khởi động cùng Windows"),   d: win.tx("Start SekaiDesk on sign-in",                        "Tự bật khi đăng nhập máy") },
                                                    { k: "gamemode", t: win.tx("Auto Game Mode",              "Chế độ Chơi game tự động"), d: win.tx("Hibernate in <0.2s with zero FPS drop",             "Ngủ đông <0.2s không tụt FPS") },
                                                    { k: "alttab",   t: win.tx("Custom Alt-Tab",              "Alt tab đặc biệt"),         d: win.tx("Default off since v0.4.1 for max performance",      "Mặc định tắt từ v0.4.1 để tối đa hiệu năng") },
                                                    { k: "deskmenu", t: win.tx("Custom Desktop Context Menu", "Menu chuột phải Desktop"),  d: win.tx("Hold Shift+Right Click for stock Windows menu",     "Giữ Shift+Chuột phải cho Windows") }
                                                ]
                                                delegate: Rectangle {
                                                    id: sysTglDel
                                                    required property var modelData
                                                    readonly property bool on: {
                                                        if (modelData.k === "startup") return SystemControl.launchAtStartup
                                                        if (modelData.k === "gamemode") return GameModeService.autoDetect
                                                        if (modelData.k === "alttab") return SystemControl.customAltTabEnabled
                                                        return SystemControl.customDesktopMenuEnabled
                                                    }
                                                    width: (parent.width - 10) * 0.5; height: 62; radius: 12
                                                    color: "#1B1D23"
                                                    border.width: 1; border.color: on ? win.glowA : "#2C303A"
                                                    Row {
                                                        anchors.fill: parent; anchors.leftMargin: 13; anchors.rightMargin: 13; spacing: 8
                                                        Column {
                                                            width: parent.width - 50; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                                                            Text { width: parent.width; elide: Text.ElideRight; text: sysTglDel.modelData.t; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                                                            Text { width: parent.width; elide: Text.ElideRight; text: sysTglDel.modelData.d; font.family: "Segoe UI"; font.pixelSize: 10; color: "#8B93A1" }
                                                        }
                                                        StudioSwitch { anchors.verticalCenter: parent.verticalCenter; checked: sysTglDel.on }
                                                    }
                                                    MouseArea {
                                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            const k = sysTglDel.modelData.k
                                                            if (k === "startup") SystemControl.setLaunchAtStartup(!SystemControl.launchAtStartup)
                                                            else if (k === "gamemode") GameModeService.autoDetect = !GameModeService.autoDetect
                                                            else if (k === "alttab") SystemControl.setCustomAltTabEnabled(!SystemControl.customAltTabEnabled)
                                                            else SystemControl.setCustomDesktopMenuEnabled(!SystemControl.customDesktopMenuEnabled)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Rectangle {
                                            width: parent.width; height: 54; radius: 12
                                            color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                            Row {
                                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 8
                                                Column {
                                                    width: parent.width - tbModeRow.width - 8; anchors.verticalCenter: parent.verticalCenter
                                                    Text { text: win.tx("Hide Native Windows Taskbar", "Ẩn Thanh tác vụ Windows gốc"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold; color: "#FFFFFF" }
                                                    Text { text: win.tx("Press Ctrl + Alt + T anytime to toggle temporarily", "Bấm Ctrl + Alt + T bất cứ lúc nào để hiện tạm"); font.family: "Segoe UI"; font.pixelSize: 10; color: "#8B93A1" }
                                                }
                                                Row {
                                                    id: tbModeRow; anchors.verticalCenter: parent.verticalCenter; spacing: 5
                                                    Repeater {
                                                        model: [
                                                            { k: "primary", l: win.tx("Primary",  "Màn chính") },
                                                            { k: "all",     l: win.tx("All",      "Tất cả") },
                                                            { k: "off",     l: win.tx("Show",     "Hiện lại") }
                                                        ]
                                                        delegate: Rectangle {
                                                            id: tbPickDel
                                                            required property var modelData
                                                            readonly property bool sel: win.themeHub.taskbarHideMode === modelData.k
                                                            height: 28; width: tbLbl.implicitWidth + 16; radius: 7
                                                            color: sel ? win.glowB : "#252934"
                                                            Text { id: tbLbl; anchors.centerIn: parent; text: tbPickDel.modelData.l; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold; color: sel ? "#0F172A" : "#E2E8F0" }
                                                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.themeHub.setTaskbarHideMode(tbPickDel.modelData.k) }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Grid {
                                            width: parent.width; columns: 2; columnSpacing: 10; rowSpacing: 8
                                            Repeater {
                                                model: [
                                                    { k: "Alt + Space",        d: win.tx("Open Spotlight search & calculator",   "Mở Spotlight tìm app & tính nhanh") },
                                                    { k: "Ctrl + Alt + A",     d: win.tx("Toggle Control Center / Quick Panel",  "Mở Điện thoại / Trung tâm điều khiển") },
                                                    { k: "Ctrl + Alt + Enter", d: win.tx("Launch color-synced Terminal",         "Mở Terminal đồng bộ màu hình nền") },
                                                    { k: "Ctrl + Alt + G",     d: win.tx("Toggle Game Mode manually",            "Bật / tắt nhanh Chế độ Chơi game") }
                                                ]
                                                delegate: Rectangle {
                                                    id: hkDel
                                                    required property var modelData
                                                    width: (parent.width - 10) * 0.5; height: 42; radius: 10
                                                    color: "#1B1D23"; border.width: 1; border.color: "#2C303A"
                                                    Row {
                                                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                                                        Rectangle {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            height: 22; width: hkKeyTxt.implicitWidth + 12; radius: 6
                                                            color: "#242834"
                                                            Text { id: hkKeyTxt; anchors.centerIn: parent; text: hkDel.modelData.k; font.family: "Consolas"; font.pixelSize: 10; font.weight: Font.Bold; color: win.glowA }
                                                        }
                                                        Text { width: parent.width - hkKeyTxt.implicitWidth - 22; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: hkDel.modelData.d; font.family: "Segoe UI"; font.pixelSize: 10; color: "#CBD5E1" }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // THANH ĐIỀU HƯỚNG DƯỚI CỘT GIỮA
                            Item {
                                id: centerFooter
                                anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                                height: 46

                                Rectangle {
                                    anchors { top: parent.top; left: parent.left; right: parent.right }
                                    height: 1; color: "#242730"
                                }

                                Rectangle {
                                    visible: win.currentStep > 0
                                    anchors { left: parent.left; bottom: parent.bottom }
                                    width: 108; height: 34; radius: 8
                                    color: backMa.containsMouse ? "#252932" : "#1C1E24"
                                    border.width: 1; border.color: "#313643"
                                    Text { anchors.centerIn: parent; text: win.tx("← Back", "← Quay lại"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: "#E2E8F0" }
                                    MouseArea { id: backMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.goToStep(win.currentStep - 1) }
                                }

                                Text {
                                    anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: nextBtnRect.verticalCenter }
                                    text: win.tx("Step ", "Bước ") + (win.currentStep + 1) + " / " + win.totalSteps
                                    font.family: "Segoe UI"; font.pixelSize: 12
                                    color: "#8B93A1"
                                }

                                Rectangle {
                                    id: nextBtnRect
                                    anchors { right: parent.right; bottom: parent.bottom }
                                    width: nextBtnTxt.implicitWidth + 32; height: 34; radius: 8
                                    color: nextMa.containsMouse ? "#E2E8F0" : "#FFFFFF"
                                    scale: nextMa.pressed ? 0.97 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 100 } }
                                    Text {
                                        id: nextBtnTxt; anchors.centerIn: parent
                                        text: win.currentStep === win.totalSteps - 1
                                              ? (win.celebrating ? win.tx("Finishing... ✨", "Đang hoàn tất... ✨") : win.tx("Done & Apply", "Hoàn tất & Áp dụng"))
                                              : win.tx("Next →", "Tiếp theo →")
                                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                        color: "#0F172A"
                                    }
                                    MouseArea {
                                        id: nextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (win.currentStep < win.totalSteps - 1) win.goToStep(win.currentStep + 1)
                                            else win.finishTour()
                                        }
                                    }
                                }
                            }
                        }

                        // -----------------------------------------------------
                        // CỘT PHẢI (272px): MÔ PHỎNG DESKTOP LIVE + CẤU HÌNH ĐANG ÁP DỤNG
                        // -----------------------------------------------------
                        Column {
                            id: previewCol
                            width: 272
                            height: parent.height
                            spacing: 12

                            Rectangle {
                                width: 1; height: parent.height
                                visible: false
                            }

                            Row {
                                width: parent.width; height: 22; spacing: 6
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - previewModeTxt.implicitWidth - 6
                                    text: win.tx("LIVE DESKTOP PREVIEW", "MÔ PHỎNG DESKTOP")
                                    font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: "#8B93A1"
                                }
                                Text {
                                    id: previewModeTxt
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: win.themeHub.unifiedBarDock ? win.tx("Unified Bar+Dock", "Đang gộp Bar+Dock") : ("Bar " + win.edgeLabel(win.themeHub.barEdge) + " · Dock " + win.edgeLabel(win.themeHub.dockEdge))
                                    font.family: "Segoe UI"; font.pixelSize: 10; color: "#CBD5E1"
                                }
                            }

                            // Khung màn hình thu nhỏ 16:10 trên ảnh nền thật
                            Rectangle {
                                id: liveScreenFrame
                                width: parent.width
                                height: 168
                                radius: 12
                                color: "#0D1016"
                                border.width: 1; border.color: "#323746"
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    source: win.isM3Preview
                                        ? "qrc:/qml/onboarding/m3-preview.jpg"
                                        : "qrc:/qml/onboarding/pjsk-preview.jpg"
                                    fillMode: Image.PreserveAspectCrop
                                    smooth: true; mipmap: true
                                    opacity: 0.72
                                }
                                Rectangle {
                                    anchors.fill: parent
                                    color: Qt.rgba(10/255, 13/255, 20/255, 0.36)
                                }

                                // Đồng hồ thu nhỏ
                                Column {
                                    readonly property bool vis: {
                                        const _ = win.uiTick
                                        return win.isM3Preview ? ConfigStore.boolValue("m3.widget.clock.visible", true) : win.themeHub.wClockVisible
                                    }
                                    visible: vis
                                    anchors.centerIn: parent; anchors.verticalCenterOffset: -12
                                    spacing: 0
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "04:20"; font.family: "Segoe UI"; font.pixelSize: 22; font.weight: Font.Normal; color: "#FFFFFF" }
                                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: win.tx("Today", "Hôm nay"); font.family: "Segoe UI"; font.pixelSize: 9; color: "#E2E8F0" }
                                }

                                Row {
                                    anchors.centerIn: parent; anchors.verticalCenterOffset: 22
                                    spacing: 5
                                    Repeater {
                                        model: [
                                            { k: "weather",  l: "26°" },
                                            { k: "calendar", l: win.tx("Cal", "Lịch") },
                                            { k: "todo",     l: win.tx("Todo", "Việc") },
                                            { k: "notes",    l: "Note" },
                                            { k: "lyrics",   l: "Lyrics" }
                                        ]
                                        delegate: Rectangle {
                                            id: prevWgtChip
                                            required property var modelData
                                            readonly property bool vis: {
                                                const _ = win.uiTick
                                                return win.isM3Preview
                                                    ? ConfigStore.boolValue("m3.widget." + modelData.k + ".visible", false)
                                                    : win.themeHub.widgetVisible(modelData.k)
                                            }
                                            visible: vis
                                            height: 18; width: prevWgtTxt.implicitWidth + 10; radius: 6
                                            color: Qt.rgba(15/255, 18/255, 26/255, 0.78)
                                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25)
                                            Text { id: prevWgtTxt; anchors.centerIn: parent; text: prevWgtChip.modelData.l; font.family: "Segoe UI"; font.pixelSize: 8; font.weight: Font.Bold; color: "#F8FAFC" }
                                        }
                                    }
                                }

                                readonly property string bEdge: win.themeHub.barEdge
                                readonly property string dEdge: win.themeHub.dockEdge
                                readonly property bool bVert: bEdge === "left" || bEdge === "right"
                                readonly property bool dVert: dEdge === "left" || dEdge === "right"
                                readonly property bool unified: bEdge === dEdge

                                // Thanh Bar thu nhỏ chạy mượt 4 cạnh
                                Rectangle {
                                    id: prevBarStrip
                                    z: 5
                                    x: liveScreenFrame.bEdge === "right" ? parent.width - width - 6 : 6
                                    y: liveScreenFrame.bEdge === "bottom" ? parent.height - height - 6 : 6
                                    width: liveScreenFrame.bVert ? (liveScreenFrame.unified ? 22 : 16) : (parent.width - 12)
                                    height: liveScreenFrame.bVert ? (parent.height - 12) : (liveScreenFrame.unified ? 22 : 16)
                                    radius: 9
                                    color: Qt.rgba(15/255, 18/255, 28/255, 0.86)
                                    border.width: 1.5; border.color: win.glowA
                                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                                    Flow {
                                        anchors.centerIn: parent; spacing: 3
                                        flow: liveScreenFrame.bVert ? Flow.TopToBottom : Flow.LeftToRight
                                        Repeater {
                                            model: [true, true, true, true, true]
                                            delegate: Rectangle {
                                                required property int index
                                                width: 6; height: 6; radius: 3
                                                color: index % 2 === 0 ? win.glowA : win.glowB
                                            }
                                        }
                                    }
                                }

                                // Thanh Dock thu nhỏ (khi tách riêng)
                                Rectangle {
                                    id: prevDockStrip
                                    visible: !liveScreenFrame.unified
                                    z: 5
                                    x: liveScreenFrame.dEdge === "left" ? 6 : (liveScreenFrame.dEdge === "right" ? parent.width - width - 6 : Math.round((parent.width - width) * 0.5))
                                    y: liveScreenFrame.dEdge === "top" ? 6 : (liveScreenFrame.dEdge === "bottom" ? parent.height - height - 6 : Math.round((parent.height - height) * 0.5))
                                    width: liveScreenFrame.dVert ? 22 : 124
                                    height: liveScreenFrame.dVert ? 104 : 22
                                    radius: 10
                                    color: Qt.rgba(15/255, 18/255, 28/255, 0.86)
                                    border.width: 1.5; border.color: win.glowB
                                    Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

                                    Flow {
                                        anchors.centerIn: parent; spacing: 4
                                        flow: liveScreenFrame.dVert ? Flow.TopToBottom : Flow.LeftToRight
                                        Repeater {
                                            model: 5
                                            delegate: Rectangle {
                                                required property int index
                                                width: 10; height: 10; radius: 3
                                                color: index % 2 === 0 ? win.glowB : win.glowA
                                            }
                                        }
                                    }
                                }
                            }

                            // Bảng Cấu hình đang áp dụng giống Mockup 2
                            Column {
                                width: parent.width; spacing: 8
                                Text {
                                    text: win.tx("ACTIVE CONFIGURATION", "CẤU HÌNH ĐANG ÁP DỤNG")
                                    font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold; color: "#8B93A1"
                                }
                                Column {
                                    width: parent.width; spacing: 6
                                    Repeater {
                                        model: [
                                            { k: "Theme",       v: win.isM3Preview ? "Material You (End-4)" : "PJSK (" + win.themeHub.bandName + ")" },
                                            { k: "Bar & Dock",  v: win.themeHub.unifiedBarDock ? (win.tx("Unified @ ", "Gộp chung @ ") + win.edgeLabel(win.themeHub.barEdge)) : ("Bar " + win.edgeLabel(win.themeHub.barEdge) + " · Dock " + win.edgeLabel(win.themeHub.dockEdge)) },
                                            { k: win.isM3Preview ? win.tx("Corners", "Bo góc") : win.tx("Dark Mode", "Chế độ Tối"),
                                              v: (win.uiTick >= 0 && win.isM3Preview)
                                                  ? (ConfigStore.boolValue("m3.corners.enabled", true) ? win.tx("On", "Bật") : win.tx("Off", "Tắt"))
                                                  : (win.themeHub.phoneDarkMode ? win.tx("On", "Bật") : win.tx("Off", "Tắt"))
                                            },
                                            { k: "Game Mode",   v: GameModeService.autoDetect ? win.tx("Auto", "Tự động") : win.tx("Off", "Tắt") },
                                            { k: win.tx("Custom Alt-Tab", "Alt tab đ.biệt"), v: SystemControl.customAltTabEnabled ? win.tx("On", "Bật") : win.tx("Off (Max Perf)", "Tắt (Tối ưu)") }
                                        ]
                                        delegate: Item {
                                            id: cfgSummaryRow
                                            required property var modelData
                                            width: parent.width; height: 18
                                            Text { anchors.left: parent.left; text: cfgSummaryRow.modelData.k; font.family: "Segoe UI"; font.pixelSize: 11; color: "#8B93A1" }
                                            Text { anchors.right: parent.right; text: cfgSummaryRow.modelData.v; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: "#F1F5F9" }
                                        }
                                    }
                                }
                                Rectangle { width: parent.width; height: 1; color: "#242730" }
                                Text {
                                    width: parent.width; wrapMode: Text.WordWrap
                                    text: win.tx("Live preview updates immediately as you pick options on the left.", "Bản xem trước cập nhật trực tiếp mỗi khi bạn bấm tùy chọn bên trái.")
                                    font.family: "Segoe UI"; font.pixelSize: 10; color: "#8B93A1"; lineHeight: 1.3
                                }
                            }
                        }
                    }
                }
            }

            // Lớp Confetti chỉ kích hoạt khi ấn Hoàn tất
            Canvas {
                id: confettiCanvas
                anchors.fill: parent
                visible: win.celebrating
                z: 99
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const cf = confettiEngine.confetti
                    for (let j = 0; j < cf.length; ++j) {
                        const c = cf[j]
                        ctx.save()
                        ctx.globalAlpha = Math.max(0, c.alpha)
                        ctx.fillStyle = c.color
                        ctx.translate(c.x, c.y)
                        ctx.rotate(c.rot)
                        ctx.fillRect(-c.size * 0.5, -c.size * 0.3, c.size, c.size * 0.6)
                        ctx.restore()
                    }
                }
            }
        }
    }
}
