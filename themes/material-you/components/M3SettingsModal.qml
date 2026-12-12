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
        { id: "appearance", title: "Appearance",   sub: "Colors, wallpaper sync & corners", ic: "palette",               fb: "✦" },
        { id: "bar",        title: "Status Bar",   sub: "Edge position, auto-hide & pin",   ic: "toolbar",               fb: "▬" },
        { id: "dock",       title: "App Dock",     sub: "Taskbar edge, dodge & previews",   ic: "apps",                  fb: "⊞" },
        { id: "terminal",   title: "Terminal",     sub: "Bundled Alacritty & color sync",   ic: "terminal",              fb: ">_" },
        { id: "desktop",    title: "Desktop & UX", sub: "Alt+Tab switcher & context menu",  ic: "tune",                  fb: "◈" },
        { id: "system",     title: "System",       sub: "Startup, presets & layout reset",  ic: "settings_applications", fb: "⚙" }
    ]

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
        property bool checked: false
        width: 46; height: 26; radius: 13
        color: checked ? m3Root.colPrimary : m3Root.colSurfaceVariant
        Behavior on color { ColorAnimation { duration: 140 } }
        Rectangle {
            width: 20; height: 20; radius: 10
            anchors.verticalCenter: parent.verticalCenter
            x: parent.checked ? 23 : 3
            color: parent.checked ? m3Root.colOnPrimary : m3Root.colOnLayer1
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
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
                            text: "Settings"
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
                        text: "Presets & Store"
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
                                    Text { text: "Global Theme Color"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: m3Root.globalUseSyncedColor ? "Synced with Wallpaper" : ("Custom: " + m3Root.globalCustomHex)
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
                                    anchors.centerIn: parent; text: "Edit"
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: globEditMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                                }
                                MouseArea {
                                    id: globEditMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.callLater(() => m3Root.openWidgetColorEditor("", "All Theme"))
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
                                    Text { text: "Live Wallpaper Color Sync"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: WallpaperService.liveWallpaperSource !== ""
                                              ? ("Active: " + WallpaperService.liveWallpaperSource)
                                              : "Wallpaper Engine · Lively · Dynamic wallpapers"
                                        font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72
                                    }
                                }
                            }
                            Row {
                                id: liveWpRightRow
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                spacing: 10
                                Rectangle {
                                    width: 54; height: 28; radius: 14; anchors.verticalCenter: parent.verticalCenter
                                    color: liveWpSyncMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                    Text {
                                        anchors.centerIn: parent; text: "Sync"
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
                            title: "Rounded Screen Corners"
                            subtitle: "18px rounded screen corner overlay"
                            checked: m3Root.cornersEnabled
                            onToggled: m3Root.setCornersEnabled(!m3Root.cornersEnabled)
                        }

                        M3ToggleCard {
                            title: "Auto-Hide Media Widget"
                            subtitle: "Show only when playing media or hovering"
                            checked: m3Root.mediaAutoHide
                            onToggled: m3Root.setMediaAutoHide(!m3Root.mediaAutoHide)
                        }

                        M3ToggleCard {
                            title: "Widget Edit & Resize Mode"
                            subtitle: "Show corner handles & edit chrome · Right-click for color"
                            checked: m3Root.widgetEditMode
                            onToggled: m3Root.widgetEditMode = !m3Root.widgetEditMode
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: STATUS BAR
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "bar"
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            visible: m3Root.unifiedBarDock
                            width: parent.width; height: 48; radius: 14
                            color: m3Root.colPrimaryContainer
                            border.width: 1; border.color: m3Root.colPrimary
                            Row {
                                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                spacing: 10
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.family: m3Root.iconFontName; font.pixelSize: 18
                                    text: m3Root.hasSymbols ? "dock_to_left" : "✦"
                                    color: m3Root.colPrimary
                                }
                                Column {
                                    width: parent.width - 30; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: "Unified Mode Active (merged on " + m3Root.barEdge.toUpperCase() + ")"
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                        color: m3Root.colOnPrimaryContainer
                                    }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: "Move either bar to a different edge to separate them"
                                        font.family: "Segoe UI"; font.pixelSize: 10
                                        color: m3Root.colOnPrimaryContainer; opacity: 0.78
                                    }
                                }
                            }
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
                                        text: "Screen Edge Position"
                                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: m3Root.colOnLayer0
                                    }
                                    Rectangle {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        height: 20; width: stBarEdgeBadge.implicitWidth + 14; radius: 10
                                        color: m3Root.colPrimaryContainer
                                        Text {
                                            id: stBarEdgeBadge; anchors.centerIn: parent
                                            text: m3Root.barEdge.toUpperCase()
                                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                            color: m3Root.colPrimary
                                        }
                                    }
                                }
                                Row {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "top",    lbl: "Top ↑" },
                                            { id: "bottom", lbl: "Bottom ↓" },
                                            { id: "left",   lbl: "Left ←" },
                                            { id: "right",  lbl: "Right →" }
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
                            title: "Auto-Hide Status Bar"
                            subtitle: "Hide when windows overlap · hover edge to reveal"
                            checked: m3Root.barAutoHide
                            onToggled: Qt.callLater(() => {
                                if (!m3Root.themeHub) return
                                const nextAh = !m3Root.barAutoHide
                                m3Root.themeHub.setBarAutoHide(nextAh)
                                if (m3Root.unifiedBarDock)
                                    m3Root.themeHub.setDockAutoHide(nextAh)
                            })
                        }

                        M3ToggleCard {
                            title: "Show Pin Button on Bar"
                            subtitle: "Toggle quick Pin icon on Unified Bar & Dock"
                            checked: m3Root.showPinButton
                            onToggled: m3Root.setShowPinButton(!m3Root.showPinButton)
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: APP DOCK
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "dock"
                        width: parent.width
                        spacing: 10

                        Rectangle {
                            visible: m3Root.unifiedBarDock
                            width: parent.width; height: 48; radius: 14
                            color: m3Root.colPrimaryContainer
                            border.width: 1; border.color: m3Root.colPrimary
                            Row {
                                anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                                spacing: 10
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    font.family: m3Root.iconFontName; font.pixelSize: 18
                                    text: m3Root.hasSymbols ? "dock_to_left" : "✦"
                                    color: m3Root.colPrimary
                                }
                                Column {
                                    width: parent.width - 30; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: "Unified Mode Active (merged on " + m3Root.dockEdge.toUpperCase() + ")"
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                        color: m3Root.colOnPrimaryContainer
                                    }
                                    Text {
                                        width: parent.width; elide: Text.ElideRight
                                        text: "Move Dock to a different edge to separate from Status Bar"
                                        font.family: "Segoe UI"; font.pixelSize: 10
                                        color: m3Root.colOnPrimaryContainer; opacity: 0.78
                                    }
                                }
                            }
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
                                        text: "Dock Edge Position"
                                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: m3Root.colOnLayer0
                                    }
                                    Rectangle {
                                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                        height: 20; width: stDockEdgeBadge.implicitWidth + 14; radius: 10
                                        color: m3Root.colPrimaryContainer
                                        Text {
                                            id: stDockEdgeBadge; anchors.centerIn: parent
                                            text: m3Root.dockEdge.toUpperCase()
                                            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                            color: m3Root.colPrimary
                                        }
                                    }
                                }
                                Row {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "bottom", lbl: "Bottom ↓" },
                                            { id: "top",    lbl: "Top ↑" },
                                            { id: "left",   lbl: "Left ←" },
                                            { id: "right",  lbl: "Right →" }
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

                        M3ToggleCard {
                            title: "Auto-Hide App Dock"
                            subtitle: "Dodge overlapping windows · hover edge to reveal"
                            checked: !m3Root.dockPinned
                            onToggled: Qt.callLater(() => {
                                if (!m3Root.themeHub) return
                                const nextAh = !m3Root.themeHub.dockAutoHide
                                m3Root.themeHub.setDockAutoHide(nextAh)
                                if (m3Root.unifiedBarDock)
                                    m3Root.themeHub.setBarAutoHide(nextAh)
                            })
                        }

                        M3ToggleCard {
                            title: "Live Window Preview (Standalone)"
                            subtitle: "DWM thumbnail on hover when Dock is separate"
                            checked: m3Root.previewStandalone
                            onToggled: m3Root.setPreviewStandalone(!m3Root.previewStandalone)
                        }

                        M3ToggleCard {
                            title: "Live Window Preview (Unified)"
                            subtitle: "DWM thumbnail on hover when Bar + Dock are merged"
                            checked: m3Root.previewUnified
                            onToggled: m3Root.setPreviewUnified(!m3Root.previewUnified)
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: TERMINAL
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "terminal" && typeof TerminalService !== "undefined"
                        width: parent.width
                        spacing: 10

                        // Terminal status + Open / Folder + Preferred selector
                        Rectangle {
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
                                            Text { anchors.centerIn: parent; text: "Open"; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold; color: termOpenMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary }
                                            MouseArea { id: termOpenMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => TerminalService.launchTerminal()) }
                                        }
                                        Rectangle {
                                            width: 58; height: 28; radius: 14
                                            color: termDirMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                            border.width: 1; border.color: m3Root.colLayer0Border
                                            Text { anchors.centerIn: parent; text: "Folder"; font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                            MouseArea { id: termDirMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(() => TerminalService.openConfigFolder()) }
                                        }
                                    }
                                }

                                Row {
                                    width: parent.width; spacing: 8
                                    Repeater {
                                        model: [
                                            { id: "alacritty", lbl: "Alacritty (Bundled)" },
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
                            title: "Sync Terminal Colors"
                            subtitle: "Live-reload Alacritty TOML with wallpaper palette"
                            checked: typeof TerminalService !== "undefined" && TerminalService.syncColorsEnabled
                            onToggled: TerminalService.setSyncColorsEnabled(!TerminalService.syncColorsEnabled)
                        }

                        M3ToggleCard {
                            visible: typeof TerminalService !== "undefined" && TerminalService.borderless !== undefined
                            title: "Borderless Window"
                            subtitle: "Hide titlebar · Drag/snap via Win+Arrows or toggle off"
                            checked: typeof TerminalService !== "undefined" && TerminalService.borderless
                            onToggled: TerminalService.setBorderless(!TerminalService.borderless)
                        }

                        M3ToggleCard {
                            visible: typeof TerminalService !== "undefined" && TerminalService.hasWindowsTerminal
                            title: "Sync Windows Terminal"
                            subtitle: "Update \"SekaiDesk\" colorScheme in settings.json"
                            checked: typeof TerminalService !== "undefined" && TerminalService.syncWindowsTerminal
                            onToggled: TerminalService.setSyncWindowsTerminal(!TerminalService.syncWindowsTerminal)
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: DESKTOP & UX
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "desktop"
                        width: parent.width
                        spacing: 10

                        M3ToggleCard {
                            visible: typeof SystemControl.customAltTabEnabled !== "undefined"
                            title: "Slanted Alt+Tab Switcher"
                            subtitle: "Diagonal blade carousel · Auto-pauses in Game Mode"
                            checked: SystemControl.customAltTabEnabled
                            onToggled: SystemControl.setCustomAltTabEnabled(!SystemControl.customAltTabEnabled)
                        }

                        M3ToggleCard {
                            visible: typeof SystemControl.customDesktopMenuEnabled !== "undefined"
                            title: "Custom Desktop Right-Click"
                            subtitle: "Themed desktop menu · Hold Shift+RMB for Windows menu"
                            checked: SystemControl.customDesktopMenuEnabled
                            onToggled: SystemControl.setCustomDesktopMenuEnabled(!SystemControl.customDesktopMenuEnabled)
                        }
                    }

                    // ---------------------------------------------------------
                    // SECTION: SYSTEM
                    // ---------------------------------------------------------
                    Column {
                        visible: m3SettingsWin.activeSection === "system"
                        width: parent.width
                        spacing: 10

                        M3ToggleCard {
                            title: "Start with Windows"
                            subtitle: "Launch SekaiDesk on login · shared across all themes"
                            checked: SystemControl.launchAtStartup
                            onToggled: Qt.callLater(() => SystemControl.toggleLaunchAtStartup())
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
                                    Text { text: "Reset Layout & Colors"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: "Restore default widget positions and synced palette"; font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72 }
                                }
                            }
                            Rectangle {
                                id: resetBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 72; height: 30; radius: 15
                                color: resetBtnMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent; text: "Reset"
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
                                    Text { text: "Theme Presets & Store"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold; color: m3Root.colOnLayer0 }
                                    Text { width: parent.width; elide: Text.ElideRight; text: "Switch between PJSK, Material You & downloadable presets"; font.family: "Segoe UI"; font.pixelSize: 10; color: m3Root.colOnLayer1; opacity: 0.72 }
                                }
                            }
                            Rectangle {
                                id: storeBtn
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                width: 72; height: 30; radius: 15
                                color: storeBtnMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                Text {
                                    anchors.centerIn: parent; text: "Open"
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
