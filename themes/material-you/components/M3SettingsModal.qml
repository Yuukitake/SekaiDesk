import QtQuick
import Quickshell
import SekaiDesk

PanelWindow {
    id: m3SettingsWin
    required property var m3Root

    visible: m3Root.settingsModalOpen
    readonly property int targetW: 700
    readonly property int targetH: Math.min(548, Math.max(440, m3Root.sh - 96))
    property string activeSection: "appearance"
    property bool draggingNow: false
    property double lastDragMs: 0
    property int savedX: -9999
    property int savedY: -9999
    readonly property int targetX: (savedX >= 0 && savedX <= Math.max(0, m3Root.sw - 80)) ? savedX : Math.round((m3Root.sw - targetW) * 0.5)
    readonly property int targetY: (savedY >= 40 && savedY <= Math.max(40, m3Root.sh - 80)) ? savedY : Math.round((m3Root.sh - targetH) * 0.5)

    function syncGeo() {
        if (!draggingNow)
            setPanelGeometry(targetX, targetY, targetW, targetH)
    }

    function beginDrag() {
        draggingNow = true
        lastDragMs = Date.now()
        beginNativeDrag(0, 44, m3Root.sw - 80, m3Root.sh - 80)
    }
    function stepDrag() {
        if (!draggingNow) return
        const now = Date.now()
        if ((now - lastDragMs) >= 16) {
            lastDragMs = now
            stepNativeDrag()
        }
    }
    function endDrag() {
        if (!draggingNow) return
        stepNativeDrag()
        endNativeDrag()
        savedX = x
        savedY = y
        draggingNow = false
    }
    function cancelDrag() {
        if (!draggingNow) return
        endNativeDrag()
        draggingNow = false
    }

    readonly property var sectionsModel: [
        { id: "appearance", title: m3Root.tr("Theme & Colors",   "Giao diện & Màu"),   sub: m3Root.tr("Colors, wallpaper sync & corners",        "Màu sắc, đồng bộ nền & bo góc"),        ic: "palette",               fb: "✦" },
        { id: "bardock",    title: m3Root.tr("Bar & Dock",       "Thanh Bar & Dock"),  sub: m3Root.tr("Edges, style, auto-hide & dock tools",  "Vị trí, kiểu dáng, tự ẩn & tiện ích"),  ic: "toolbar",               fb: "▬" },
        { id: "desktop",    title: m3Root.tr("Desktop & Apps",   "Desktop & Ứng dụng"),sub: m3Root.tr("Alt-Tab, right-click menu & terminal",   "Alt tab, menu chuột phải & terminal"),  ic: "tune",                  fb: "◈" },
        { id: "system",     title: m3Root.tr("System & Updates", "Hệ thống & Cập nhật"),sub: m3Root.tr("Language, startup, presets & reset",   "Ngôn ngữ, khởi động & đặt lại"),        ic: "settings_applications", fb: "⚙" }
    ]

    function edgeLabel(edge) {
        if (edge === "top") return m3Root.tr("Top", "Trên")
        if (edge === "bottom") return m3Root.tr("Bottom", "Dưới")
        if (edge === "left") return m3Root.tr("Left", "Trái")
        if (edge === "right") return m3Root.tr("Right", "Phải")
        return String(edge || "").toUpperCase()
    }

    function currentSectionMeta() {
        for (let i = 0; i < sectionsModel.length; ++i) {
            if (sectionsModel[i].id === activeSection)
                return sectionsModel[i]
        }
        return sectionsModel[0]
    }

    x: targetX; y: targetY; width: targetW; height: targetH
    blurBehind: false
    color: "transparent"

    Timer {
        id: settingsFocusTimer
        interval: 45
        repeat: false
        onTriggered: {
            if (m3Root.settingsModalOpen) {
                m3SettingsWin.focusActivate()
                settingsCard.forceActiveFocus()
                settingsFocusRetryTimer.restart()
            }
        }
    }
    Timer {
        id: settingsFocusRetryTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (m3Root.settingsModalOpen && !settingsCard.activeFocus) {
                m3SettingsWin.focusActivate()
                settingsCard.forceActiveFocus()
            }
        }
    }

    Component.onCompleted: syncGeo()
    onTargetXChanged: syncGeo()
    onTargetYChanged: syncGeo()
    onTargetHChanged: syncGeo()
    onVisibleChanged: {
        if (visible) {
            syncGeo()
            focusActivate()
            settingsCard.forceActiveFocus()
            settingsFocusTimer.restart()
        } else {
            draggingNow = false
            settingsFocusTimer.stop()
            settingsFocusRetryTimer.stop()
        }
    }
    onWindowDeactivated: {
        if (m3Root.settingsModalOpen && !draggingNow) {
            m3Root.settingsModalClosedAt = Date.now()
            m3Root.settingsModalOpen = false
        }
    }

    // Reusable M3 Switch Pill component
    component M3Switch: Rectangle {
        id: m3SwRoot
        property bool checked: false
        width: 46; height: 26; radius: 13
        color: checked ? m3Root.colPrimary : m3Root.colSurfaceVariant
        NumberAnimation {
            id: m3SwAnim
            target: m3SwKnob
            property: "x"
            duration: 150
            easing.type: Easing.OutCubic
        }
        onCheckedChanged: {
            m3SwAnim.stop()
            m3SwAnim.from = m3SwKnob.x
            m3SwAnim.to = checked ? 23 : 3
            m3SwAnim.start()
        }
        Rectangle {
            id: m3SwKnob
            width: 20; height: 20; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            x: 3
            Component.onCompleted: x = m3SwRoot.checked ? 23 : 3
            color: m3SwRoot.checked ? m3Root.colOnPrimary : m3Root.colOnLayer1
        }
    }

    // Reusable Setting Row Card
    component M3ToggleCard: Rectangle {
        id: tCard
        property string title: ""
        property string subtitle: ""
        property bool checked: false
        signal toggled()

        width: parent ? parent.width : 400
        height: 54; radius: 16
        color: tMa.containsMouse ? m3Root.colLayer2 : m3Root.colLayer0
        border.width: 1
        border.color: tMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer0Border

        Row {
            anchors { left: parent.left; leftMargin: 14; right: tSw.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            Column {
                width: parent.width; spacing: 2
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: tCard.title
                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                    color: m3Root.colOnLayer0
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: tCard.subtitle
                    font.family: "Segoe UI"; font.pixelSize: 10
                    color: m3Root.colOnLayer1; opacity: 0.72
                }
            }
        }
        M3Switch {
            id: tSw
            anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
            checked: tCard.checked
        }
        MouseArea {
            id: tMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tCard.toggled()
        }
    }

    Rectangle {
        id: settingsCard
        focus: true
        anchors.fill: parent
        radius: 26
        color: m3Root.colLayer1
        border.width: 1; border.color: m3Root.colLayer0Border

        Keys.onEscapePressed: {
            m3Root.settingsModalClosedAt = Date.now()
            m3Root.settingsModalOpen = false
        }

        // =============================================================
        // LEFT SIDEBAR (macOS System Settings style)
        // =============================================================
        Rectangle {
            id: leftSidebar
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 12 }
            width: 204
            radius: 18
            color: m3Root.colLayer0
            border.width: 1; border.color: m3Root.colLayer0Border

            // Drag handle area on sidebar top
            MouseArea {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 54
                cursorShape: m3SettingsWin.draggingNow ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: m3SettingsWin.beginDrag()
                onPositionChanged: m3SettingsWin.stepDrag()
                onReleased: m3SettingsWin.endDrag()
                onCanceled: m3SettingsWin.cancelDrag()
            }

            Column {
                anchors { fill: parent; margins: 10 }
                spacing: 8

                // Brand header
                Row {
                    width: parent.width; height: 42; spacing: 9
                    leftPadding: 4
                    Rectangle {
                        width: 30; height: 30; radius: 15
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3Root.colPrimaryContainer
                        Text {
                            anchors.centerIn: parent
                            font.family: m3Root.iconFontName; font.pixelSize: 16
                            text: m3Root.hasSymbols ? "settings" : "⚙"
                            color: m3Root.colPrimary
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter; spacing: -1
                        Text {
                            text: m3Root.tr("Settings", "Cài đặt")
                            font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold
                            color: m3Root.colOnLayer0
                        }
                        Text {
                            text: "Material You"
                            font.family: "Segoe UI"; font.pixelSize: 10
                            color: m3Root.colOnLayer1; opacity: 0.72
                        }
                    }
                }

                Rectangle { width: parent.width; height: 1; color: m3Root.colLayer0Border; opacity: 0.7 }

                // Category Navigation List
                Column {
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: m3SettingsWin.sectionsModel
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool isSel: m3SettingsWin.activeSection === modelData.id
                            visible: modelData.id !== "terminal" || typeof TerminalService !== "undefined"
                            width: parent.width
                            height: 38
                            radius: 13
                            color: isSel
                                ? m3Root.colPrimaryContainer
                                : (navMa.containsMouse ? m3Root.colLayer2 : "transparent")

                            // Active left accent pill
                            Rectangle {
                                visible: isSel
                                width: 3.5; height: 18; radius: 2
                                anchors { left: parent.left; leftMargin: 5; verticalCenter: parent.verticalCenter }
                                color: m3Root.colPrimary
                            }

                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 10
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.family: m3Root.iconFontName; font.pixelSize: 17
                                    text: m3Root.hasSymbols ? modelData.ic : modelData.fb
                                    color: isSel ? m3Root.colPrimary : m3Root.colOnLayer1
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.title
                                    font.family: "Segoe UI"; font.pixelSize: 12
                                    font.weight: isSel ? Font.Bold : Font.DemiBold
                                    color: isSel ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                                }
                            }

                            MouseArea {
                                id: navMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    m3SettingsWin.activeSection = modelData.id
                                    contentFlick.contentY = 0
                                }
                            }
                        }
                    }
                }
            }

            // Bottom quick action in sidebar: Presets Store
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
                height: 38; radius: 13
                color: storeShortcutMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                border.width: 1; border.color: m3Root.colLayer0Border
                Row {
                    anchors.centerIn: parent; spacing: 7
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: m3Root.iconFontName; font.pixelSize: 15
                        text: m3Root.hasSymbols ? "style" : "★"
                        color: m3Root.colPrimary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: m3Root.tr("Presets & Store", "Kho Giao diện")
                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                        color: m3Root.colOnLayer0
                    }
                }
                MouseArea {
                    id: storeShortcutMa
                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.callLater(() => {
                        m3Root.settingsModalClosedAt = Date.now()
                        m3Root.settingsModalOpen = false
                        m3Root.togglePresetStore()
                    })
                }
            }
        }

        // =============================================================
        // RIGHT CONTENT PANE
        // =============================================================
        Item {
            anchors { left: leftSidebar.right; right: parent.right; top: parent.top; bottom: parent.bottom; margins: 14; leftMargin: 16 }

            // Top Section Header + Drag + Close
            Item {
                id: rightHeader
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: 46

                MouseArea {
                    anchors { left: parent.left; right: settingsCloseBtn.left; rightMargin: 8; top: parent.top; bottom: parent.bottom }
                    cursorShape: m3SettingsWin.draggingNow ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: m3SettingsWin.beginDrag()
                    onPositionChanged: m3SettingsWin.stepDrag()
                    onReleased: m3SettingsWin.endDrag()
                    onCanceled: m3SettingsWin.cancelDrag()
                }

                Column {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    spacing: 1
                    Text {
                        text: m3SettingsWin.currentSectionMeta().title
                        font.family: "Segoe UI"; font.pixelSize: 17; font.weight: Font.Bold
                        color: m3Root.colOnLayer0
                    }
                    Text {
                        text: m3SettingsWin.currentSectionMeta().sub
                        font.family: "Segoe UI"; font.pixelSize: 11
                        color: m3Root.colOnLayer1; opacity: 0.72
                    }
                }

                Rectangle {
                    id: settingsCloseBtn
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 30; height: 30; radius: 15
                    color: settingsCloseMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                    Text {
                        anchors.centerIn: parent
                        font.family: m3Root.iconFontName; font.pixelSize: 15
                        text: m3Root.hasSymbols ? "close" : "✕"
                        color: m3Root.colOnLayer0
                    }
                    MouseArea {
                        id: settingsCloseMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            m3Root.settingsModalClosedAt = Date.now()
                            m3Root.settingsModalOpen = false
                        }
                    }
                }
            }

            Rectangle {
                id: rightDivider
                anchors { left: parent.left; right: parent.right; top: rightHeader.bottom; topMargin: 6 }
                height: 1; color: m3Root.colLayer0Border; opacity: 0.7
            }

            Flickable {
                id: contentFlick
                anchors { left: parent.left; right: parent.right; top: rightDivider.bottom; bottom: parent.bottom; topMargin: 12 }
                contentWidth: width
                contentHeight: activePaneCol.implicitHeight + 8
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: activePaneCol
                    width: parent.width
                    spacing: 10

                    // ---------------------------------------------------------
                    // SECTION: APPEARANCE
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "appearance"
                        width: parent.width
                        spacing: 10

                        // Global Theme Color
                        Rectangle {
                            width: parent.width; height: 56; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: globEditBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                spacing: 12
                                Rectangle {
                                    width: 26; height: 26; radius: 13; anchors.verticalCenter: parent.verticalCenter
                                    color: m3Root.colPrimary
                                    border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.35)
                                }
                                Column {
                                    width: parent.width - 38; spacing: 2
                                    Text { text: m3Root.tr("Global Theme Color", "Màu chủ đề toàn cục"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: m3Root.globalUseSyncedColor ? m3Root.tr("Synced with Wallpaper", "Đồng bộ theo hình nền") : (m3Root.tr("Custom: ", "Tùy chỉnh: ") + m3Root.globalCustomHex)
                                        font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72
                                    }
                                }
                            }
                            Rectangle {
                                id: globEditBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 64; height: 30; radius: 15
                                color: globEditMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("Edit", "Sửa")
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: globEditMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                                }
                                MouseArea {
                                    id: globEditMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => m3Root.openWidgetColorEditor("", m3Root.tr("All Theme", "Toàn bộ giao diện")))
                                }
                            }
                        }

                        // Live Wallpaper Color Sync
                        Rectangle {
                            width: parent.width; height: 58; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: liveWpRightRow.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                Column {
                                    width: parent.width; spacing: 2
                                    Text { text: m3Root.tr("Live Wallpaper Color Sync", "Đồng bộ màu hình nền động"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: WallpaperService.liveWallpaperSource !== ""
                                              ? (m3Root.tr("Active: ", "Đang chạy: ") + WallpaperService.liveWallpaperSource)
                                              : m3Root.tr("Wallpaper Engine · Lively · Dynamic wallpapers", "Wallpaper Engine · Lively · Hình nền động")
                                        font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72
                                    }
                                }
                            }
                            Row {
                                id: liveWpRightRow
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 10
                                Rectangle {
                                    width: 74; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                                    color: liveWpSyncMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                    Text {
                                        anchors.centerIn: parent; text: m3Root.tr("Sync", "Đồng bộ")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                        color: liveWpSyncMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                                    }
                                    MouseArea {
                                        id: liveWpSyncMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: Qt.callLater(() => {
                                            const pal = WallpaperService.extractCurrentPalette()
                                            if (pal && pal.accentA && m3Root.themeHub)
                                                m3Root.themeHub.applyWallpaperPalette(pal)
                                        })
                                    }
                                }
                                M3Switch {
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: WallpaperService.liveWallpaperSync
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: WallpaperService.setLiveWallpaperSync(!WallpaperService.liveWallpaperSync)
                                    }
                                }
                            }
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Rounded Screen Corners", "Bo góc màn hình")
                            subtitle: m3Root.tr("18px rounded screen corner overlay", "Lớp phủ bo tròn 4 góc màn hình 18px")
                            checked: m3Root.cornersEnabled
                            onToggled: m3Root.setCornersEnabled(!m3Root.cornersEnabled)
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Auto-Hide Media Widget", "Tự động ẩn Widget nhạc")
                            subtitle: m3Root.tr("Show only when playing media or hovering", "Chỉ hiện khi đang phát nhạc hoặc di chuột qua")
                            checked: m3Root.mediaAutoHide
                            onToggled: m3Root.setMediaAutoHide(!m3Root.mediaAutoHide)
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Widget Edit & Resize Mode", "Chế độ chỉnh sửa & đổi cỡ Widget")
                            subtitle: m3Root.tr("Show corner handles & edit chrome · Right-click for color", "Hiện nút kéo góc & xoay · Chuột phải để đổi màu")
                            checked: m3Root.widgetEditMode
                            onToggled: m3Root.widgetEditMode = !m3Root.widgetEditMode
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: BAR & DOCK (Merged together!)
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "bardock"
                        width: parent.width
                        spacing: 10

                        // Live Split vs Unified Status Banner
                        Rectangle {
                            width: parent.width; height: 48; radius: 14
                            color: m3Root.unifiedBarDock ? m3Root.colPrimaryContainer : m3Root.colLayer0
                            border.width: 1; border.color: m3Root.unifiedBarDock ? m3Root.colPrimary : m3Root.colLayer0Border
                            Row {
                                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                spacing: 10
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.family: m3Root.iconFontName; font.pixelSize: 18
                                    text: m3Root.hasSymbols ? (m3Root.unifiedBarDock ? "dock_to_left" : "splitscreen") : "✦"
                                    color: m3Root.colPrimary
                                }
                                Column {
                                    width: parent.width - 30; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: m3Root.unifiedBarDock
                                            ? (m3Root.tr("Unified Mode Active · Both merged on ", "Chế độ Gộp đang bật · Gộp chung ở cạnh ") + m3SettingsWin.edgeLabel(m3Root.barEdge))
                                            : (m3Root.tr("Split Mode · Bar: ", "Chế độ Tách · Bar: ") + m3SettingsWin.edgeLabel(m3Root.barEdge) + m3Root.tr(" · Dock: ", " · Dock: ") + m3SettingsWin.edgeLabel(m3Root.dockEdge))
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                        color: m3Root.unifiedBarDock ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                                    }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: m3Root.tr("Put Status Bar & App Dock on the same edge to merge them automatically", "Đặt Thanh Bar & Dock cùng 1 cạnh để tự động gộp thành 1 thanh")
                                        font.family: "Segoe UI"; font.pixelSize: 10
                                        color: m3Root.unifiedBarDock ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer1; opacity: 0.78
                                    }
                                }
                            }
                        }

                        Text {
                            text: m3Root.tr("STATUS BAR (Top/Edge Clock, Weather & Tray)", "THANH TRẠNG THÁI (Đồng hồ, Thời tiết & Tray)")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3Root.colPrimary
                        }

                        Rectangle {
                            width: parent.width; height: 82; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Column {
                                anchors { fill: parent; margins: 12 }
                                spacing: 10
                                Item {
                                    width: parent.width; height: 20
                                    Text {
                                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                        text: m3Root.tr("Screen Edge Position", "Vị trí cạnh màn hình")
                                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: m3Root.colOnLayer0
                                    }
                                    Rectangle {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        height: 20; width: stBarEdgeBadge.implicitWidth + 14; radius: 10
                                        color: m3Root.colPrimaryContainer
                                        Text {
                                            id: stBarEdgeBadge; anchors.centerIn: parent
                                            text: m3SettingsWin.edgeLabel(m3Root.barEdge).toUpperCase()
                                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                            color: m3Root.colPrimary
                                        }
                                    }
                                }
                                Row {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "top",    lbl: m3Root.tr("Top ↑",    "Trên ↑") },
                                            { id: "bottom", lbl: m3Root.tr("Bottom ↓", "Dưới ↓") },
                                            { id: "left",   lbl: m3Root.tr("Left ←",   "Trái ←") },
                                            { id: "right",  lbl: m3Root.tr("Right →",  "Phải →") }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool isSel: m3Root.barEdge === modelData.id
                                            width: (parent.width - 24) / 4; height: 32; radius: 11
                                            color: isSel ? m3Root.colPrimary : (barPosMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                                            border.width: 1; border.color: isSel ? m3Root.colPrimary : m3Root.colLayer0Border
                                            Text {
                                                anchors.centerIn: parent; text: modelData.lbl
                                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                                color: isSel ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                            }
                                            MouseArea {
                                                id: barPosMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const edgeId = modelData.id
                                                    Qt.callLater(() => { if (m3Root.themeHub) m3Root.themeHub.setBarEdge(edgeId) })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Auto-hide on app focus (Status Bar)", "Tự động ẩn khi focus app (Thanh Bar)")
                            subtitle: m3Root.tr("Hide when windows overlap · hover edge to reveal", "Ẩn khi có app đang mở · rê chuột ra cạnh để hiện")
                            checked: m3Root.barAutoHide
                            onToggled: Qt.callLater(() => {
                                if (!m3Root.themeHub) return
                                m3Root.themeHub.setBarAutoHide(!m3Root.barAutoHide)
                            })
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Show Auto-hide Lock Button on Bar", "Hiện nút khóa tự động ẩn trên Bar")
                            subtitle: m3Root.tr("Toggle quick auto-hide lock icon on Unified Bar & Dock", "Bật/tắt nút khóa tự động ẩn nhanh trên Thanh Bar & Dock gộp")
                            checked: m3Root.showPinButton
                            onToggled: m3Root.setShowPinButton(!m3Root.showPinButton)
                        }

                        Item { width: parent.width; height: 4 }

                        Text {
                            text: m3Root.tr("APP DOCK & UTILITY MODULES", "THANH DOCK & MÔ-ĐUN TIỆN ÍCH")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3Root.colPrimary
                        }

                        Rectangle {
                            width: parent.width; height: 82; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Column {
                                anchors { fill: parent; margins: 12 }
                                spacing: 10
                                Item {
                                    width: parent.width; height: 20
                                    Text {
                                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                                        text: m3Root.tr("Dock Edge Position", "Vị trí cạnh Dock")
                                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: m3Root.colOnLayer0
                                    }
                                    Rectangle {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        height: 20; width: stDockEdgeBadge.implicitWidth + 14; radius: 10
                                        color: m3Root.colPrimaryContainer
                                        Text {
                                            id: stDockEdgeBadge; anchors.centerIn: parent
                                            text: m3SettingsWin.edgeLabel(m3Root.dockEdge).toUpperCase()
                                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                            color: m3Root.colPrimary
                                        }
                                    }
                                }
                                Row {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "bottom", lbl: m3Root.tr("Bottom ↓", "Dưới ↓") },
                                            { id: "top",    lbl: m3Root.tr("Top ↑",    "Trên ↑") },
                                            { id: "left",   lbl: m3Root.tr("Left ←",   "Trái ←") },
                                            { id: "right",  lbl: m3Root.tr("Right →",  "Phải →") }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool isSel: m3Root.dockEdge === modelData.id
                                            width: (parent.width - 24) / 4; height: 32; radius: 11
                                            color: isSel ? m3Root.colPrimary : (dockPosMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                                            border.width: 1; border.color: isSel ? m3Root.colPrimary : m3Root.colLayer0Border
                                            Text {
                                                anchors.centerIn: parent; text: modelData.lbl
                                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                                color: isSel ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                            }
                                            MouseArea {
                                                id: dockPosMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const edgeId = modelData.id
                                                    Qt.callLater(() => { if (m3Root.themeHub) m3Root.themeHub.setDockEdge(edgeId) })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Dock Visual Style Card (Viên thuốc / Kính mờ / Trong suốt)
                        Rectangle {
                            width: parent.width; height: 84; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Column {
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                spacing: 8
                                Text {
                                    text: m3Root.tr("Dock Style", "Phong cách thanh Dock")
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                    color: m3Root.colOnLayer0
                                }
                                Row {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "capsule",     lbl: m3Root.tr("Pill",        "Viên thuốc") },
                                            { id: "blur",        lbl: m3Root.tr("Blur Glass",  "Kính mờ") },
                                            { id: "transparent", lbl: m3Root.tr("Transparent", "Trong suốt") }
                                        ]
                                        delegate: Rectangle {
                                            id: m3DockStyleChip
                                            required property var modelData
                                            readonly property bool isSel: (modelData.id === "capsule" && m3Root.dockStyle !== "blur" && m3Root.dockStyle !== "transparent")
                                                                          || (m3Root.dockStyle === modelData.id)
                                            width: (parent.width - 16) / 3; height: 32; radius: 11
                                            color: isSel ? m3Root.colPrimary : (dockStyleChipMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                                            border.width: 1; border.color: isSel ? m3Root.colPrimary : m3Root.colLayer0Border
                                            Text {
                                                anchors.centerIn: parent; text: modelData.lbl
                                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                                color: isSel ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                            }
                                            MouseArea {
                                                id: dockStyleChipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const st = modelData.id
                                                    Qt.callLater(() => { if (m3Root.themeHub) m3Root.themeHub.setDockStyle(st) })
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Auto-hide on app focus (App Dock)", "Tự động ẩn khi focus app (Thanh Dock)")
                            subtitle: m3Root.tr("Hide when windows overlap · hover edge to reveal", "Né cửa sổ đè lên · rê chuột ra cạnh để hiện")
                            checked: m3Root.unifiedBarDock ? m3Root.barAutoHide : !m3Root.dockPinned
                            onToggled: Qt.callLater(() => {
                                if (!m3Root.themeHub) return
                                if (m3Root.unifiedBarDock) {
                                    m3Root.themeHub.setBarAutoHide(!m3Root.barAutoHide)
                                } else {
                                    m3Root.themeHub.setDockAutoHide(!m3Root.themeHub.dockAutoHide)
                                }
                            })
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Live Window Preview (Standalone)", "Xem trước cửa sổ trực tiếp (Dock riêng)")
                            subtitle: m3Root.tr("DWM thumbnail on hover when Dock is separate", "Hiện ảnh thu nhỏ DWM khi rê chuột lúc Dock tách riêng")
                            checked: m3Root.previewStandalone
                            onToggled: m3Root.setPreviewStandalone(!m3Root.previewStandalone)
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Live Window Preview (Unified)", "Xem trước cửa sổ trực tiếp (Gộp Bar & Dock)")
                            subtitle: m3Root.tr("DWM thumbnail on hover when Bar + Dock are merged", "Hiện ảnh thu nhỏ DWM khi rê chuột lúc Bar & Dock gộp chung")
                            checked: m3Root.previewUnified
                            onToggled: m3Root.setPreviewUnified(!m3Root.previewUnified)
                        }

                        // Dock Utility Modules (Files/Explorer, Timer, Clipboard, DropShelf, Spotlight, Media, Trash)
                        Rectangle {
                            width: parent.width
                            height: m3DockModCol.implicitHeight + 24
                            radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Column {
                                id: m3DockModCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                spacing: 8
                                Text {
                                    text: m3Root.tr("Dock Utility Modules", "Mô-đun tiện ích trên Dock")
                                    font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                    color: m3Root.colOnLayer0
                                }
                                Text {
                                    width: parent.width; elide: Text.ElideRight
                                    text: m3Root.tr("Add Files/Explorer, Timer, Clipboard & quick tools to the M3 Dock", "Thêm Quản lý tệp/Explorer, Hẹn giờ, Bảng nhớ & tiện ích lên Dock M3")
                                    font.family: "Segoe UI"; font.pixelSize: 10
                                    color: m3Root.colOnLayer1; opacity: 0.72
                                }
                                Flow {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { k: "files", ic: "files",     en: "Files",     vi: "Tệp / Explorer", val: m3Root.dockShowFiles },
                                            { k: "timer", ic: "timer",     en: "Timer",     vi: "Hẹn giờ",        val: m3Root.dockShowTimer },
                                            { k: "clip",  ic: "clipboard", en: "Clipboard", vi: "Bảng nhớ",       val: m3Root.dockShowClipboard },
                                            { k: "drop",  ic: "dropshelf", en: "Shelf",     vi: "Kệ thả",         val: m3Root.dockShowDropShelf },
                                            { k: "find",  ic: "finder",    en: "Spotlight", vi: "Tìm kiếm",       val: m3Root.dockShowFinder },
                                            { k: "media", ic: "media",     en: "Media",     vi: "Nhạc",           val: m3Root.dockShowMedia },
                                            { k: "trash", ic: "trash",     en: "Trash",     vi: "Thùng rác",      val: m3Root.dockShowTrash }
                                        ]
                                        delegate: Rectangle {
                                            id: m3ModChip
                                            required property var modelData
                                            width: m3ModRow.implicitWidth + 20; height: 34; radius: 12
                                            color: modelData.val ? m3Root.colPrimaryContainer : (m3ModMa.containsMouse ? m3Root.colLayer1 : m3Root.colLayer2)
                                            border.width: 1; border.color: modelData.val ? m3Root.colPrimary : m3Root.colLayer0Border
                                            Row {
                                                id: m3ModRow
                                                anchors.centerIn: parent; spacing: 6
                                                Image {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: 18; height: 18; sourceSize.width: 48; sourceSize.height: 48; smooth: true
                                                    source: m3Root.presetDirUrl + "assets/dock-icons/" + m3ModChip.modelData.ic + ".png"
                                                }
                                                Text {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: m3Root.tr(m3ModChip.modelData.en, m3ModChip.modelData.vi)
                                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                                    color: m3ModChip.modelData.val ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                                                }
                                            }
                                            MouseArea {
                                                id: m3ModMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    const hub = m3Root.themeHub
                                                    if (!hub) return
                                                    const k = m3ModChip.modelData.k
                                                    if (k === "files") hub.setDockShowFiles(!hub.dockShowFiles)
                                                    else if (k === "timer") hub.setDockShowTimer(!hub.dockShowTimer)
                                                    else if (k === "clip") hub.setDockShowClipboard(!hub.dockShowClipboard)
                                                    else if (k === "drop") hub.setDockShowDropShelf(!hub.dockShowDropShelf)
                                                    else if (k === "find") hub.setDockShowFinder(!hub.dockShowFinder)
                                                    else if (k === "media") hub.setDockShowMedia(!hub.dockShowMedia)
                                                    else if (k === "trash") hub.setDockShowTrash(!hub.dockShowTrash)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: DESKTOP & APPS (Desktop UX + Widgets + Terminal merged)
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "desktop"
                        width: parent.width
                        spacing: 10

                        Text {
                            text: m3Root.tr("DESKTOP NAVIGATION & WIDGETS", "ĐIỀU HƯỚNG DESKTOP & WIDGET")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3Root.colPrimary
                        }

                        M3ToggleCard {
                            visible: typeof SystemControl.customAltTabEnabled !== "undefined"
                            title: m3Root.tr("Custom Alt-Tab Switcher", "Alt tab đặc biệt")
                            subtitle: m3Root.tr("Off by default since v0.4.1 for max performance · Re-enable if desired", "Mặc định tắt từ v0.4.1 để tối đa hiệu năng · Tự bật lại nếu muốn dùng")
                            checked: SystemControl.customAltTabEnabled
                            onToggled: SystemControl.setCustomAltTabEnabled(!SystemControl.customAltTabEnabled)
                        }

                        M3ToggleCard {
                            visible: typeof SystemControl.customDesktopMenuEnabled !== "undefined"
                            title: m3Root.tr("Custom Desktop Right-Click Menu", "Menu chuột phải Desktop tùy chỉnh")
                            subtitle: m3Root.tr("Material You menu · Hold Shift+Right-Click for Windows menu", "Menu Material You · Giữ Shift+Chuột phải để mở menu Windows")
                            checked: SystemControl.customDesktopMenuEnabled
                            onToggled: SystemControl.setCustomDesktopMenuEnabled(!SystemControl.customDesktopMenuEnabled)
                        }

                        Rectangle {
                            width: parent.width; height: 58; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: resetWidDeskBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                Column {
                                    width: parent.width; spacing: 2
                                    Text { text: m3Root.tr("Reset Widget Positions", "Đặt lại vị trí Widget"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: m3Root.tr("Pull drifted or off-edge widgets back to default spots", "Kéo toàn bộ Widget bị trôi hoặc khuất mép về vị trí mặc định"); font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72 }
                                }
                            }
                            Rectangle {
                                id: resetWidDeskBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 88; height: 30; radius: 15
                                color: resetWidDeskMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("↺ Reset", "↺ Đặt lại")
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: resetWidDeskMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                }
                                MouseArea {
                                    id: resetWidDeskMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => m3Root.resetWidgetPositions())
                                }
                            }
                        }

                        Item { visible: typeof TerminalService !== "undefined"; width: parent.width; height: 4 }

                        Text {
                            visible: typeof TerminalService !== "undefined"
                            text: m3Root.tr("TERMINAL & COLOR SYNC", "TERMINAL & ĐỒNG BỘ MÀU")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3Root.colPrimary
                        }

                        // Terminal status + Open / Folder + Preferred selector
                        Rectangle {
                            visible: typeof TerminalService !== "undefined"
                            width: parent.width
                            height: termHeaderCol.implicitHeight + 24
                            radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border

                            Column {
                                id: termHeaderCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                                spacing: 10

                                Item {
                                    width: parent.width; height: 34
                                    Row {
                                        anchors { left: parent.left; right: termActRow.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                        spacing: 10
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            font.family: m3Root.iconFontName; font.pixelSize: 20
                                            text: m3Root.hasSymbols ? "terminal" : ">_"
                                            color: m3Root.colPrimary
                                        }
                                        Column {
                                            width: parent.width - 30; spacing: 1
                                            Text {
                                                width: parent.width; elide: Text.ElideRight
                                                text: "Sekai Terminal (Ctrl+Alt+Enter)"
                                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                                color: m3Root.colOnLayer0
                                            }
                                            Text {
                                                width: parent.width; elide: Text.ElideRight
                                                text: (typeof TerminalService !== "undefined") ? TerminalService.statusText : ""
                                                font.family: "Segoe UI"; font.pixelSize: 10
                                                color: m3Root.colOnLayer1; opacity: 0.72
                                            }
                                        }
                                    }
                                    Row {
                                        id: termActRow
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        spacing: 6
                                        Rectangle {
                                            width: 54; height: 28; radius: 14
                                            color: termOpenMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                            Text { anchors.centerIn: parent; text: m3Root.tr("Open", "Mở"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: termOpenMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary }
                                            MouseArea { id: termOpenMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => TerminalService.launchTerminal()) }
                                        }
                                        Rectangle {
                                            width: 68; height: 28; radius: 14
                                            color: termDirMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                            border.width: 1; border.color: m3Root.colLayer0Border
                                            Text { anchors.centerIn: parent; text: m3Root.tr("Folder", "Thư mục"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                            MouseArea { id: termDirMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => TerminalService.openConfigFolder()) }
                                        }
                                    }
                                }

                                Row {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "alacritty", lbl: m3Root.tr("Alacritty (Bundled)", "Alacritty (Tích hợp)") },
                                            { id: "wt",        lbl: "Windows Terminal" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            readonly property bool isSel: (typeof TerminalService !== "undefined") && TerminalService.preferredTerminal === modelData.id
                                            width: (parent.width - 8) * 0.5; height: 32; radius: 12
                                            color: isSel ? m3Root.colPrimary : (termPrefMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                                            border.width: 1; border.color: isSel ? m3Root.colPrimary : m3Root.colLayer0Border
                                            Text {
                                                anchors.centerIn: parent; text: modelData.lbl
                                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                                color: isSel ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                            }
                                            MouseArea {
                                                id: termPrefMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                onClicked: TerminalService.setPreferredTerminal(modelData.id)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        M3ToggleCard {
                            visible: typeof TerminalService !== "undefined"
                            title: m3Root.tr("Sync Terminal Colors", "Đồng bộ màu Terminal")
                            subtitle: m3Root.tr("Auto-update Alacritty TOML palette from wallpaper", "Tự động cập nhật bảng màu Alacritty TOML theo hình nền")
                            checked: typeof TerminalService !== "undefined" && TerminalService.syncColorsEnabled
                            onToggled: TerminalService.setSyncColorsEnabled(!TerminalService.syncColorsEnabled)
                        }

                        M3ToggleCard {
                            visible: typeof TerminalService !== "undefined" && TerminalService.borderless !== undefined
                            title: m3Root.tr("Borderless Window", "Cửa sổ không viền")
                            subtitle: m3Root.tr("Hide title bar · Use Win+Arrows to tile windows", "Ẩn thanh tiêu đề · Dùng Win+Mũi tên để chia cửa sổ")
                            checked: typeof TerminalService !== "undefined" && TerminalService.borderless
                            onToggled: TerminalService.setBorderless(!TerminalService.borderless)
                        }

                        M3ToggleCard {
                            visible: typeof TerminalService !== "undefined" && TerminalService.hasWindowsTerminal
                            title: m3Root.tr("Sync Windows Terminal", "Đồng bộ Windows Terminal")
                            subtitle: m3Root.tr("Update the \"SekaiDesk\" color scheme in settings.json", "Cập nhật bảng màu \"SekaiDesk\" trong settings.json")
                            checked: typeof TerminalService !== "undefined" && TerminalService.syncWindowsTerminal
                            onToggled: TerminalService.setSyncWindowsTerminal(!TerminalService.syncWindowsTerminal)
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: SYSTEM
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "system"
                        width: parent.width
                        spacing: 10

                        // Language Switcher Card
                        Rectangle {
                            width: parent.width; height: 62; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: langSwitchRow.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                Column {
                                    width: parent.width; spacing: 2
                                    Text { text: m3Root.tr("Interface Language", "Ngôn ngữ giao diện"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: m3Root.tr("English is primary · Vietnamese is optional (widgets stay English)", "Tiếng Anh là gốc · Tiếng Việt tùy chọn (widget giữ nguyên tiếng Anh)"); font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72 }
                                }
                            }
                            Row {
                                id: langSwitchRow
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 6
                                Repeater {
                                    model: [
                                        { code: "en", lbl: "English" },
                                        { code: "vi", lbl: "Tiếng Việt" }
                                    ]
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property bool isSel: m3Root.uiLanguage === modelData.code
                                        width: 82; height: 30; radius: 15
                                        color: isSel ? m3Root.colPrimary : (m3LangMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                                        border.width: 1; border.color: isSel ? m3Root.colPrimary : m3Root.colLayer0Border
                                        Text {
                                            anchors.centerIn: parent; text: modelData.lbl
                                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                            color: isSel ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                        }
                                        MouseArea {
                                            id: m3LangMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: m3Root.setUiLanguage(modelData.code)
                                        }
                                    }
                                }
                            }
                        }

                        M3ToggleCard {
                            title: m3Root.tr("Start with Windows", "Khởi động cùng Windows")
                            subtitle: m3Root.tr("Launch SekaiDesk at sign-in · shared across all themes", "Tự mở SekaiDesk khi đăng nhập · dùng chung mọi giao diện")
                            checked: SystemControl.launchAtStartup
                            onToggled: Qt.callLater(() => SystemControl.toggleLaunchAtStartup())
                        }

                        // Replay Onboarding Card
                        Rectangle {
                            width: parent.width; height: 58; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: replayWnBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                Column {
                                    width: parent.width; spacing: 2
                                    Text { width: parent.width; elide: Text.ElideRight; text: m3Root.tr("Welcome & Setup Tour (Onboarding)", "Xem lại hướng dẫn chào mừng (Onboarding)"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: m3Root.tr("Re-open the SekaiDesk setup guide & highlights", "Mở lại màn hình giới thiệu tính năng và phím tắt SekaiDesk"); font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72 }
                                }
                            }
                            Rectangle {
                                id: replayWnBtn
                                anchors { right: replayOnbBtn.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                width: 88; height: 30; radius: 15
                                color: replayWnMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("What's New", "Có gì mới")
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: replayWnMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                }
                                MouseArea {
                                    id: replayWnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const hub = m3Root.themeHub
                                        m3Root.settingsModalClosedAt = Date.now()
                                        m3Root.settingsModalOpen = false
                                        if (hub && typeof hub.requestReplayWhatsNew === "function")
                                            Qt.callLater(() => hub.requestReplayWhatsNew())
                                    }
                                }
                            }
                            Rectangle {
                                id: replayOnbBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 76; height: 30; radius: 15
                                color: replayOnbMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("Replay", "Xem lại")
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: replayOnbMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                                }
                                MouseArea {
                                    id: replayOnbMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const hub = m3Root.themeHub
                                        m3Root.settingsModalClosedAt = Date.now()
                                        m3Root.settingsModalOpen = false
                                        if (hub && typeof hub.requestReplayOnboarding === "function")
                                            Qt.callLater(() => hub.requestReplayOnboarding())
                                    }
                                }
                            }
                        }

                        // App Update Card (UpdateService)
                        Rectangle {
                            visible: typeof UpdateService !== "undefined"
                            width: parent.width; height: 60; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: updActionBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                Column {
                                    width: parent.width; spacing: 2
                                    Row {
                                        spacing: 6
                                        Text { anchors.verticalCenter: parent.verticalCenter; text: m3Root.tr("SekaiDesk Updates", "Cập nhật SekaiDesk"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            height: 18; width: m3UpdVerTxt.implicitWidth + 10; radius: 9
                                            color: m3Root.colPrimaryContainer
                                            Text {
                                                id: m3UpdVerTxt; anchors.centerIn: parent
                                                text: typeof UpdateService !== "undefined" ? ("v" + UpdateService.currentVersion) : ""
                                                font.family: "Consolas"; font.pixelSize: 9; font.weight: Font.Bold; color: m3Root.colPrimary
                                            }
                                        }
                                    }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: {
                                            if (typeof UpdateService === "undefined") return ""
                                            if (UpdateService.status === "checking") return m3Root.tr("Checking for updates...", "Đang kiểm tra phiên bản mới...")
                                            if (UpdateService.status === "downloading") return m3Root.tr("Downloading v", "Đang tải v") + UpdateService.latestVersion + " · " + Math.round(UpdateService.downloadProgress * 100) + "%"
                                            if (UpdateService.status === "verifying") return m3Root.tr("Verifying installer...", "Đang xác minh tệp cài đặt...")
                                            if (UpdateService.status === "installing") return m3Root.tr("Installing update...", "Đang cài đặt bản cập nhật...")
                                            if (UpdateService.updateAvailable) return m3Root.tr("New update v" + UpdateService.latestVersion + " ready", "Có bản mới v" + UpdateService.latestVersion + " sẵn sàng cài đặt")
                                            if (UpdateService.status === "error") return UpdateService.errorMessage || m3Root.tr("Update check failed", "Lỗi kiểm tra cập nhật")
                                            return UpdateService.statusText || m3Root.tr("Check for new releases on GitHub", "Kiểm tra bản phát hành mới trên GitHub")
                                        }
                                        font.family: "Segoe UI"; font.pixelSize: 10
                                        color: (typeof UpdateService !== "undefined" && UpdateService.status === "error") ? "#FFB4AB" : m3Root.colOnLayer1
                                        opacity: 0.78
                                    }
                                }
                            }
                            Rectangle {
                                id: updActionBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: Math.max(76, m3UpdBtnTxt.implicitWidth + 20); height: 30; radius: 15
                                color: (typeof UpdateService !== "undefined" && UpdateService.updateAvailable)
                                       ? (updActionMa.containsMouse ? "#4ADE80" : m3Root.colPrimary)
                                       : (updActionMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    id: m3UpdBtnTxt
                                    anchors.centerIn: parent
                                    text: {
                                        if (typeof UpdateService === "undefined") return m3Root.tr("Check", "Kiểm tra")
                                        if (UpdateService.status === "checking") return m3Root.tr("Checking...", "Đang kiểm...")
                                        if (UpdateService.status === "downloading") return Math.round(UpdateService.downloadProgress * 100) + "%"
                                        if (UpdateService.status === "verifying") return m3Root.tr("Verifying...", "Xác minh...")
                                        if (UpdateService.status === "installing") return m3Root.tr("Installing...", "Đang cài...")
                                        if (UpdateService.updateAvailable) return m3Root.tr("Update", "Cập nhật")
                                        return m3Root.tr("Check", "Kiểm tra")
                                    }
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: (typeof UpdateService !== "undefined" && UpdateService.updateAvailable) ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                }
                                MouseArea {
                                    id: updActionMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    enabled: typeof UpdateService !== "undefined" && UpdateService.status !== "checking" && UpdateService.status !== "downloading" && UpdateService.status !== "verifying" && UpdateService.status !== "installing"
                                    onClicked: Qt.callLater(() => {
                                        if (typeof UpdateService === "undefined") return
                                        if (UpdateService.updateAvailable) UpdateService.startUpdate()
                                        else UpdateService.checkForUpdates(false)
                                    })
                                }
                            }
                        }

                        // Reset Layout & Colors Card
                        Rectangle {
                            width: parent.width; height: 58; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: resetBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                Column {
                                    width: parent.width; spacing: 2
                                    Text { text: m3Root.tr("Reset Layout & Colors", "Đặt lại bố cục & màu sắc"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: m3Root.tr("Restore default widget placement & synced palette", "Khôi phục vị trí Widget mặc định và bảng màu đồng bộ"); font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72 }
                                }
                            }
                            Rectangle {
                                id: resetBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 76; height: 30; radius: 15
                                color: resetBtnMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("Reset", "Đặt lại")
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: resetBtnMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0
                                }
                                MouseArea {
                                    id: resetBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => m3Root.resetWidgetPositions())
                                }
                            }
                        }

                        // Open Theme Presets & Store Card
                        Rectangle {
                            width: parent.width; height: 58; radius: 16
                            color: m3Root.colLayer0
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Row {
                                anchors { left: parent.left; leftMargin: 14; right: storeBtn.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                Column {
                                    width: parent.width; spacing: 2
                                    Text { text: m3Root.tr("Theme Presets & Store", "Kho Giao diện & Preset"); font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: m3Root.tr("Switch between PJSK, Material You & downloaded presets", "Chuyển đổi giữa PJSK, Material You & các preset tải về"); font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72 }
                                }
                            }
                            Rectangle {
                                id: storeBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 76; height: 30; radius: 15
                                color: storeBtnMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                Text {
                                    anchors.centerIn: parent; text: m3Root.tr("Open", "Mở")
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: storeBtnMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                                }
                                MouseArea {
                                    id: storeBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => {
                                        m3Root.settingsModalClosedAt = Date.now()
                                        m3Root.settingsModalOpen = false
                                        m3Root.togglePresetStore()
                                    })
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
