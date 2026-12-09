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

    readonly property int shadow: 5
    readonly property int cardW: 262
    readonly property int subW: 192
    readonly property bool darkBg: !!(themeHub && themeHub.phoneDarkMode)
    readonly property color inkCol: (themeHub && themeHub.darkInk) ? themeHub.darkInk : "#1A1B2E"
    readonly property color accentACol: (themeHub && themeHub.accentA) ? themeHub.accentA : "#33AAEE"
    readonly property color accentBCol: (themeHub && themeHub.accentB) ? themeHub.accentB : "#FF66AA"
    readonly property color cardBgCol: darkBg ? "#181C2E" : "#FFFDF9"
    readonly property color hoverBgCol: darkBg
        ? Qt.rgba(accentACol.r, accentACol.g, accentACol.b, 0.24)
        : (themeHub && themeHub.hoverTint ? themeHub.hoverTint : "#E8F6FF")
    readonly property string bandTag: (themeHub && themeHub.currentBand && themeHub.currentBand.shortName)
        ? String(themeHub.currentBand.shortName)
        : "SEKAI"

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
        { id: "newFolder", icon: "folder-2",      label: "Folder",        tint: "#FBBF24", sep: false },
        { id: "newLink",   icon: "copy",          label: "Shortcut",      tint: "#38BDF8", sep: true  },
        { id: "newText",   icon: "document-text", label: "Text Document", tint: "#A78BFA", sep: false }
    ]

    readonly property var menuItems: {
        const items = [
            { id: "showIcons",   icon: "checklist", label: "Show Desktop Icons", sub: deskMenuRoot.iconsVis ? "ON" : "OFF", tint: "#34D399", pillKind: deskMenuRoot.iconsVis ? "on" : "off", sep: false },
            { id: "refresh",     icon: "restart",   label: "Refresh Desktop",    sub: "F5",   tint: "#38BDF8", pillKind: "key", sep: false },
            { id: "reduceMem",   icon: "rocket",    label: "Reduce Memory",      sub: "Deep", tint: "#F472B6", pillKind: "accentB", sep: true  },
            { id: "terminal",    icon: "command",   label: "Open Terminal",      sub: "",     tint: "#A78BFA", pillKind: "", sep: false },
            { id: "newMenu",     icon: "folder-2",  label: "New",                sub: "▸",    tint: "#FBBF24", pillKind: "arrow", sep: true  },
            { id: "editWidgets", icon: "pen",       label: (themeHub && themeHub.editMode) ? "Done Editing Widgets" : "Edit Desktop Widgets", sub: "", tint: String(deskMenuRoot.accentACol), pillKind: "", sep: false },
            { id: "wallpaper",   icon: "gallery",   label: "Change Wallpaper",   sub: "",     tint: String(deskMenuRoot.accentBCol), pillKind: "", sep: false },
            { id: "display",     icon: "monitor",   label: "Display Settings",   sub: "",     tint: "#60A5FA", pillKind: "", sep: (SystemControl.gpuControlPanelLabel === "") }
        ]
        const gpuLbl = SystemControl.gpuControlPanelLabel || ""
        if (gpuLbl !== "")
            items.push({ id: "gpuPanel", icon: "settings", label: gpuLbl, sub: "", tint: "#2DD4BF", pillKind: "", sep: true })
        items.push({ id: "winMenu", icon: "global", label: "Show more options", sub: "Shift+RMB", tint: "#94A3B8", pillKind: "key", sep: false })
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
            radius: 17
            color: deskMenuRoot.inkCol
        }

        Rectangle {
            id: cardRect
            x: 0
            y: 0
            width: deskMenuRoot.cardW
            height: menuCol.implicitHeight + 22
            radius: 17
            color: deskMenuRoot.cardBgCol
            border.width: 2.5
            border.color: deskMenuRoot.inkCol
            clip: true

            // Subtle SekaiPop halftone background
            Canvas {
                anchors.fill: parent
                anchors.margins: 3
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    ctx.fillStyle = deskMenuRoot.darkBg ? "#FFFFFF" : String(deskMenuRoot.inkCol)
                    ctx.globalAlpha = deskMenuRoot.darkBg ? 0.045 : 0.04
                    const step = 11
                    for (let y = 6; y < height; y += step) {
                        for (let x = 6; x < width; x += step) {
                            ctx.beginPath()
                            ctx.arc(x, y, 1.2, 0, Math.PI * 2)
                            ctx.fill()
                        }
                    }
                }
            }

            // Slim SekaiPop top gradient accent strip (no awkward header banner)
            Rectangle {
                id: menuAccentBar
                x: 10
                y: 7
                width: parent.width - 20
                height: 4
                radius: 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: deskMenuRoot.accentACol }
                    GradientStop { position: 1.0; color: deskMenuRoot.accentBCol }
                }
            }

            Column {
                id: menuCol
                x: 8
                y: menuAccentBar.y + menuAccentBar.height + 5
                width: deskMenuRoot.cardW - 16
                spacing: 3

                Repeater {
                    model: deskMenuRoot.menuItems
                    delegate: Column {
                        id: rowWrap
                        required property var modelData
                        width: menuCol.width
                        spacing: 3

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
                            readonly property color rowTint: modelData.tint || String(deskMenuRoot.accentACol)
                            width: parent.width
                            height: 31
                            radius: 9
                            color: rowActive ? deskMenuRoot.hoverBgCol : "transparent"
                            border.width: rowActive ? 2 : 0
                            border.color: deskMenuRoot.inkCol

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 7
                                spacing: 8

                                // Pastel SekaiPop Icon Chip
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 21; height: 21; radius: 6
                                    color: menuRowRect.rowActive
                                        ? menuRowRect.rowTint
                                        : Qt.rgba(menuRowRect.rowTint.r, menuRowRect.rowTint.g, menuRowRect.rowTint.b, deskMenuRoot.darkBg ? 0.24 : 0.20)
                                    border.width: menuRowRect.rowActive ? 1.5 : 1
                                    border.color: menuRowRect.rowActive
                                        ? deskMenuRoot.inkCol
                                        : Qt.rgba(menuRowRect.rowTint.r, menuRowRect.rowTint.g, menuRowRect.rowTint.b, 0.55)

                                    Image {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        sourceSize.width: 22
                                        sourceSize.height: 22
                                        smooth: true
                                        source: deskMenuRoot.iconUrl(modelData.icon, menuRowRect.rowActive)
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 30 - (subBadge.visible ? subBadge.width + 6 : 0))
                                    elide: Text.ElideRight
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: menuRowRect.rowActive ? Font.Black : Font.DemiBold
                                    color: (menuRowRect.rowActive && !deskMenuRoot.darkBg)
                                        ? deskMenuRoot.inkCol
                                        : (deskMenuRoot.darkBg ? "#F1F5F9" : deskMenuRoot.inkCol)
                                }

                                // Styled Keycap / Status Pill
                                Rectangle {
                                    id: subBadge
                                    visible: modelData.sub !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: subLbl.implicitWidth + 10
                                    height: 18
                                    radius: 6
                                    color: {
                                        if (modelData.pillKind === "on") return "#7AE0B8"
                                        if (modelData.pillKind === "off") return "#FFE4EA"
                                        if (modelData.pillKind === "accentB") return deskMenuRoot.accentBCol
                                        if (modelData.pillKind === "arrow") return Qt.rgba(menuRowRect.rowTint.r, menuRowRect.rowTint.g, menuRowRect.rowTint.b, 0.28)
                                        return deskMenuRoot.darkBg ? "#252B44" : "#FFFFFF"
                                    }
                                    border.width: 1.5
                                    border.color: deskMenuRoot.inkCol

                                    Text {
                                        id: subLbl
                                        anchors.centerIn: parent
                                        text: modelData.sub
                                        font.family: "Consolas"
                                        font.pixelSize: modelData.id === "newMenu" ? 10 : 9
                                        font.weight: Font.Bold
                                        color: (modelData.pillKind === "key" && deskMenuRoot.darkBg) ? "#F1F5F9" : deskMenuRoot.inkCol
                                    }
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

                        // Decorated divider with center mini diamond
                        Item {
                            visible: !!modelData.sep
                            width: parent.width - 8
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 6
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: sepDiamond.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                height: 1.5
                                radius: 1
                                color: deskMenuRoot.accentACol
                                opacity: 0.45
                            }
                            Rectangle {
                                id: sepDiamond
                                anchors.centerIn: parent
                                width: 5; height: 5; rotation: 45; radius: 1
                                color: deskMenuRoot.accentBCol
                                border.width: 1; border.color: deskMenuRoot.inkCol
                            }
                            Rectangle {
                                anchors.left: sepDiamond.right
                                anchors.leftMargin: 6
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 1.5
                                radius: 1
                                color: deskMenuRoot.accentBCol
                                opacity: 0.45
                            }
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
            radius: 15
            color: deskMenuRoot.inkCol
        }

        Rectangle {
            id: subCard
            x: 0
            y: 0
            width: deskMenuRoot.subW
            height: subCol.implicitHeight + 21
            radius: 15
            color: deskMenuRoot.cardBgCol
            border.width: 2.5
            border.color: deskMenuRoot.inkCol
            clip: true

            Rectangle {
                x: 6; y: 5
                width: parent.width - 12; height: 4; radius: 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: deskMenuRoot.accentACol }
                    GradientStop { position: 1.0; color: deskMenuRoot.accentBCol }
                }
            }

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
                y: 13
                width: deskMenuRoot.subW - 14
                spacing: 3

                Repeater {
                    model: deskMenuRoot.newSubItems
                    delegate: Column {
                        required property var modelData
                        width: subCol.width
                        spacing: 3

                        Rectangle {
                            id: subRowRect
                            readonly property color subTint: modelData.tint || String(deskMenuRoot.accentACol)
                            width: parent.width
                            height: 30
                            radius: 9
                            color: subItemMa.containsMouse ? deskMenuRoot.hoverBgCol : "transparent"
                            border.width: subItemMa.containsMouse ? 2 : 0
                            border.color: deskMenuRoot.inkCol

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 8
                                spacing: 8

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20; height: 20; radius: 6
                                    color: subItemMa.containsMouse
                                        ? subRowRect.subTint
                                        : Qt.rgba(subRowRect.subTint.r, subRowRect.subTint.g, subRowRect.subTint.b, deskMenuRoot.darkBg ? 0.24 : 0.20)
                                    border.width: subItemMa.containsMouse ? 1.5 : 1
                                    border.color: subItemMa.containsMouse
                                        ? deskMenuRoot.inkCol
                                        : Qt.rgba(subRowRect.subTint.r, subRowRect.subTint.g, subRowRect.subTint.b, 0.55)
                                    Image {
                                        anchors.centerIn: parent
                                        width: 12
                                        height: 12
                                        sourceSize.width: 22
                                        sourceSize.height: 22
                                        smooth: true
                                        source: deskMenuRoot.iconUrl(modelData.icon, subItemMa.containsMouse)
                                    }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: subItemMa.containsMouse ? Font.Black : Font.DemiBold
                                    color: (subItemMa.containsMouse && !deskMenuRoot.darkBg)
                                        ? deskMenuRoot.inkCol
                                        : (deskMenuRoot.darkBg ? "#F1F5F9" : deskMenuRoot.inkCol)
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
                            width: parent.width - 10
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1.5
                            radius: 1
                            color: deskMenuRoot.accentACol
                            opacity: 0.45
                        }
                    }
                }
            }
        }
    }
}
