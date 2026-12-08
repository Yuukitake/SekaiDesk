import QtQuick
import Quickshell
import SekaiDesk

Item {
    id: deskMenuRoot

    required property var themeHub
    required property bool fullscreenActive

    property bool menuOpen: false
    property bool iconsVis: true
    property bool newSubOpen: false
    property bool subOnLeft: false
    property int rawX: 120
    property int rawY: 120
    property int panelX: 120
    property int panelY: 120
    property int subPanelX: 356
    property int subPanelY: 240
    property int newRowY: 128
    property double openedAt: 0

    readonly property int shadow: 4
    readonly property int cardW: 238
    readonly property int subW: 174
    readonly property bool darkBg: !!(themeHub && themeHub.phoneDarkMode)

    readonly property int minX: (themeHub && themeHub.virtMinX !== undefined) ? themeHub.virtMinX : 0
    readonly property int minY: (themeHub && themeHub.virtMinY !== undefined) ? themeHub.virtMinY : 0
    readonly property int maxX: (themeHub && themeHub.virtMaxX !== undefined) ? themeHub.virtMaxX : 1920
    readonly property int maxY: (themeHub && themeHub.virtMaxY !== undefined) ? themeHub.virtMaxY : 1080

    function iconUrl(baseName, rowActive) {
        return "qrc:/qml/icons/" + baseName + ((darkBg && !rowActive) ? "-light.svg" : "-dark.svg")
    }

    function updateOpenPlacement(lx, ly) {
        const mainH = cardRect.height + shadow
        const subH = subCard.height + shadow
        const mainX = Math.max(minX + 8, Math.min(maxX - cardW - shadow - 8, lx))
        const mainY = Math.max(minY + 8, Math.min(maxY - mainH - 8, ly))
        const flip = (mainX + cardW + subW + shadow > maxX - 8)
        subOnLeft = flip
        panelX = mainX
        panelY = mainY
        subPanelX = flip ? Math.max(minX + 8, mainX - subW + 2) : (mainX + cardW - 2)
        subPanelY = Math.max(minY + 8, Math.min(maxY - subH - 8, mainY + newRowY - 6))
    }

    function refreshSubY() {
        const subH = subCard.height + shadow
        subPanelY = Math.max(minY + 8, Math.min(maxY - subH - 8, panelY + newRowY - 6))
    }

    function closeMenu() {
        newCloseTimer.stop()
        newSubOpen = false
        menuOpen = false
    }

    onFullscreenActiveChanged: if (fullscreenActive) closeMenu()

    Timer {
        id: newCloseTimer
        interval: 160
        repeat: false
        onTriggered: deskMenuRoot.newSubOpen = false
    }

    Connections {
        target: SystemControl
        function onDesktopContextMenuRequested(lx, ly) {
            if (deskMenuRoot.fullscreenActive)
                return
            newCloseTimer.stop()
            deskMenuRoot.newSubOpen = false
            deskMenuRoot.iconsVis = WindowTracker.desktopIconsVisible
            deskMenuRoot.rawX = lx
            deskMenuRoot.rawY = ly
            deskMenuRoot.updateOpenPlacement(lx, ly)
            deskMenuRoot.openedAt = Date.now()
            deskMenuRoot.menuOpen = true
            Qt.callLater(() => {
                if (deskMenuRoot.menuOpen) {
                    deskMenuWin.syncGeo()
                    deskMenuWin.focusActivate()
                    menuKeyCatcher.forceActiveFocus()
                }
            })
        }
    }

    readonly property var newSubItems: [
        { id: "newFolder", icon: "folder-2",      label: "Folder",        sep: false },
        { id: "newLink",   icon: "copy",          label: "Shortcut",      sep: true  },
        { id: "newText",   icon: "document-text", label: "Text Document", sep: false }
    ]

    readonly property var menuItems: {
        const items = [
            { id: "showIcons",   icon: "checklist", label: "Show Desktop Icons", sub: deskMenuRoot.iconsVis ? "ON" : "OFF", sep: false },
            { id: "refresh",     icon: "restart",   label: "Refresh Desktop",    sub: "F5",   sep: false },
            { id: "reduceMem",   icon: "rocket",    label: "Reduce Memory",      sub: "Deep", sep: true  },
            { id: "terminal",    icon: "command",   label: "Open Terminal",      sub: "",     sep: false },
            { id: "newMenu",     icon: "folder-2",  label: "New",                sub: "▸",    sep: true  },
            { id: "editWidgets", icon: "pen",       label: (themeHub && themeHub.editMode) ? "Done Editing Widgets" : "Edit Desktop Widgets", sub: "", sep: false },
            { id: "wallpaper",   icon: "gallery",   label: "Change Wallpaper",   sub: "",     sep: false },
            { id: "display",     icon: "monitor",   label: "Display Settings",   sub: "",     sep: (SystemControl.gpuControlPanelLabel === "") }
        ]
        const gpuLbl = SystemControl.gpuControlPanelLabel || ""
        if (gpuLbl !== "")
            items.push({ id: "gpuPanel", icon: "settings", label: gpuLbl, sub: "", sep: true })
        items.push({ id: "winMenu", icon: "global", label: "Show more options", sub: "Shift+RMB", sep: false })
        return items
    }

    function runAction(actionId) {
        if (actionId === "newMenu") {
            newCloseTimer.stop()
            refreshSubY()
            newSubOpen = !newSubOpen
            return
        }
        const rx = rawX
        const ry = rawY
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
            } else if (actionId === "editWidgets" && themeHub) {
                themeHub.setEditMode(!themeHub.editMode)
            } else if (actionId === "wallpaper" && themeHub) {
                themeHub.openWallpapers()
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
        id: deskMenuWin

        visible: deskMenuRoot.menuOpen && !deskMenuRoot.fullscreenActive
        clickThrough: false
        blurBehind: false
        color: "transparent"

        x: deskMenuRoot.panelX
        y: deskMenuRoot.panelY
        width: deskMenuRoot.cardW + deskMenuRoot.shadow
        height: cardRect.height + deskMenuRoot.shadow

        function syncGeo() {
            setPanelGeometry(deskMenuRoot.panelX, deskMenuRoot.panelY, width, height)
        }

        onXChanged: if (visible) syncGeo()
        onYChanged: if (visible) syncGeo()
        onHeightChanged: if (visible) syncGeo()
        onVisibleChanged: {
            if (visible) {
                deskMenuRoot.openedAt = Date.now()
                syncGeo()
                focusActivate()
                menuKeyCatcher.forceActiveFocus()
            } else {
                newCloseTimer.stop()
                deskMenuRoot.newSubOpen = false
            }
        }
        onWindowDeactivated: {
            if (deskMenuRoot.menuOpen && (Date.now() - deskMenuRoot.openedAt) > 260)
                deskMenuRoot.closeMenu()
        }

        Timer {
            interval: 40
            repeat: true
            running: deskMenuWin.visible
            onTriggered: {
                if ((Date.now() - deskMenuRoot.openedAt) > 260
                    && deskMenuWin.isPointerOutsideAndPressed()
                    && (!newSubWin.visible || newSubWin.isPointerOutsideAndPressed())) {
                    deskMenuRoot.closeMenu()
                }
            }
        }

        Item {
            id: menuKeyCatcher
            focus: true
            Keys.onEscapePressed: deskMenuRoot.closeMenu()
        }

        // Main menu hard offset comic shadow
        Rectangle {
            x: deskMenuRoot.shadow
            y: deskMenuRoot.shadow
            width: deskMenuRoot.cardW
            height: cardRect.height
            radius: 15
            color: "#1A1B2E"
        }

        Rectangle {
            id: cardRect
            x: 0
            y: 0
            width: deskMenuRoot.cardW
            height: menuCol.implicitHeight + 16
            radius: 15
            color: deskMenuRoot.themeHub ? deskMenuRoot.themeHub.phoneCardBg : "#F8FAFC"
            border.width: 2.5
            border.color: "#1A1B2E"

            Column {
                id: menuCol
                x: 8
                y: 8
                width: deskMenuRoot.cardW - 16
                spacing: 2

                Repeater {
                    model: deskMenuRoot.menuItems
                    delegate: Column {
                        id: rowWrap
                        required property var modelData
                        width: menuCol.width
                        spacing: 2

                        onYChanged: {
                            if (modelData.id === "newMenu")
                                deskMenuRoot.newRowY = rowWrap.y + menuCol.y
                        }
                        Component.onCompleted: {
                            if (modelData.id === "newMenu")
                                deskMenuRoot.newRowY = rowWrap.y + menuCol.y
                        }

                        Rectangle {
                            id: menuRowRect
                            readonly property bool rowActive: itemMa.containsMouse || (modelData.id === "newMenu" && deskMenuRoot.newSubOpen)
                            width: parent.width
                            height: 30
                            radius: 8
                            color: rowActive
                                ? (deskMenuRoot.themeHub ? deskMenuRoot.themeHub.hoverTint : "#D9FFF6")
                                : "transparent"
                            border.width: rowActive ? 1.5 : 0
                            border.color: "#1A1B2E"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    sourceSize.width: 24
                                    sourceSize.height: 24
                                    smooth: true
                                    source: deskMenuRoot.iconUrl(modelData.icon, menuRowRect.rowActive)
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 22 - (subLbl.visible ? subLbl.implicitWidth + 6 : 0))
                                    elide: Text.ElideRight
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: menuRowRect.rowActive ? Font.Bold : Font.DemiBold
                                    color: menuRowRect.rowActive ? "#1A1B2E" : (deskMenuRoot.themeHub ? deskMenuRoot.themeHub.phoneInk : "#1A1B2E")
                                }
                                Text {
                                    id: subLbl
                                    visible: modelData.sub !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.sub
                                    font.family: "Consolas"
                                    font.pixelSize: modelData.id === "newMenu" ? 11 : 9
                                    font.weight: Font.Bold
                                    color: menuRowRect.rowActive ? "#1A1B2E" : (deskMenuRoot.themeHub ? deskMenuRoot.themeHub.phoneMutedInk : "#64748B")
                                }
                            }

                            MouseArea {
                                id: itemMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    if (modelData.id === "newMenu") {
                                        newCloseTimer.stop()
                                        deskMenuRoot.newRowY = rowWrap.y + menuCol.y
                                        deskMenuRoot.refreshSubY()
                                        deskMenuRoot.newSubOpen = true
                                    } else if (deskMenuRoot.newSubOpen) {
                                        newCloseTimer.restart()
                                    }
                                }
                                onExited: {
                                    if (modelData.id === "newMenu")
                                        newCloseTimer.restart()
                                }
                                onClicked: deskMenuRoot.runAction(modelData.id)
                            }
                        }

                        Rectangle {
                            visible: !!modelData.sep
                            width: parent.width - 8
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1
                            color: deskMenuRoot.themeHub ? deskMenuRoot.themeHub.phoneBorder : "#CBD5E1"
                            opacity: 0.45
                        }
                    }
                }
            }
        }
    }

    // Separate non-activating flyout PanelWindow (zero mask churn, zero focus steal)
    PanelWindow {
        id: newSubWin

        noActivate: true
        visible: deskMenuWin.visible && deskMenuRoot.newSubOpen
        clickThrough: false
        blurBehind: false
        color: "transparent"

        x: deskMenuRoot.subPanelX
        y: deskMenuRoot.subPanelY
        width: deskMenuRoot.subW + deskMenuRoot.shadow
        height: subCard.height + deskMenuRoot.shadow

        function syncGeo() {
            setPanelGeometry(deskMenuRoot.subPanelX, deskMenuRoot.subPanelY, width, height)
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
            x: deskMenuRoot.shadow
            y: deskMenuRoot.shadow
            width: deskMenuRoot.subW
            height: subCard.height
            radius: 13
            color: "#1A1B2E"
        }

        Rectangle {
            id: subCard
            x: 0
            y: 0
            width: deskMenuRoot.subW
            height: subCol.implicitHeight + 14
            radius: 13
            color: deskMenuRoot.themeHub ? deskMenuRoot.themeHub.phoneCardBg : "#F8FAFC"
            border.width: 2.5
            border.color: "#1A1B2E"

            HoverHandler {
                onHoveredChanged: {
                    if (hovered)
                        newCloseTimer.stop()
                    else
                        newCloseTimer.restart()
                }
            }

            Column {
                id: subCol
                x: 7
                y: 7
                width: deskMenuRoot.subW - 14
                spacing: 2

                Repeater {
                    model: deskMenuRoot.newSubItems
                    delegate: Column {
                        required property var modelData
                        width: subCol.width
                        spacing: 2

                        Rectangle {
                            width: parent.width
                            height: 29
                            radius: 8
                            color: subItemMa.containsMouse
                                ? (deskMenuRoot.themeHub ? deskMenuRoot.themeHub.hoverTint : "#D9FFF6")
                                : "transparent"
                            border.width: subItemMa.containsMouse ? 1.5 : 0
                            border.color: "#1A1B2E"

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14
                                    height: 14
                                    sourceSize.width: 22
                                    sourceSize.height: 22
                                    smooth: true
                                    source: deskMenuRoot.iconUrl(modelData.icon, subItemMa.containsMouse)
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: subItemMa.containsMouse ? Font.Bold : Font.DemiBold
                                    color: subItemMa.containsMouse ? "#1A1B2E" : (deskMenuRoot.themeHub ? deskMenuRoot.themeHub.phoneInk : "#1A1B2E")
                                }
                            }

                            MouseArea {
                                id: subItemMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: newCloseTimer.stop()
                                onClicked: deskMenuRoot.runAction(modelData.id)
                            }
                        }

                        Rectangle {
                            visible: !!modelData.sep
                            width: parent.width - 8
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1
                            color: deskMenuRoot.themeHub ? deskMenuRoot.themeHub.phoneBorder : "#CBD5E1"
                            opacity: 0.45
                        }
                    }
                }
            }
        }
    }
}
