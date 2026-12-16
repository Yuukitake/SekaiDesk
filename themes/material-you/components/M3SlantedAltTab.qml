import QtQuick
import QtQuick.Effects
import Quickshell
import SekaiDesk

PanelWindow {
    id: m3AltTabWin

    required property var m3Root

    property bool switcherOpen: false
    property bool animateBlades: false
    property var windowsList: []
    property int selectedIndex: 0
    property int previewReadyIdx: -1
    property int captureNonce: 1
    property double openedAt: 0

    readonly property real skewFactor: 0.18
    readonly property int sw: (m3Root && m3Root.sw > 0) ? m3Root.sw : 1920
    readonly property int sh: (m3Root && m3Root.sh > 0) ? m3Root.sh : 1080
    readonly property int bladeH: Math.min(284, Math.max(212, Math.round(sh * 0.26)))
    readonly property int slantPad: Math.ceil(skewFactor * bladeH)
    readonly property int collapsedStripW: 66
    readonly property int expandedStripW: Math.min(436, Math.max(330, Math.round(sw * 0.24)))
    readonly property int collapsedW: collapsedStripW + slantPad
    readonly property int expandedW: expandedStripW + slantPad
    readonly property int bladeGap: 8

    readonly property int totalRowW: {
        const n = windowsList.length
        if (n <= 0)
            return 420
        return slantPad + expandedStripW + Math.max(0, n - 1) * (collapsedStripW + bladeGap)
    }
    readonly property int cardW: Math.min(sw - 48, Math.max(480, totalRowW + 44))
    readonly property int cardH: bladeH + 106
    readonly property int panelX: Math.round((sw - cardW) * 0.5)
    readonly property int panelY: Math.round((sh - cardH) * 0.46)

    noActivate: true
    visible: switcherOpen && !m3Root.fullscreenActive && windowsList.length > 0
    clickThrough: false
    blurBehind: false
    color: "transparent"

    x: panelX
    y: panelY
    width: cardW
    height: cardH

    Timer {
        id: m3PreviewDebounceTimer
        interval: 20
        repeat: false
        onTriggered: {
            if (m3AltTabWin.switcherOpen)
                m3AltTabWin.previewReadyIdx = m3AltTabWin.selectedIndex
        }
    }

    Timer {
        interval: 40
        repeat: true
        running: m3AltTabWin.visible
        onTriggered: {
            if ((Date.now() - m3AltTabWin.openedAt) > 160 && m3AltTabWin.isPointerOutsideAndPressed())
                m3AltTabWin.cancelSwitcher()
        }
    }

    function syncGeo() {
        setPanelGeometry(panelX, panelY, cardW, cardH)
    }

    function ensureSelectedVisible() {
        const n = windowsList.length
        if (n <= 0)
            return
        const viewW = m3BladeFlick.width
        if (totalRowW <= viewW) {
            m3BladeFlick.contentX = 0
            return
        }
        const leftX = selectedIndex * (collapsedStripW + bladeGap)
        const rightX = leftX + expandedW
        const pad = 24
        let nextX = m3BladeFlick.contentX
        if (leftX - pad < nextX)
            nextX = Math.max(0, leftX - pad)
        else if (rightX + pad > nextX + viewW)
            nextX = Math.min(m3BladeFlick.contentWidth - viewW, rightX + pad - viewW)
        m3BladeFlick.contentX = Math.max(0, Math.min(Math.max(0, m3BladeFlick.contentWidth - viewW), nextX))
    }

    function commitSelection() {
        const list = windowsList
        const idx = selectedIndex
        m3PreviewDebounceTimer.stop()
        previewReadyIdx = -1
        switcherOpen = false
        windowsList = []
        SystemControl.notifyAltTabClosed()
        if (idx >= 0 && idx < list.length) {
            const targetHwnd = list[idx].hwnd
            if (targetHwnd)
                Qt.callLater(() => WindowTracker.activateHwnd(targetHwnd))
        }
    }

    function cancelSwitcher() {
        m3PreviewDebounceTimer.stop()
        previewReadyIdx = -1
        if (!switcherOpen)
            return
        switcherOpen = false
        windowsList = []
        SystemControl.notifyAltTabClosed()
    }

    function closeWindowAt(idx) {
        if (idx < 0 || idx >= windowsList.length)
            return
        const item = windowsList[idx]
        if (item && item.hwnd)
            WindowTracker.closeHwnd(item.hwnd)
        const nextList = windowsList.slice(0)
        nextList.splice(idx, 1)
        if (nextList.length === 0) {
            cancelSwitcher()
            return
        }
        m3PreviewDebounceTimer.stop()
        windowsList = nextList
        const nextIdx = Math.min(idx, nextList.length - 1)
        selectedIndex = nextIdx
        previewReadyIdx = nextIdx
        Qt.callLater(ensureSelectedVisible)
    }

    Connections {
        target: m3Root
        function onFullscreenActiveChanged() {
            if (m3Root.fullscreenActive && m3AltTabWin.switcherOpen)
                m3AltTabWin.cancelSwitcher()
        }
    }
    onSelectedIndexChanged: {
        if (switcherOpen && animateBlades) {
            previewReadyIdx = -1
            m3PreviewDebounceTimer.restart()
        }
        Qt.callLater(ensureSelectedVisible)
    }
    onCardWChanged: if (visible) syncGeo()
    onCardHChanged: if (visible) syncGeo()
    onVisibleChanged: {
        if (visible) {
            openedAt = Date.now()
            syncGeo()
            showTopmostNoActivate()
            if (previewReadyIdx < 0)
                previewReadyIdx = selectedIndex
            Qt.callLater(() => {
                ensureSelectedVisible()
                m3AltTabWin.animateBlades = true
            })
        } else {
            animateBlades = false
        }
    }
    onWindowDeactivated: {
        if (switcherOpen && (Date.now() - openedAt) > 160)
            cancelSwitcher()
    }

    Connections {
        target: SystemControl
        function onAltTabStepRequested(delta) {
            if (m3Root.fullscreenActive) {
                SystemControl.notifyAltTabClosed()
                return
            }
            if (!m3AltTabWin.switcherOpen) {
                const list = WindowTracker.altTabWindows(14) || []
                if (list.length === 0) {
                    SystemControl.notifyAltTabClosed()
                    return
                }
                m3Root.closeAllPopups()
                m3AltTabWin.animateBlades = false
                m3AltTabWin.captureNonce += 1
                m3AltTabWin.windowsList = list
                m3AltTabWin.selectedIndex = (list.length > 1)
                    ? ((delta < 0) ? (list.length - 1) : 1)
                    : 0
                m3AltTabWin.previewReadyIdx = m3AltTabWin.selectedIndex
                m3AltTabWin.switcherOpen = true
            } else {
                const n = m3AltTabWin.windowsList.length
                if (n <= 0)
                    return
                m3AltTabWin.selectedIndex = (m3AltTabWin.selectedIndex + delta + n) % n
            }
        }
        function onAltTabCommitRequested() {
            if (m3AltTabWin.switcherOpen)
                m3AltTabWin.commitSelection()
        }
        function onAltTabCancelRequested() {
            m3AltTabWin.cancelSwitcher()
        }
        function onAltTabCloseSelectedRequested() {
            if (m3AltTabWin.switcherOpen)
                m3AltTabWin.closeWindowAt(m3AltTabWin.selectedIndex)
        }
    }

    Rectangle {
        id: m3Card
        anchors.fill: parent
        radius: 26
        color: Qt.rgba(m3Root.colLayer1.r, m3Root.colLayer1.g, m3Root.colLayer1.b, 0.96)
        border.width: 1
        border.color: m3Root.colLayer0Border

        Item {
            id: m3KeyCatcher
            focus: true
            Keys.onEscapePressed: m3AltTabWin.cancelSwitcher()
            Keys.onReturnPressed: m3AltTabWin.commitSelection()
        }

        // Header Row
        Item {
            id: m3Hdr
            anchors.top: parent.top
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.right: parent.right
            anchors.rightMargin: 20
            height: 26

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    height: 22
                    width: hdrPillRow.implicitWidth + 16
                    radius: 11
                    color: m3Root.colPrimaryContainer
                    Row {
                        id: hdrPillRow
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName
                            font.pixelSize: 13
                            text: m3Root.hasSymbols ? "widgets" : "❖"
                            color: m3Root.colPrimary
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Chuyển cửa sổ"
                            font.family: "Segoe UI"
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: m3Root.colOnPrimaryContainer
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (m3AltTabWin.selectedIndex + 1) + " / " + m3AltTabWin.windowsList.length
                    font.family: "Segoe UI"
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: m3Root.colOnLayer1
                    opacity: 0.78
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: "Tab · Mũi tên · Esc"
                font.family: "Segoe UI"
                font.pixelSize: 10
                font.weight: Font.Medium
                color: m3Root.colOnLayer1
                opacity: 0.65
            }
        }

        // Slanted Diagonal Blade Carousel
        Flickable {
            id: m3BladeFlick
            anchors.top: m3Hdr.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            height: m3AltTabWin.bladeH + 16
            contentWidth: Math.max(width, m3BladeRow.implicitWidth)
            contentHeight: height
            clip: true
            interactive: m3BladeRow.implicitWidth > width
            boundsBehavior: Flickable.StopAtBounds

            Behavior on contentX {
                enabled: m3AltTabWin.animateBlades
                NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
            }

            Row {
                id: m3BladeRow
                x: Math.max(0, Math.round((m3BladeFlick.width - implicitWidth) * 0.5))
                y: 8
                spacing: -m3AltTabWin.slantPad + m3AltTabWin.bladeGap

                Repeater {
                    model: m3AltTabWin.windowsList
                    delegate: Item {
                        id: m3BladeSlot
                        required property var modelData
                        required property int index

                        readonly property bool isSel: index === m3AltTabWin.selectedIndex
                        readonly property bool hasLiveDwm: isSel && m3DwmThumb.active && m3DwmThumb.sourceSize.width > 4
                        readonly property real cardLean: m3AltTabWin.skewFactor * m3BladeSlot.height
                        width: isSel ? m3AltTabWin.expandedW : m3AltTabWin.collapsedW
                        height: m3AltTabWin.bladeH
                        y: isSel ? -5 : 0
                        z: isSel ? 10 : 1

                        Behavior on width {
                            enabled: false
                            NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
                        }
                        Behavior on y {
                            enabled: false
                            NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
                        }

                        // Exact rounded slanted mask rendered into m3BladeSlot space (only active for selected card)
                        Item {
                            id: m3BladeMask
                            anchors.fill: parent
                            visible: false
                            layer.enabled: m3BladeSlot.isSel
                            layer.smooth: true

                            Rectangle {
                                x: m3BladeSlot.cardLean * 0.5
                                y: 0
                                width: Math.max(10, m3BladeSlot.width - m3BladeSlot.cardLean)
                                height: m3BladeSlot.height
                                radius: 14
                                color: "#FFFFFF"
                                antialiasing: true
                                transform: Matrix4x4 {
                                    matrix: Qt.matrix4x4(
                                        1, -m3AltTabWin.skewFactor, 0, m3BladeSlot.cardLean * 0.5,
                                        0, 1, 0, 0,
                                        0, 0, 1, 0,
                                        0, 0, 0, 1)
                                }
                            }
                        }

                        // Rounded slanted card fill (zero sharp corners on both collapsed & expanded blades)
                        Rectangle {
                            x: m3BladeSlot.cardLean * 0.5
                            y: 0
                            width: Math.max(10, m3BladeSlot.width - m3BladeSlot.cardLean)
                            height: m3BladeSlot.height
                            radius: 14
                            color: m3BladeSlot.isSel ? m3Root.colLayer2 : m3Root.colLayer0
                            antialiasing: true
                            transform: Matrix4x4 {
                                matrix: Qt.matrix4x4(
                                    1, -m3AltTabWin.skewFactor, 0, m3BladeSlot.cardLean * 0.5,
                                    0, 1, 0, 0,
                                    0, 0, 1, 0,
                                    0, 0, 0, 1)
                            }
                        }

                        // Upright inner layer (masked seamlessly to rounded slanted blade when expanded)
                        Item {
                            id: m3UprightCanvas
                            anchors.fill: parent
                            layer.enabled: m3BladeSlot.isSel
                            layer.smooth: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: m3BladeMask
                            }

                            // Fallback snapshot ONLY after DWM explicitly fails/unavailable
                            Image {
                                id: m3WinSnapImg
                                anchors.fill: parent
                                asynchronous: true
                                cache: false
                                smooth: true
                                fillMode: Image.PreserveAspectCrop
                                source: (m3BladeSlot.isSel && m3DwmThumb.active && m3DwmThumb.thumbUnavailable && !m3BladeSlot.hasLiveDwm && modelData.hwnd)
                                    ? ("image://winpreview/" + modelData.hwnd + "/" + m3AltTabWin.captureNonce)
                                    : ""
                                visible: m3BladeSlot.isSel && m3DwmThumb.thumbUnavailable && !m3BladeSlot.hasLiveDwm && status === Image.Ready && sourceSize.width > 4
                            }

                            Image {
                                visible: !m3WinSnapImg.visible && !m3BladeSlot.hasLiveDwm
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: m3BladeSlot.isSel ? -18 : -8
                                width: m3BladeSlot.isSel ? 64 : 34
                                height: m3BladeSlot.isSel ? 64 : 34
                                sourceSize.width: 72
                                sourceSize.height: 72
                                asynchronous: true
                                smooth: true
                                source: modelData.exePath ? ("image://winicon/exe/" + encodeURIComponent(modelData.exePath)) : ""
                            }

                            // Subtle framed inset behind DWM live thumbnail
                            Rectangle {
                                visible: m3BladeSlot.hasLiveDwm
                                x: m3DwmSafeViewport.x - 2
                                y: m3DwmSafeViewport.y - 2
                                width: m3DwmSafeViewport.width + 4
                                height: m3DwmSafeViewport.height + 4
                                radius: 10
                                color: Qt.rgba(m3Root.colLayer0.r, m3Root.colLayer0.g, m3Root.colLayer0.b, 0.55)
                                border.width: 1
                                border.color: m3Root.colLayer0Border
                            }

                            // Tonal bottom scrim (expanded blade only)
                            Rectangle {
                                visible: m3BladeSlot.isSel
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 82
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 0.45; color: Qt.rgba(m3Root.colLayer0.r, m3Root.colLayer0.g, m3Root.colLayer0.b, 0.80) }
                                    GradientStop { position: 1.0; color: Qt.rgba(m3Root.colLayer0.r, m3Root.colLayer0.g, m3Root.colLayer0.b, 0.96) }
                                }
                            }

                            // Collapsed blade index pill
                            Rectangle {
                                visible: !m3BladeSlot.isSel
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.horizontalCenterOffset: -Math.round(m3AltTabWin.skewFactor * (m3AltTabWin.bladeH * 0.5 - 24))
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 14
                                width: 24
                                height: 20
                                radius: 10
                                color: m3Root.colLayer2
                                border.width: 1
                                border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent
                                    text: String(m3BladeSlot.index + 1)
                                    font.family: "Segoe UI"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: m3Root.colOnLayer1
                                }
                            }

                            // Expanded footer
                            Row {
                                visible: m3BladeSlot.isSel
                                anchors.left: parent.left
                                anchors.leftMargin: Math.round(m3AltTabWin.slantPad * 0.45) + 12
                                anchors.right: parent.right
                                anchors.rightMargin: Math.round(m3AltTabWin.slantPad * 0.75) + 12
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 12
                                spacing: 10

                                Rectangle {
                                    width: 40
                                    height: 40
                                    radius: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: m3Root.colPrimaryContainer
                                    Image {
                                        anchors.centerIn: parent
                                        width: 24
                                        height: 24
                                        sourceSize.width: 48
                                        sourceSize.height: 48
                                        asynchronous: true
                                        smooth: true
                                        source: modelData.exePath ? ("image://winicon/exe/" + encodeURIComponent(modelData.exePath)) : ""
                                    }
                                }

                                Column {
                                    width: Math.max(80, parent.width - 52)
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2

                                    Row {
                                        width: parent.width
                                        spacing: 6
                                        Text {
                                            width: Math.max(40, parent.width - (m3StatusTag.visible ? m3StatusTag.width + 6 : 0))
                                            elide: Text.ElideRight
                                            text: modelData.appName || "Ứng dụng"
                                            font.family: "Segoe UI"
                                            font.pixelSize: 14
                                            font.weight: Font.Bold
                                            color: m3Root.colOnLayer0
                                        }
                                        Rectangle {
                                            id: m3StatusTag
                                            visible: !!modelData.active || !!modelData.minimized
                                            width: m3StLbl.implicitWidth + 12
                                            height: 18
                                            radius: 9
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: modelData.active ? m3Root.colPrimary : m3Root.colSurfaceVariant
                                            Text {
                                                id: m3StLbl
                                                anchors.centerIn: parent
                                                text: modelData.active ? "Đang mở" : "Thu nhỏ"
                                                font.family: "Segoe UI"
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                                color: modelData.active ? m3Root.colOnPrimary : m3Root.colOnLayer1
                                            }
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: modelData.title || ""
                                        font.family: "Segoe UI"
                                        font.pixelSize: 11
                                        color: m3Root.colOnLayer1
                                        opacity: 0.85
                                    }
                                }
                            }
                        }

                        // Axis-aligned DWM live thumbnail strictly inscribed inside the slanted upper zone
                        Item {
                            id: m3DwmSafeViewport
                            readonly property int safeTop: 12
                            readonly property int safeBottom: Math.max(safeTop + 60, m3BladeSlot.height - 74)
                            readonly property int safeLeft: Math.round(m3AltTabWin.slantPad - m3AltTabWin.skewFactor * safeTop) + 10
                            readonly property int safeRight: Math.round(m3BladeSlot.width - m3AltTabWin.skewFactor * safeBottom) - 10
                            visible: m3BladeSlot.isSel && m3AltTabWin.switcherOpen && m3AltTabWin.visible && width >= 40 && height >= 40
                            x: safeLeft
                            y: safeTop
                            width: Math.max(0, safeRight - safeLeft)
                            height: Math.max(0, safeBottom - safeTop)
                            z: 5

                            DwmThumbnail {
                                id: m3DwmThumb
                                anchors.fill: parent
                                sourceHwnd: m3BladeSlot.isSel ? (modelData.hwnd || 0) : 0
                                active: m3BladeSlot.isSel
                                    && m3AltTabWin.switcherOpen
                                    && m3AltTabWin.visible
                                    && m3AltTabWin.previewReadyIdx === m3BladeSlot.index
                            }
                        }

                        // Anti-aliased slanted border frame + slanted hitbox (matches bladeBg & mask 1:1)
                        Rectangle {
                            z: 12
                            x: m3BladeSlot.cardLean * 0.5
                            y: 0
                            width: Math.max(10, m3BladeSlot.width - m3BladeSlot.cardLean)
                            height: m3BladeSlot.height
                            radius: 14
                            color: "transparent"
                            border.width: m3BladeSlot.isSel ? 2.5 : 1
                            border.color: m3BladeSlot.isSel
                                ? m3Root.colPrimary
                                : (m3BladeMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer0Border)
                            antialiasing: true
                            transform: Matrix4x4 {
                                matrix: Qt.matrix4x4(
                                    1, -m3AltTabWin.skewFactor, 0, m3BladeSlot.cardLean * 0.5,
                                    0, 1, 0, 0,
                                    0, 0, 1, 0,
                                    0, 0, 0, 1)
                            }

                            MouseArea {
                                id: m3BladeMa
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (mouse.button === Qt.MiddleButton) {
                                        m3AltTabWin.closeWindowAt(m3BladeSlot.index)
                                    } else {
                                        m3AltTabWin.selectedIndex = m3BladeSlot.index
                                        m3AltTabWin.commitSelection()
                                    }
                                }
                            }
                        }

                        // Native-style top-right close button ("x") outside DWM thumbnail rect
                        Rectangle {
                            id: m3CloseAppBtn
                            visible: m3BladeSlot.isSel
                            z: 30
                            x: Math.max(m3BladeSlot.cardLean + 6, m3BladeSlot.width - Math.round(m3AltTabWin.skewFactor * 34) - 32)
                            y: 10
                            width: 24
                            height: 24
                            radius: 12
                            color: m3CloseAppMa.containsMouse ? "#EF4444" : Qt.rgba(m3Root.colLayer0.r, m3Root.colLayer0.g, m3Root.colLayer0.b, 0.86)
                            border.width: 1
                            border.color: m3CloseAppMa.containsMouse ? "#EF4444" : m3Root.colLayer0Border

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                font.family: "Segoe UI"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                color: m3CloseAppMa.containsMouse ? "#FFFFFF" : m3Root.colOnLayer0
                            }

                            MouseArea {
                                id: m3CloseAppMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: m3AltTabWin.closeWindowAt(m3BladeSlot.index)
                            }
                        }
                    }
                }
            }
        }

        // Bottom active caption
        Text {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            anchors.left: parent.left
            anchors.leftMargin: 22
            anchors.right: parent.right
            anchors.rightMargin: 22
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            text: {
                const it = m3AltTabWin.windowsList[m3AltTabWin.selectedIndex]
                return it ? ((it.appName || "Ứng dụng") + " — " + (it.title || "")) : ""
            }
            font.family: "Segoe UI"
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: m3Root.colOnLayer0
        }
    }
}
