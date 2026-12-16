import QtQuick
import QtQuick.Effects
import Quickshell
import SekaiDesk

PanelWindow {
    id: altTabWin

    required property var themeHub
    required property bool fullscreenActive
    property bool suppressedByPreset: false

    property bool switcherOpen: false
    property bool animateBlades: false
    property var windowsList: []
    property int selectedIndex: 0
    property int previewReadyIdx: -1
    property int captureNonce: 1
    property double openedAt: 0

    readonly property real skewFactor: 0.18
    readonly property int sw: (themeHub && themeHub.screenW > 0) ? themeHub.screenW : 1920
    readonly property int sh: (themeHub && themeHub.screenH > 0) ? themeHub.screenH : 1080
    readonly property int bladeH: Math.min(280, Math.max(210, Math.round(sh * 0.25)))
    readonly property int slantPad: Math.ceil(skewFactor * bladeH)
    readonly property int collapsedStripW: 66
    readonly property int expandedStripW: Math.min(430, Math.max(330, Math.round(sw * 0.24)))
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
    visible: switcherOpen && !fullscreenActive && windowsList.length > 0
    clickThrough: false
    blurBehind: false
    color: "transparent"

    x: panelX
    y: panelY
    width: cardW
    height: cardH

    Timer {
        id: previewDebounceTimer
        interval: 20
        repeat: false
        onTriggered: {
            if (altTabWin.switcherOpen)
                altTabWin.previewReadyIdx = altTabWin.selectedIndex
        }
    }

    Timer {
        interval: 40
        repeat: true
        running: altTabWin.visible
        onTriggered: {
            if ((Date.now() - altTabWin.openedAt) > 160 && altTabWin.isPointerOutsideAndPressed())
                altTabWin.cancelSwitcher()
        }
    }

    function syncGeo() {
        setPanelGeometry(panelX, panelY, cardW, cardH)
    }

    function ensureSelectedVisible() {
        const n = windowsList.length
        if (n <= 0)
            return
        const viewW = bladeFlick.width
        if (totalRowW <= viewW) {
            bladeFlick.contentX = 0
            return
        }
        const leftX = selectedIndex * (collapsedStripW + bladeGap)
        const rightX = leftX + expandedW
        const pad = 24
        let nextX = bladeFlick.contentX
        if (leftX - pad < nextX)
            nextX = Math.max(0, leftX - pad)
        else if (rightX + pad > nextX + viewW)
            nextX = Math.min(bladeFlick.contentWidth - viewW, rightX + pad - viewW)
        bladeFlick.contentX = Math.max(0, Math.min(Math.max(0, bladeFlick.contentWidth - viewW), nextX))
    }

    function commitSelection() {
        const list = windowsList
        const idx = selectedIndex
        previewDebounceTimer.stop()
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
        previewDebounceTimer.stop()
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
        previewDebounceTimer.stop()
        windowsList = nextList
        const nextIdx = Math.min(idx, nextList.length - 1)
        selectedIndex = nextIdx
        previewReadyIdx = nextIdx
        Qt.callLater(ensureSelectedVisible)
    }

    onFullscreenActiveChanged: {
        if (fullscreenActive && switcherOpen)
            cancelSwitcher()
    }
    onSuppressedByPresetChanged: {
        if (suppressedByPreset && switcherOpen) {
            previewDebounceTimer.stop()
            previewReadyIdx = -1
            switcherOpen = false
            windowsList = []
        }
    }
    onSelectedIndexChanged: {
        if (switcherOpen && animateBlades) {
            previewReadyIdx = -1
            previewDebounceTimer.restart()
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
                altTabWin.animateBlades = true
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
            if (altTabWin.suppressedByPreset)
                return
            if (altTabWin.fullscreenActive) {
                SystemControl.notifyAltTabClosed()
                return
            }
            if (!altTabWin.switcherOpen) {
                const list = WindowTracker.altTabWindows(14) || []
                if (list.length === 0) {
                    SystemControl.notifyAltTabClosed()
                    return
                }
                altTabWin.animateBlades = false
                altTabWin.captureNonce += 1
                altTabWin.windowsList = list
                altTabWin.selectedIndex = (list.length > 1)
                    ? ((delta < 0) ? (list.length - 1) : 1)
                    : 0
                altTabWin.previewReadyIdx = altTabWin.selectedIndex
                altTabWin.switcherOpen = true
            } else {
                const n = altTabWin.windowsList.length
                if (n <= 0)
                    return
                altTabWin.selectedIndex = (altTabWin.selectedIndex + delta + n) % n
            }
        }
        function onAltTabCommitRequested() {
            if (!altTabWin.suppressedByPreset && altTabWin.switcherOpen)
                altTabWin.commitSelection()
        }
        function onAltTabCancelRequested() {
            if (!altTabWin.suppressedByPreset)
                altTabWin.cancelSwitcher()
        }
        function onAltTabCloseSelectedRequested() {
            if (!altTabWin.suppressedByPreset && altTabWin.switcherOpen)
                altTabWin.closeWindowAt(altTabWin.selectedIndex)
        }
    }

    // Hard offset comic shadow
    Rectangle {
        x: 6
        y: 6
        width: altTabWin.cardW - 8
        height: altTabWin.cardH - 8
        radius: 22
        color: "#1A1B2E"
    }

    Rectangle {
        id: containerCard
        x: 0
        y: 0
        width: altTabWin.cardW - 8
        height: altTabWin.cardH - 8
        radius: 22
        color: themeHub ? themeHub.phoneCardBg : "#FFFFFF"
        border.width: 2.5
        border.color: "#1A1B2E"

        Item {
            id: keyCatcher
            focus: true
            Keys.onEscapePressed: altTabWin.cancelSwitcher()
            Keys.onReturnPressed: altTabWin.commitSelection()
        }

        // Top Accent Header Bar
        Item {
            id: hdrBar
            anchors.top: parent.top
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            height: 26

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    width: tagTxt.implicitWidth + 16
                    height: 22
                    radius: 8
                    color: themeHub ? themeHub.accentA : "#04FEEE"
                    border.width: 2
                    border.color: "#1A1B2E"
                    Text {
                        id: tagTxt
                        anchors.centerIn: parent
                        text: themeHub ? themeHub.tr("SEKAI // SWITCHER", "SEKAI // CHUYỂN CỬA SỔ") : "SEKAI // SWITCHER"
                        font.family: "Consolas"
                        font.pixelSize: 11
                        font.weight: Font.Black
                        color: "#1A1B2E"
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (altTabWin.selectedIndex + 1) + " / " + altTabWin.windowsList.length
                    font.family: "Consolas"
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: themeHub ? themeHub.phoneMutedInk : "#64748B"
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: themeHub ? themeHub.tr("TAB · ARROWS · ESC", "TAB · MŨI TÊN · ESC") : "TAB · ARROWS · ESC"
                font.family: "Consolas"
                font.pixelSize: 11
                font.weight: Font.Bold
                color: themeHub ? themeHub.phoneMutedInk : "#64748B"
            }
        }

        // Slanted Diagonal Blade Carousel
        Flickable {
            id: bladeFlick
            anchors.top: hdrBar.bottom
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.leftMargin: 18
            anchors.right: parent.right
            anchors.rightMargin: 18
            height: altTabWin.bladeH + 16
            contentWidth: Math.max(width, bladeRow.implicitWidth)
            contentHeight: height
            clip: true
            interactive: bladeRow.implicitWidth > width
            boundsBehavior: Flickable.StopAtBounds

            Behavior on contentX {
                enabled: altTabWin.animateBlades
                NumberAnimation { duration: 65; easing.type: Easing.OutCubic }
            }

            Row {
                id: bladeRow
                x: Math.max(0, Math.round((bladeFlick.width - implicitWidth) * 0.5))
                y: 8
                spacing: -altTabWin.slantPad + altTabWin.bladeGap

                Repeater {
                    model: altTabWin.windowsList
                    delegate: Item {
                        id: bladeSlot
                        required property var modelData
                        required property int index

                        readonly property bool isSel: index === altTabWin.selectedIndex
                        readonly property bool hasLiveDwm: isSel && dwmThumb.active && dwmThumb.sourceSize.width > 4
                        readonly property real cardLean: altTabWin.skewFactor * bladeSlot.height
                        width: isSel ? altTabWin.expandedW : altTabWin.collapsedW
                        height: altTabWin.bladeH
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

                        // Exact rounded slanted mask rendered into bladeSlot space (only active for selected card)
                        Item {
                            id: bladeMask
                            anchors.fill: parent
                            visible: false
                            layer.enabled: bladeSlot.isSel
                            layer.smooth: true

                            Rectangle {
                                x: bladeSlot.cardLean * 0.5
                                y: 0
                                width: Math.max(10, bladeSlot.width - bladeSlot.cardLean)
                                height: bladeSlot.height
                                radius: 14
                                color: "#FFFFFF"
                                antialiasing: true
                                transform: Matrix4x4 {
                                    matrix: Qt.matrix4x4(
                                        1, -altTabWin.skewFactor, 0, bladeSlot.cardLean * 0.5,
                                        0, 1, 0, 0,
                                        0, 0, 1, 0,
                                        0, 0, 0, 1)
                                }
                            }
                        }

                        // Rounded slanted card fill (zero sharp corners on both collapsed & expanded blades)
                        Rectangle {
                            x: bladeSlot.cardLean * 0.5
                            y: 0
                            width: Math.max(10, bladeSlot.width - bladeSlot.cardLean)
                            height: bladeSlot.height
                            radius: 14
                            color: bladeSlot.isSel
                                ? (themeHub ? themeHub.bandDeep : "#1E2238")
                                : "#181B2C"
                            antialiasing: true
                            transform: Matrix4x4 {
                                matrix: Qt.matrix4x4(
                                    1, -altTabWin.skewFactor, 0, bladeSlot.cardLean * 0.5,
                                    0, 1, 0, 0,
                                    0, 0, 1, 0,
                                    0, 0, 0, 1)
                            }
                        }

                        // Upright inner layer (masked seamlessly to rounded slanted blade when expanded)
                        Item {
                            id: uprightCanvas
                            anchors.fill: parent
                            layer.enabled: bladeSlot.isSel
                            layer.smooth: true
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: bladeMask
                            }

                            // Fallback snapshot ONLY after DWM explicitly fails/unavailable
                            Image {
                                id: winSnapImg
                                anchors.fill: parent
                                asynchronous: true
                                cache: false
                                smooth: true
                                fillMode: Image.PreserveAspectCrop
                                source: (bladeSlot.isSel && dwmThumb.active && dwmThumb.thumbUnavailable && !bladeSlot.hasLiveDwm && modelData.hwnd)
                                    ? ("image://winpreview/" + modelData.hwnd + "/" + altTabWin.captureNonce)
                                    : ""
                                visible: bladeSlot.isSel && dwmThumb.thumbUnavailable && !bladeSlot.hasLiveDwm && status === Image.Ready && sourceSize.width > 4
                            }

                            // Crisp centered icon when collapsed or preview pending/minimized
                            Image {
                                visible: !winSnapImg.visible && !bladeSlot.hasLiveDwm
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: bladeSlot.isSel ? -18 : -8
                                width: bladeSlot.isSel ? 64 : 34
                                height: bladeSlot.isSel ? 64 : 34
                                sourceSize.width: 72
                                sourceSize.height: 72
                                asynchronous: true
                                smooth: true
                                source: modelData.exePath ? ("image://winicon/exe/" + encodeURIComponent(modelData.exePath)) : ""
                            }

                            // Subtle framed inset behind DWM live thumbnail
                            Rectangle {
                                visible: bladeSlot.hasLiveDwm
                                x: dwmSafeViewport.x - 2
                                y: dwmSafeViewport.y - 2
                                width: dwmSafeViewport.width + 4
                                height: dwmSafeViewport.height + 4
                                radius: 10
                                color: Qt.rgba(0.05, 0.06, 0.10, 0.55)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.14)
                            }

                            // Bottom info scrim (expanded blade only)
                            Rectangle {
                                visible: bladeSlot.isSel
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 82
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 0.45; color: Qt.rgba(0.06, 0.07, 0.12, 0.80) }
                                    GradientStop { position: 1.0; color: Qt.rgba(0.05, 0.06, 0.10, 0.96) }
                                }
                            }

                            // Collapsed blade index pill
                            Rectangle {
                                visible: !bladeSlot.isSel
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.horizontalCenterOffset: -Math.round(altTabWin.skewFactor * (altTabWin.bladeH * 0.5 - 24))
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 14
                                width: 24
                                height: 20
                                radius: 6
                                color: "#252942"
                                border.width: 1
                                border.color: "#3E456B"
                                Text {
                                    anchors.centerIn: parent
                                    text: String(bladeSlot.index + 1)
                                    font.family: "Consolas"
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: "#CBD5E1"
                                }
                            }

                            // Expanded blade rich footer
                            Row {
                                visible: bladeSlot.isSel
                                anchors.left: parent.left
                                anchors.leftMargin: Math.round(altTabWin.slantPad * 0.45) + 12
                                anchors.right: parent.right
                                anchors.rightMargin: Math.round(altTabWin.slantPad * 0.75) + 12
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 12
                                spacing: 10

                                Rectangle {
                                    width: 40
                                    height: 40
                                    radius: 11
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: "#FFFFFF"
                                    border.width: 2
                                    border.color: "#1A1B2E"
                                    Image {
                                        anchors.centerIn: parent
                                        width: 26
                                        height: 26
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
                                            width: Math.max(40, parent.width - (statusTag.visible ? statusTag.width + 6 : 0))
                                            elide: Text.ElideRight
                                            text: modelData.appName || (themeHub ? themeHub.tr("App", "Ứng dụng") : "App")
                                            font.family: "Segoe UI"
                                            font.pixelSize: 14
                                            font.weight: Font.Black
                                            color: "#FFFFFF"
                                        }
                                        Rectangle {
                                            id: statusTag
                                            visible: !!modelData.active || !!modelData.minimized
                                            width: stLbl.implicitWidth + 10
                                            height: 18
                                            radius: 6
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: modelData.active
                                                ? (themeHub ? themeHub.accentA : "#04FEEE")
                                                : "#334155"
                                            Text {
                                                id: stLbl
                                                anchors.centerIn: parent
                                                text: modelData.active
                                                    ? (themeHub ? themeHub.tr("NOW", "ĐANG MỞ") : "NOW")
                                                    : (themeHub ? themeHub.tr("MIN", "THU NHỎ") : "MIN")
                                                font.family: "Consolas"
                                                font.pixelSize: 9
                                                font.weight: Font.Black
                                                color: modelData.active ? "#1A1B2E" : "#E2E8F0"
                                            }
                                        }
                                    }

                                    Text {
                                        width: parent.width
                                        elide: Text.ElideRight
                                        text: modelData.title || ""
                                        font.family: "Segoe UI"
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        color: "#CBD5E1"
                                    }
                                }
                            }
                        }

                        // Axis-aligned DWM live thumbnail strictly inscribed inside the slanted upper zone
                        Item {
                            id: dwmSafeViewport
                            readonly property int safeTop: 12
                            readonly property int safeBottom: Math.max(safeTop + 60, bladeSlot.height - 74)
                            readonly property int safeLeft: Math.round(altTabWin.slantPad - altTabWin.skewFactor * safeTop) + 10
                            readonly property int safeRight: Math.round(bladeSlot.width - altTabWin.skewFactor * safeBottom) - 10
                            visible: bladeSlot.isSel && altTabWin.switcherOpen && altTabWin.visible && width >= 40 && height >= 40
                            x: safeLeft
                            y: safeTop
                            width: Math.max(0, safeRight - safeLeft)
                            height: Math.max(0, safeBottom - safeTop)
                            z: 5

                            DwmThumbnail {
                                id: dwmThumb
                                anchors.fill: parent
                                sourceHwnd: bladeSlot.isSel ? (modelData.hwnd || 0) : 0
                                active: bladeSlot.isSel
                                    && altTabWin.switcherOpen
                                    && altTabWin.visible
                                    && altTabWin.previewReadyIdx === bladeSlot.index
                            }
                        }

                        // Crisp anti-aliased slanted frame overlay + slanted hitbox (matches bladeBg & bladeMask 1:1)
                        Rectangle {
                            z: 12
                            x: bladeSlot.cardLean * 0.5
                            y: 0
                            width: Math.max(10, bladeSlot.width - bladeSlot.cardLean)
                            height: bladeSlot.height
                            radius: 14
                            color: "transparent"
                            border.width: bladeSlot.isSel ? 3 : 1.5
                            border.color: bladeSlot.isSel
                                ? (themeHub ? themeHub.accentA : "#04FEEE")
                                : (bladeMa.containsMouse ? (themeHub ? themeHub.accentB : "#00FFCB") : "#3B4263")
                            antialiasing: true
                            transform: Matrix4x4 {
                                matrix: Qt.matrix4x4(
                                    1, -altTabWin.skewFactor, 0, bladeSlot.cardLean * 0.5,
                                    0, 1, 0, 0,
                                    0, 0, 1, 0,
                                    0, 0, 0, 1)
                            }
                            MouseArea {
                                id: bladeMa
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (mouse.button === Qt.MiddleButton) {
                                        altTabWin.closeWindowAt(bladeSlot.index)
                                    } else {
                                        altTabWin.selectedIndex = bladeSlot.index
                                        altTabWin.commitSelection()
                                    }
                                }
                            }
                        }

                        // Native-style top-right close button ("x") outside DWM thumbnail rect
                        Rectangle {
                            id: closeAppBtn
                            visible: bladeSlot.isSel
                            z: 30
                            x: Math.max(bladeSlot.cardLean + 6, bladeSlot.width - Math.round(altTabWin.skewFactor * 34) - 32)
                            y: 10
                            width: 24
                            height: 24
                            radius: 12
                            color: closeAppMa.containsMouse ? "#EF4444" : Qt.rgba(0.10, 0.11, 0.18, 0.86)
                            border.width: 1.5
                            border.color: closeAppMa.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.25)

                            Text {
                                anchors.centerIn: parent
                                text: "×"
                                font.family: "Segoe UI"
                                font.pixelSize: 15
                                font.weight: Font.Bold
                                color: "#FFFFFF"
                            }

                            MouseArea {
                                id: closeAppMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: altTabWin.closeWindowAt(bladeSlot.index)
                            }
                        }
                    }
                }
            }
        }

        // Bottom active window quick bar
        Text {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.right: parent.right
            anchors.rightMargin: 20
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            text: {
                const it = altTabWin.windowsList[altTabWin.selectedIndex]
                const fallbackApp = themeHub ? themeHub.tr("App", "Ứng dụng") : "App"
                return it ? ((it.appName || fallbackApp) + " — " + (it.title || "")) : ""
            }
            font.family: "Segoe UI"
            font.pixelSize: 12
            font.weight: Font.Bold
            color: themeHub ? themeHub.phoneInk : "#1A1B2E"
        }
    }
}
