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
    readonly property int cardW: 248
    readonly property int subW: 176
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
        if (baseName === "ctx:eye")
            return "qrc:/qml/icons/ctx-pjsk/" + (deskMenuRoot.iconsVis ? "eye-on.png" : "eye-off.png")
        if (baseName.indexOf("ctx:") === 0)
            return "qrc:/qml/icons/ctx-pjsk/" + baseName.slice(4) + ".png"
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

    function tx(enTxt, viTxt) {
        return (themeHub && typeof themeHub.tr === "function") ? themeHub.tr(enTxt, viTxt) : enTxt
    }

    readonly property var newSubItems: [
        { id: "newFolder", icon: "ctx:new-folder", label: tx("Folder",        "Thư mục"),          tint: "#FBBF24", sep: false },
        { id: "newLink",   icon: "copy",           label: tx("Shortcut",      "Lối tắt"),          tint: "#38BDF8", sep: true  },
        { id: "newText",   icon: "document-text",  label: tx("Text Document", "Tài liệu văn bản"), tint: "#A78BFA", sep: false }
    ]

    readonly property var menuItems: {
        const items = [
            { id: "showIcons",   icon: "ctx:eye",              label: tx("Desktop icons",    "Hiện biểu tượng nền"), sub: deskMenuRoot.iconsVis ? tx("ON", "BẬT") : tx("OFF", "TẮT"), tint: "#34D399", pillKind: deskMenuRoot.iconsVis ? "on" : "off", sep: false },
            { id: "refresh",     icon: "ctx:refresh",          label: tx("Refresh",          "Làm mới màn hình"),    sub: "F5",   tint: "#38BDF8", pillKind: "key", sep: false },
            { id: "reduceMem",   icon: "ctx:clean-ram",        label: tx("Clean RAM",        "Dọn RAM"),             sub: tx("Deep", "Sâu"), tint: "#86EFAC", pillKind: "accentB", sep: true  },
            { id: "terminal",    icon: "ctx:terminal",         label: tx("Open Terminal",    "Mở Terminal"),         sub: "",     tint: "#A78BFA", pillKind: "", sep: false },
            { id: "newMenu",     icon: "ctx:new-folder",       label: tx("New",              "Tạo mới"),             sub: "▸",    tint: "#FBBF24", pillKind: "arrow", sep: true  },
            { id: "editWidgets", icon: "ctx:edit-widget",      label: (themeHub && themeHub.editMode) ? tx("Done Editing", "Xong chỉnh Widget") : tx("Edit Widgets", "Chỉnh sửa Widget"), sub: "", tint: String(deskMenuRoot.accentACol), pillKind: "", sep: false },
            { id: "wallpaper",   icon: "ctx:wallpaper",        label: tx("Change Wallpaper", "Đổi hình nền"),        sub: "",     tint: String(deskMenuRoot.accentBCol), pillKind: "", sep: false },
            { id: "display",     icon: "ctx:display-settings", label: tx("Display Settings", "Cài đặt hiển thị"),    sub: "",     tint: "#60A5FA", pillKind: "", sep: (SystemControl.gpuControlPanelLabel === "") }
        ]
        const gpuLbl = SystemControl.gpuControlPanelLabel || ""
        if (gpuLbl !== "") {
            const gl = gpuLbl.toLowerCase()
            const gpuIc = gl.indexOf("amd") >= 0 ? "ctx:gpu-amd" : (gl.indexOf("intel") >= 0 ? "ctx:gpu-intel" : "ctx:gpu-nvidia")
            items.push({ id: "gpuPanel", icon: gpuIc, label: gpuLbl, sub: "", tint: "#2DD4BF", pillKind: "", sep: true })
        }
        items.push({ id: "winMenu", icon: "ctx:more-options", label: tx("More options", "Tùy chọn khác"), sub: "Shift+RMB", tint: "#BAE6FD", pillKind: "shiftKey", sep: false })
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
            height: menuCol.implicitHeight + menuBanner.height + 18
            radius: 17
            color: deskMenuRoot.cardBgCol
            border.width: 2.5
            border.color: deskMenuRoot.darkBg ? "#475569" : deskMenuRoot.inkCol
            clip: true

            // Pastel halftone top header banner ("DESKTOP MENU" + ✦ ◇), inset inside border so corners never overflow
            Rectangle {
                id: menuBanner
                x: 2.5
                y: 2.5
                width: parent.width - 5
                height: 28
                radius: 14.5
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: deskMenuRoot.darkBg ? "#22463E" : "#C4F5D3" }
                    GradientStop { position: 1.0; color: deskMenuRoot.darkBg ? "#1E3A54" : "#A2EBE1" }
                }

                // Flatten only the bottom half of menuBanner so top stays rounded and bottom meets hairline cleanly
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 14
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: deskMenuRoot.darkBg ? "#22463E" : "#C4F5D3" }
                        GradientStop { position: 1.0; color: deskMenuRoot.darkBg ? "#1E3A54" : "#A2EBE1" }
                    }
                }

                Canvas {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8; topMargin: 4; bottomMargin: 3 }
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.clearRect(0, 0, width, height)
                        ctx.fillStyle = deskMenuRoot.darkBg ? "#FFFFFF" : String(deskMenuRoot.inkCol)
                        ctx.globalAlpha = 0.09
                        const step = 6
                        for (let y = 3; y < height; y += step) {
                            for (let x = ((y / step) % 2 === 0 ? 3 : 6); x < width; x += step) {
                                ctx.beginPath()
                                ctx.arc(x, y, 1.0, 0, Math.PI * 2)
                                ctx.fill()
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: bannerTagLbl.implicitWidth + 14
                    height: 17
                    radius: 8
                    color: deskMenuRoot.inkCol
                    Text {
                        id: bannerTagLbl
                        anchors.centerIn: parent
                        text: "DESKTOP MENU"
                        font.family: "Segoe UI"
                        font.pixelSize: 9
                        font.weight: Font.Black
                        font.letterSpacing: 0.4
                        color: "#FFFFFF"
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 11
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✦"
                        font.pixelSize: 11
                        color: deskMenuRoot.darkBg ? "#E2E8F0" : deskMenuRoot.inkCol
                    }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        rotation: 45
                        radius: 1
                        color: "transparent"
                        border.width: 1.5
                        border.color: deskMenuRoot.darkBg ? "#E2E8F0" : deskMenuRoot.inkCol
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1.5
                    color: deskMenuRoot.darkBg ? "#475569" : deskMenuRoot.inkCol
                }
            }

            Column {
                id: menuCol
                x: 8
                y: menuBanner.y + menuBanner.height + 6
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
                            width: parent.width
                            height: 31
                            radius: 9
                            color: rowActive ? (deskMenuRoot.darkBg ? "#225444" : "#8FF0B8") : "transparent"
                            border.width: rowActive ? 2 : 0
                            border.color: deskMenuRoot.inkCol

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 9

                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 20
                                    height: 20
                                    sourceSize.width: 48
                                    sourceSize.height: 48
                                    smooth: true
                                    mipmap: true
                                    source: deskMenuRoot.iconUrl(modelData.icon, menuRowRect.rowActive)
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 30 - (subBadge.visible ? subBadge.width + 8 : (subArrowIcon.visible ? 18 : 0)))
                                    elide: Text.ElideRight
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: menuRowRect.rowActive ? Font.Black : Font.DemiBold
                                    color: (menuRowRect.rowActive && !deskMenuRoot.darkBg)
                                        ? deskMenuRoot.inkCol
                                        : (deskMenuRoot.darkBg ? "#F1F5F9" : deskMenuRoot.inkCol)
                                }

                                // Clean arrow chevron for submenu row
                                Image {
                                    id: subArrowIcon
                                    visible: modelData.pillKind === "arrow"
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12
                                    height: 12
                                    sourceSize.width: 24
                                    sourceSize.height: 24
                                    smooth: true
                                    source: "qrc:/qml/icons/ctx-pjsk/chevron-right.png"
                                }

                                // Styled Keycap / Status Pill
                                Rectangle {
                                    id: subBadge
                                    visible: modelData.sub !== "" && modelData.pillKind !== "arrow"
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: subLbl.implicitWidth + 12
                                    height: 19
                                    radius: (modelData.pillKind === "key" || modelData.pillKind === "shiftKey") ? 6 : 9
                                    color: {
                                        if (modelData.pillKind === "on") return "#86EFAC"
                                        if (modelData.pillKind === "off") return "#FFE0CC"
                                        if (modelData.pillKind === "accentB") return deskMenuRoot.darkBg ? "#34D399" : deskMenuRoot.inkCol
                                        if (modelData.pillKind === "shiftKey") return "#BAE6FD"
                                        return deskMenuRoot.darkBg ? "#252B44" : "#FFFFFF"
                                    }
                                    border.width: 1.5
                                    border.color: (deskMenuRoot.darkBg && modelData.pillKind === "key") ? "#64748B" : deskMenuRoot.inkCol

                                    Text {
                                        id: subLbl
                                        anchors.centerIn: parent
                                        text: modelData.sub
                                        font.family: (modelData.pillKind === "key" || modelData.pillKind === "shiftKey") ? "Consolas" : "Segoe UI"
                                        font.pixelSize: 9
                                        font.weight: Font.Black
                                        color: modelData.pillKind === "accentB"
                                            ? (deskMenuRoot.darkBg ? deskMenuRoot.inkCol : "#FFFFFF")
                                            : ((modelData.pillKind === "key" && deskMenuRoot.darkBg) ? "#F1F5F9" : deskMenuRoot.inkCol)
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
                                height: 1
                                color: deskMenuRoot.darkBg ? "#475569" : "#CBD5E1"
                            }
                            Rectangle {
                                id: sepDiamond
                                anchors.centerIn: parent
                                width: 5; height: 5; rotation: 45; radius: 1
                                color: deskMenuRoot.darkBg ? "#94A3B8" : deskMenuRoot.inkCol
                            }
                            Rectangle {
                                anchors.left: sepDiamond.right
                                anchors.leftMargin: 6
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 1
                                color: deskMenuRoot.darkBg ? "#475569" : "#CBD5E1"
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
                        id: subRowWrap
                        required property var modelData
                        width: subCol.width
                        spacing: 3

                        Rectangle {
                            id: subRowRect
                            readonly property bool subActive: subItemMa.containsMouse
                            width: parent.width
                            height: 30
                            radius: 9
                            color: subActive ? (deskMenuRoot.darkBg ? "#225444" : "#8FF0B8") : "transparent"
                            border.width: subActive ? 2 : 0
                            border.color: deskMenuRoot.inkCol

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 17
                                    height: 17
                                    sourceSize.width: 36
                                    sourceSize.height: 36
                                    smooth: true
                                    source: deskMenuRoot.iconUrl(modelData.icon, subItemMa.containsMouse)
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
