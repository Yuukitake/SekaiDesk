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
    property int glassGen: 0
    property int subGlassGen: 0
    property int capH: 0

    readonly property int minX: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMinX !== undefined) ? m3Root.themeHub.virtMinX : 0
    readonly property int minY: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMinY !== undefined) ? m3Root.themeHub.virtMinY : 0
    readonly property int maxX: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMaxX !== undefined) ? m3Root.themeHub.virtMaxX : (m3Root ? m3Root.sw : 1920)
    readonly property int maxY: (m3Root && m3Root.themeHub && m3Root.themeHub.virtMaxY !== undefined) ? m3Root.themeHub.virtMaxY : (m3Root ? m3Root.sh : 1080)

    readonly property int cardW: 214
    readonly property int subW: 158
    // Deterministic height so first-ever right-click has exact height BEFORE Repeater layout
    readonly property int calcMainH: {
        const items = menuItems || []
        let seps = 0
        for (let i = 0; i < items.length; ++i)
            if (items[i].sep) seps += 1
        const n = items.length
        return 16 + n * 29 + Math.max(0, n - 1) * 3 + seps * 4
    }
    readonly property int calcSubH: {
        const items = newSubItems || []
        let seps = 0
        for (let i = 0; i < items.length; ++i)
            if (items[i].sep) seps += 1
        const n = items.length
        return 16 + n * 29 + Math.max(0, n - 1) * 2 + seps * 3
    }
    readonly property int mainH: Math.max(calcMainH, m3MenuCol.implicitHeight + 16)
    readonly property int subH: Math.max(calcSubH, m3SubCol.implicitHeight + 16)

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
        subPanelY = Math.max(minY + 8, Math.min(maxY - subH - 8, mainY + newRowY - 6))
    }

    function refreshSubY() {
        subPanelY = Math.max(minY + 8, Math.min(maxY - subH - 8, targetY + newRowY - 6))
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
            m3DeskMenuRoot.capH = m3DeskMenuRoot.mainH
            m3DeskMenuRoot.glassGen = SystemControl.captureGlassRegion(
                m3DeskMenuRoot.targetX, m3DeskMenuRoot.targetY,
                m3DeskMenuRoot.cardW, m3DeskMenuRoot.mainH, 18, true)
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

    function ctxIconUrl(iconName) {
        if (!m3Root || m3Root.presetDirUrl === "")
            return ""
        if (iconName === "eye")
            return m3Root.presetDirUrl + "assets/ctx-icons/" + (m3DeskMenuRoot.iconsVis ? "eye-on.png" : "eye-off.png")
        return m3Root.presetDirUrl + "assets/ctx-icons/" + iconName + ".png"
    }

    readonly property var newSubItems: [
        { id: "newFolder", icon: "new-folder",    sym: "folder",        fb: "📁", label: m3Root.tr("Folder",        "Thư mục"),          sep: false },
        { id: "newLink",   icon: "",              sym: "open_in_new",   fb: "↗",  label: m3Root.tr("Shortcut",      "Lối tắt"),          sep: true  },
        { id: "newText",   icon: "",              sym: "sticky_note_2", fb: "📄", label: m3Root.tr("Text Document", "Tài liệu văn bản"), sep: false }
    ]

    readonly property var menuItems: {
        const items = [
            { id: "showIcons",   icon: "eye",              label: m3Root.tr("Desktop icons",      "Hiện biểu tượng nền"), sub: m3DeskMenuRoot.iconsVis ? m3Root.tr("ON", "BẬT") : m3Root.tr("OFF", "TẮT"), pillKind: m3DeskMenuRoot.iconsVis ? "on" : "off", sep: false },
            { id: "refresh",     icon: "refresh",          label: m3Root.tr("Refresh",            "Làm mới màn hình"),    sub: "F5",        pillKind: "key",      sep: false },
            { id: "reduceMem",   icon: "clean-ram",        label: m3Root.tr("Clean RAM",          "Dọn RAM"),             sub: m3Root.tr("Deep", "Sâu"), pillKind: "deep",     sep: true  },
            { id: "terminal",    icon: "terminal",         label: m3Root.tr("Open Terminal",      "Mở Terminal"),         sub: "",          pillKind: "",         sep: false },
            { id: "newMenu",     icon: "new-folder",       label: m3Root.tr("New",                "Tạo mới"),             sub: "›",         pillKind: "arrow",    sep: true  },
            { id: "editWidgets", icon: "edit-widget",      label: m3Root.widgetEditMode ? m3Root.tr("Done Editing", "Xong chỉnh Widget") : m3Root.tr("Edit Widgets", "Chỉnh sửa Widget"), sub: "", pillKind: "", sep: false },
            { id: "wallpaper",   icon: "wallpaper",        label: m3Root.tr("Change Wallpaper",   "Đổi hình nền"),        sub: "",          pillKind: "",         sep: false },
            { id: "display",     icon: "display-settings", label: m3Root.tr("Display Settings",   "Cài đặt hiển thị"),    sub: "",          pillKind: "",         sep: (SystemControl.gpuControlPanelLabel === "") }
        ]
        const gpuLbl = SystemControl.gpuControlPanelLabel || ""
        if (gpuLbl !== "") {
            const gl = gpuLbl.toLowerCase()
            const gpuIc = gl.indexOf("amd") >= 0 ? "gpu-amd" : (gl.indexOf("intel") >= 0 ? "gpu-intel" : "gpu-nvidia")
            items.push({ id: "gpuPanel", icon: gpuIc, label: gpuLbl, sub: "", pillKind: "", sep: true })
        }
        items.push({ id: "winMenu", icon: "more-options", label: m3Root.tr("More options", "Tùy chọn khác"), sub: "Shift+RMB", pillKind: "shiftKey", sep: false })
        return items
    }

    function runAction(actionId) {
        if (actionId === "newMenu") {
            m3NewCloseTimer.stop()
            refreshSubY()
            if (!newSubOpen) {
                subGlassGen = SystemControl.captureGlassRegion(
                    subPanelX, subPanelY, subW, subH, 16, true)
            }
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
        onHeightChanged: {
            if (visible) {
                syncGeo()
                if (m3DeskMenuRoot.menuOpen && Math.abs(height - m3DeskMenuRoot.capH) > 2) {
                    m3DeskMenuRoot.capH = height
                    m3DeskMenuRoot.glassGen = SystemControl.captureGlassRegion(
                        m3DeskMenuRoot.targetX, m3DeskMenuRoot.targetY,
                        m3DeskMenuRoot.cardW, height, 18, true)
                }
            }
        }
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
            x: 0
            y: 0
            width: m3DeskMenuRoot.cardW
            height: m3DeskMenuRoot.mainH
            radius: 18
            color: m3DeskMenuRoot.glassGen > 0 ? "transparent" : Qt.rgba(14/255, 18/255, 28/255, 0.88)
            border.width: 0
            opacity: m3DeskMenuRoot.popK
            clip: true

            Image {
                anchors.fill: parent
                visible: m3DeskMenuRoot.glassGen > 0
                cache: false
                asynchronous: false
                fillMode: Image.PreserveAspectCrop
                source: m3DeskMenuRoot.glassGen > 0 ? ("image://deskglass/region/" + m3DeskMenuRoot.glassGen) : ""
            }
            Rectangle {
                z: 10
                anchors.fill: parent
                radius: 18
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.24)
            }

            Keys.onEscapePressed: m3DeskMenuRoot.closeMenu()

            Column {
                id: m3MenuCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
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
                                m3DeskMenuRoot.newRowY = m3RowWrap.y + 8
                        }
                        Component.onCompleted: {
                            if (modelData.id === "newMenu")
                                m3DeskMenuRoot.newRowY = m3RowWrap.y + 8
                        }

                        Rectangle {
                            id: m3RowRect
                            readonly property bool rowActive: m3ItemMa.containsMouse || (modelData.id === "newMenu" && m3DeskMenuRoot.newSubOpen)
                            width: parent.width
                            height: 29
                            radius: 10
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop {
                                    position: 0.0
                                    color: m3RowRect.rowActive ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
                                }
                                GradientStop {
                                    position: 1.0
                                    color: m3RowRect.rowActive ? Qt.rgba(1, 1, 1, 0.08) : "transparent"
                                }
                            }
                            border.width: rowActive ? 1 : 0
                            border.color: Qt.rgba(1, 1, 1, 0.34)

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8

                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 17
                                    height: 17
                                    sourceSize.width: 48
                                    sourceSize.height: 48
                                    smooth: true
                                    mipmap: true
                                    source: m3DeskMenuRoot.ctxIconUrl(modelData.icon)
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(60, parent.width - 30 - (m3PillBadge.visible ? m3PillBadge.width + 8 : (m3ArrowImg.visible ? 18 : 0)))
                                    elide: Text.ElideRight
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: m3RowRect.rowActive ? Font.DemiBold : Font.Medium
                                    color: "#F8FAFC"
                                }
                                Image {
                                    id: m3ArrowImg
                                    visible: modelData.pillKind === "arrow"
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 13
                                    height: 13
                                    sourceSize.width: 28
                                    sourceSize.height: 28
                                    smooth: true
                                    opacity: 0.75
                                    source: m3DeskMenuRoot.ctxIconUrl("chevron-right")
                                }
                                Rectangle {
                                    id: m3PillBadge
                                    visible: modelData.sub !== "" && modelData.pillKind !== "arrow"
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: m3BadgeRow.implicitWidth + 14
                                    height: 20
                                    radius: (modelData.pillKind === "key" || modelData.pillKind === "shiftKey") ? 6 : 10
                                    color: {
                                        if (modelData.pillKind === "deep")
                                            return Qt.rgba(46/255, 160/255, 118/255, 0.38)
                                        if (modelData.pillKind === "on")
                                            return Qt.rgba(52/255, 211/255, 153/255, 0.26)
                                        return Qt.rgba(1, 1, 1, 0.09)
                                    }
                                    border.width: 1
                                    border.color: {
                                        if (modelData.pillKind === "deep")
                                            return Qt.rgba(110/255, 231/255, 183/255, 0.48)
                                        return Qt.rgba(1, 1, 1, 0.22)
                                    }
                                    Row {
                                        id: m3BadgeRow
                                        anchors.centerIn: parent
                                        spacing: 4
                                        Rectangle {
                                            visible: modelData.pillKind === "on" || modelData.pillKind === "off"
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: 5
                                            height: 5
                                            radius: 3
                                            color: modelData.pillKind === "on" ? "#34D399" : Qt.rgba(1, 1, 1, 0.50)
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: modelData.sub
                                            font.family: (modelData.pillKind === "key" || modelData.pillKind === "shiftKey") ? "Consolas" : "Segoe UI"
                                            font.pixelSize: 10
                                            font.weight: Font.DemiBold
                                            color: modelData.pillKind === "deep"
                                                ? "#D1FAE5"
                                                : Qt.rgba(1, 1, 1, 0.86)
                                        }
                                    }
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
                                        m3DeskMenuRoot.newRowY = m3RowWrap.y + 8
                                        m3DeskMenuRoot.refreshSubY()
                                        if (!m3DeskMenuRoot.newSubOpen) {
                                            m3DeskMenuRoot.subGlassGen = SystemControl.captureGlassRegion(
                                                m3DeskMenuRoot.subPanelX, m3DeskMenuRoot.subPanelY,
                                                m3DeskMenuRoot.subW, m3DeskMenuRoot.subH, 16, true)
                                        }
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
                            width: parent.width - 14
                            anchors.horizontalCenter: parent.horizontalCenter
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.14)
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
        height: m3DeskMenuRoot.subH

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
            height: m3DeskMenuRoot.subH
            radius: 16
            color: m3DeskMenuRoot.subGlassGen > 0 ? "transparent" : Qt.rgba(14/255, 18/255, 28/255, 0.88)
            border.width: 0
            opacity: m3DeskMenuRoot.popK

            Image {
                anchors.fill: parent
                visible: m3DeskMenuRoot.subGlassGen > 0
                cache: false
                asynchronous: false
                fillMode: Image.PreserveAspectCrop
                source: m3DeskMenuRoot.subGlassGen > 0 ? ("image://deskglass/region/" + m3DeskMenuRoot.subGlassGen) : ""
            }
            Rectangle {
                z: 10
                anchors.fill: parent
                radius: 16
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.24)
            }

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
                        id: m3SubRowWrap
                        required property var modelData
                        width: m3SubCol.width
                        spacing: 2

                        Rectangle {
                            width: parent.width
                            height: 29
                            radius: 10
                            color: subMa.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : "transparent"
                            border.width: subMa.containsMouse ? 1 : 0
                            border.color: Qt.rgba(1, 1, 1, 0.28)

                            Row {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 8
                                Image {
                                    visible: modelData.icon !== ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 17
                                    height: 17
                                    sourceSize.width: 36
                                    sourceSize.height: 36
                                    smooth: true
                                    source: modelData.icon !== "" ? m3DeskMenuRoot.ctxIconUrl(modelData.icon) : ""
                                }
                                Text {
                                    visible: modelData.icon === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 17
                                    horizontalAlignment: Text.AlignHCenter
                                    font.family: m3Root.iconFontName
                                    font.pixelSize: 15
                                    text: m3Root.hasSymbols ? modelData.sym : modelData.fb
                                    color: "#E2E8F0"
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    font.family: "Segoe UI"
                                    font.pixelSize: 12
                                    font.weight: subMa.containsMouse ? Font.DemiBold : Font.Medium
                                    color: "#F8FAFC"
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
                            color: Qt.rgba(1, 1, 1, 0.14)
                        }
                    }
                }
            }
        }
    }
}
