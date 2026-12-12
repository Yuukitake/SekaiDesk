import QtQuick
import Quickshell
import SekaiDesk

Item {
    id: m3DeskMenuRoot

    required property var m3Root

    property bool menuOpen: false
    property bool suppressFade: false
    property bool iconsVis: true
    property bool newSubOpen: false
    property bool subOnLeft: false
    property int rawX: 120
    property int rawY: 120
    property int targetX: 120
    property int targetY: 120
    property int subPanelX: 364
    property int subPanelY: 220
    property int newRowY: 158
    property double openedAt: 0

    readonly property int minX: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMinX !== undefined) ? m3Root.themeHub.virtMinX : 0
    readonly property int minY: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMinY !== undefined) ? m3Root.themeHub.virtMinY : 0
    readonly property int maxX: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMaxX !== undefined) ? m3Root.themeHub.virtMaxX : (m3Root ? m3Root.sw : 1920)
    readonly property int maxY: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMaxY !== undefined) ? m3Root.themeHub.virtMaxY : (m3Root ? m3Root.sh : 1080)

    readonly property int cardW: 244
    readonly property int subW: 178
    readonly property int mainH: m3MenuCol.implicitHeight + 20

    property real popK: menuOpen ? 1.0 : 0.0
    Behavior on popK {
        NumberAnimation {
            duration: m3DeskMenuRoot.menuOpen ? 150 : 110
            easing.type: Easing.BezierSpline
            easing.bezierCurve: m3DeskMenuRoot.menuOpen
                ? [0.05, 0.7, 0.1, 1.0, 1.0, 1.0]
                : [0.3, 0.0, 0.8, 0.15, 1.0, 1.0]
        }
    }

    function updateOpenPlacement(lx, ly) {
        const mainX = Math.max(minX + 8, Math.min(maxX - cardW - 8, lx))
        const mainY = Math.max(minY + 8, Math.min(maxY - mainH - 8, ly))
        const flip = (mainX + cardW + subW > maxX - 8)
        subOnLeft = flip
        targetX = mainX
        targetY = mainY
        subPanelX = flip ? Math.max(minX + 8, mainX - subW + 2) : (mainX + cardW - 2)
        subPanelY = Math.max(minY + 8, Math.min(maxY - m3SubCard.height - 8, mainY + newRowY - 6))
    }

    function refreshSubY() {
        subPanelY = Math.max(minY + 8, Math.min(maxY - m3SubCard.height - 8, targetY + newRowY - 6))
    }

    function closeMenu() {
        m3NewCloseTimer.stop()
        newSubOpen = false
        menuOpen = false
    }

    Connections {
        target: m3Root
        function onFullscreenActiveChanged() {
            if (m3Root.fullscreenActive)
                m3DeskMenuRoot.closeMenu()
        }
    }

    Timer {
        id: m3NewCloseTimer
        interval: 160
        repeat: false
        onTriggered: m3DeskMenuRoot.newSubOpen = false
    }

    Connections {
        target: SystemControl
        function onDesktopContextMenuRequested(lx, ly) {
            if (m3Root.fullscreenActive)
                return
            m3Root.closeAllPopups()
            m3NewCloseTimer.stop()
            m3DeskMenuRoot.suppressFade = false
            m3DeskMenuRoot.newSubOpen = false
            m3DeskMenuRoot.iconsVis = WindowTracker.desktopIconsVisible
            m3DeskMenuRoot.rawX = lx
            m3DeskMenuRoot.rawY = ly
            m3DeskMenuRoot.updateOpenPlacement(lx, ly)
            m3DeskMenuRoot.openedAt = Date.now()
            m3DeskMenuRoot.menuOpen = true
            Qt.callLater(() => {
                if (m3DeskMenuRoot.menuOpen) {
                    m3DeskMenuWin.syncGeo()
                    m3DeskMenuWin.focusActivate()
                    m3DeskCard.forceActiveFocus()
                }
            })
        }
    }

    readonly property var newSubItems: [
        { id: "newFolder", sym: "folder",        fb: "📁", label: "Folder",        sep: false },
        { id: "newLink",   sym: "open_in_new",   fb: "↗",  label: "Shortcut",      sep: true  },
        { id: "newText",   sym: "sticky_note_2", fb: "📄", label: "Text Document", sep: false }
    ]

    readonly property var menuItems: {
        const items = [
            { id: "showIcons",   sym: m3DeskMenuRoot.iconsVis ? "check_box" : "check_box_outline_blank", fb: m3DeskMenuRoot.iconsVis ? "☑" : "☐", label: "Show Desktop Icons", sub: m3DeskMenuRoot.iconsVis ? "On" : "Off", sep: false },
            { id: "refresh",     sym: "refresh",           fb: "↻",  label: "Refresh",               sub: "F5",   sep: false },
            { id: "reduceMem",   sym: "bolt",              fb: "⚡", label: "Reduce Memory",         sub: "Deep", sep: true  },
            { id: "terminal",    sym: "terminal",          fb: ">_", label: "Open Terminal",         sub: "",     sep: false },
            { id: "newMenu",     sym: "create_new_folder", fb: "+",  label: "New",                   sub: "▸",    sep: true  },
            { id: "editWidgets", sym: "open_with",         fb: "✎",  label: m3Root.widgetEditMode ? "Done Editing Widgets" : "Edit Widgets", sub: "", sep: false },
            { id: "wallpaper",   sym: "wallpaper",         fb: "🖼", label: "Change Wallpaper",      sub: "",     sep: false },
            { id: "display",     sym: "brightness_6",      fb: "🖥", label: "Display Settings",      sub: "",     sep: (SystemControl.gpuControlPanelLabel === "") }
        ]
        const gpuLbl = SystemControl.gpuControlPanelLabel || ""
        if (gpuLbl !== "")
            items.push({ id: "gpuPanel", sym: "tune", fb: "🎛", label: gpuLbl, sub: "", sep: true })
        items.push({ id: "winMenu", sym: "open_in_new", fb: "⋯", label: "Show more options", sub: "Shift+RMB", sep: false })
        return items
    }

    function runAction(actionId) {
        if (actionId === "newMenu") {
            m3NewCloseTimer.stop()
            refreshSubY()
            newSubOpen = !newSubOpen
            return
        }
        const rx = rawX
        const ry = rawY
        if (actionId === "winMenu")
            suppressFade = true
        closeMenu()
        Qt.callLater(() => {
            if (actionId === "showIcons") {
                WindowTracker.toggleDesktopIcons()
            } else if (actionId === "refresh") {
                WindowTracker.refreshDesktop()
            } else if (actionId === "reduceMem") {
                RamCleanerService.cleanNowDeep()
            } else if (actionId === "terminal") {
                TerminalService.launchTerminalInDir(WindowTracker.desktopPath())
            } else if (actionId === "newFolder") {
                WindowTracker.createDesktopFolder()
            } else if (actionId === "newLink") {
                WindowTracker.createDesktopShortcut()
            } else if (actionId === "newText") {
                WindowTracker.createDesktopTextFile()
            } else if (actionId === "editWidgets") {
                m3Root.widgetEditMode = !m3Root.widgetEditMode
                if (m3Root.themeHub && typeof m3Root.themeHub.setEditMode === "function")
                    m3Root.themeHub.setEditMode(m3Root.widgetEditMode)
                if (m3Root.widgetEditMode) {
                    m3Root.closeAllPopups()
                    m3Root.sidebarSubView = "widgets"
                    m3Root.sidebarOpen = true
                }
            } else if (actionId === "wallpaper") {
                m3Root.toggleWallpaperPicker()
            } else if (actionId === "display") {
                SystemControl.openSettings("ms-settings:display")
            } else if (actionId === "gpuPanel") {
                SystemControl.openGpuControlPanel()
            } else if (actionId === "winMenu") {
                SystemControl.openNativeDesktopMenu(rx, ry)
            }
        })
    }

    PanelWindow {
        id: m3DeskMenuWin

        visible: (m3DeskMenuRoot.menuOpen || (!m3DeskMenuRoot.suppressFade && m3DeskMenuRoot.popK > 0.01)) && !m3Root.fullscreenActive
        clickThrough: !m3DeskMenuRoot.menuOpen
        blurBehind: false
        color: "transparent"

        x: m3DeskMenuRoot.targetX
        y: m3DeskMenuRoot.targetY
        width: m3DeskMenuRoot.cardW
        height: m3DeskMenuRoot.mainH

        function syncGeo() {
            setPanelGeometry(m3DeskMenuRoot.targetX, m3DeskMenuRoot.targetY, width, height)
        }

        onXChanged: if (visible) syncGeo()
        onYChanged: if (visible) syncGeo()
        onHeightChanged: if (visible) syncGeo()
        onVisibleChanged: {
            if (visible) {
                m3DeskMenuRoot.openedAt = Date.now()
                syncGeo()
                if (m3DeskMenuRoot.menuOpen) {
                    focusActivate()
                    m3DeskCard.forceActiveFocus()
                }
            } else {
                m3NewCloseTimer.stop()
                m3DeskMenuRoot.newSubOpen = false
            }
        }
        onWindowDeactivated: {
            if (m3DeskMenuRoot.menuOpen && (Date.now() - m3DeskMenuRoot.openedAt) > 260)
                m3DeskMenuRoot.closeMenu()
        }

        Timer {
            interval: 40
            repeat: true
            running: m3DeskMenuWin.visible && m3DeskMenuRoot.menuOpen
            onTriggered: {
                if ((Date.now() - m3DeskMenuRoot.openedAt) > 260
                    && m3DeskMenuWin.isPointerOutsideAndPressed()
                    && (!m3NewSubWin.visible || m3NewSubWin.isPointerOutsideAndPressed())) {
                    m3DeskMenuRoot.closeMenu()
                }
            }
        }

        Rectangle {
            id: m3DeskCard
            focus: true
            anchors.fill: parent
            radius: 22
            color: m3Root.colLayer1
            border.width: 1
            border.color: m3Root.colLayer0Border
            opacity: m3DeskMenuRoot.popK
            scale: 0.94 + 0.06 * m3DeskMenuRoot.popK
            clip: true

            Keys.onEscapePressed: m3DeskMenuRoot.closeMenu()

            Column {
                id: m3MenuCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 3

                Repeater {
                    model: m3DeskMenuRoot.menuItems
                    delegate: Column {
                        id: m3RowWrap
                        required property var modelData
                        width: m3MenuCol.width
                        spacing: 3

                        onYChanged: {
                            if (modelData.id === "newMenu")
                                m3DeskMenuRoot.newRowY = m3RowWrap.y + 10
                        }
                        Component.onCompleted: {
                            if (modelData.id === "newMenu")
                                m3DeskMenuRoot.newRowY = m3RowWrap.y + 10
                        }

                        Rectangle {
                            id: m3RowRect
                            readonly property bool rowActive: m3ItemMa.containsMouse || (modelData.id === "newMenu" && m3DeskMenuRoot.newSubOpen)
                            width: parent.width
                            height: 31
                            radius: 13
                            color: rowActive ? m3Root.colPrimaryContainer : "transparent"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 9

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    horizontalAlignment: Text.AlignHCenter
                                    font.family: m3Root.iconFontName
                                    font.pixelSize: 16
                                    text: m3Root.hasSymbols ? modelData.sym : modelData.fb
                                    color: m3RowRect.rowActive ? m3Root.colPrimary : m3Root.colOnLayer1
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 28 - (m3SubTxt.visible ? m3SubTxt.implicitWidth + 6 : 0))
                                    elide: Text.ElideRight
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: m3RowRect.rowActive ? Font.Bold : Font.DemiBold
                                    color: m3RowRect.rowActive ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                                }
                                Text {
                                    id: m3SubTxt
                                    visible: modelData.sub !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.sub
                                    font.family: "Segoe UI"
                                    font.pixelSize: modelData.id === "newMenu" ? 11 : 10
                                    color: m3Root.colOnLayer1
                                    opacity: 0.68
                                }
                            }

                            MouseArea {
                                id: m3ItemMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    if (modelData.id === "newMenu") {
                                        m3NewCloseTimer.stop()
                                        m3DeskMenuRoot.newRowY = m3RowWrap.y + 10
                                        m3DeskMenuRoot.refreshSubY()
                                        m3DeskMenuRoot.newSubOpen = true
                                    } else if (m3DeskMenuRoot.newSubOpen) {
                                        m3NewCloseTimer.restart()
                                    }
                                }
                                onExited: {
                                    if (modelData.id === "newMenu")
                                        m3NewCloseTimer.restart()
                                }
                                onClicked: m3DeskMenuRoot.runAction(modelData.id)
                            }
                        }

                        Rectangle {
                            visible: !!modelData.sep
                            width: parent.width - 12
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1
                            color: m3Root.colLayer0Border
                        }
                    }
                }
            }
        }
    }

    // Separate non-activating flyout PanelWindow for Material You
    PanelWindow {
        id: m3NewSubWin

        noActivate: true
        visible: m3DeskMenuWin.visible && m3DeskMenuRoot.menuOpen && m3DeskMenuRoot.newSubOpen
        clickThrough: false
        blurBehind: false
        color: "transparent"

        x: m3DeskMenuRoot.subPanelX
        y: m3DeskMenuRoot.subPanelY
        width: m3DeskMenuRoot.subW
        height: m3SubCard.height

        function syncGeo() {
            setPanelGeometry(m3DeskMenuRoot.subPanelX, m3DeskMenuRoot.subPanelY, width, height)
        }

        onXChanged: if (visible) syncGeo()
        onYChanged: if (visible) syncGeo()
        onVisibleChanged: {
            if (visible) {
                syncGeo()
                showTopmostNoActivate()
            }
        }

        Rectangle {
            id: m3SubCard
            x: 0
            y: 0
            width: m3DeskMenuRoot.subW
            height: m3SubCol.implicitHeight + 16
            radius: 18
            color: m3Root.colLayer1
            border.width: 1
            border.color: m3Root.colLayer0Border
            opacity: m3DeskMenuRoot.popK

            HoverHandler {
                onHoveredChanged: {
                    if (hovered)
                        m3NewCloseTimer.stop()
                    else
                        m3NewCloseTimer.restart()
                }
            }

            Column {
                id: m3SubCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 2

                Repeater {
                    model: m3DeskMenuRoot.newSubItems
                    delegate: Column {
                        required property var modelData
                        width: m3SubCol.width
                        spacing: 2

                        Rectangle {
                            width: parent.width
                            height: 30
                            radius: 11
                            color: subMa.containsMouse ? m3Root.colPrimaryContainer : "transparent"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 16
                                    horizontalAlignment: Text.AlignHCenter
                                    font.family: m3Root.iconFontName
                                    font.pixelSize: 15
                                    text: m3Root.hasSymbols ? modelData.sym : modelData.fb
                                    color: subMa.containsMouse ? m3Root.colPrimary : m3Root.colOnLayer1
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: subMa.containsMouse ? Font.Bold : Font.DemiBold
                                    color: subMa.containsMouse ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                                }
                            }
                            MouseArea {
                                id: subMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: m3NewCloseTimer.stop()
                                onClicked: m3DeskMenuRoot.runAction(modelData.id)
                            }
                        }

                        Rectangle {
                            visible: !!modelData.sep
                            width: parent.width - 10
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1
                            color: m3Root.colLayer0Border
                        }
                    }
                }
            }
        }
    }
}
