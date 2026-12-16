import QtQuick
import QtQuick.Effects
import Quickshell
import SekaiDesk

PanelWindow {
    id: m3ColorWin
    required property var m3Root

    visible: m3Root.colorModalOpen
    readonly property bool showRotation: editScope === "widget" && m3Root.colorEditKey !== ""
    readonly property bool showUserProfile: editScope === "widget" && m3Root.colorEditKey === "userCard"
    readonly property int targetW: 410
    readonly property int idealH: (showRotation ? 644 : 520) + (showUserProfile ? 138 : 0)
    readonly property int targetH: Math.min(idealH, Math.max(400, m3Root.sh - 64))
    property bool pickingFile: false
    property bool draggingNow: false
    property double lastDragMs: 0
    property int savedX: -9999
    property int savedY: -9999
    readonly property int targetX: (savedX >= 0 && savedX <= Math.max(0, m3Root.sw - 80)) ? savedX : Math.round((m3Root.sw - targetW) * 0.5)
    readonly property int targetY: (savedY >= 40 && savedY <= Math.max(40, m3Root.sh - 80)) ? savedY : Math.round((m3Root.sh - targetH) * 0.5)

    property string editScope: "widget"
    property bool useSynced: true
    property real curH: 0.43
    property real curS: 0.60
    property real curL: 0.68
    property string curHex: "#7AE0B8"
    property int curRot: 0
    property bool curLocked: false
    property bool curClickThrough: false

    readonly property var swatches: [
        "#7AE0B8", "#60A5FA", "#A78BFA", "#F472B6", "#FB7185", "#FB923C", "#FBBF24", "#A3E635",
        "#2DD4BF", "#38BDF8", "#818CF8", "#E879F9", "#F87171", "#FDE047", "#F8FAFC", "#94A3B8"
    ]

    function syncGeo() {
        if (!draggingNow)
            setPanelGeometry(targetX, targetY, targetW, targetH)
    }

    function toHexByte(n) {
        const clamped = Math.max(0, Math.min(255, Math.round(n * 255)))
        const s = clamped.toString(16).toUpperCase()
        return s.length < 2 ? ("0" + s) : s
    }

    function colorToHex(c) {
        return "#" + toHexByte(c.r) + toHexByte(c.g) + toHexByte(c.b)
    }

    function hslToHex(h, s, l) {
        return colorToHex(Qt.hsla(h, s, l, 1.0))
    }

    function loadHslFromHex(hexStr) {
        const c = m3Root.parseHexColor(hexStr, m3Root.colPrimary)
        const hh = c.hslHue
        const ss = c.hslSaturation
        const ll = c.hslLightness
        curH = (hh >= 0 && ss > 0.01) ? hh : curH
        curS = Math.max(0.0, Math.min(1.0, ss))
        curL = Math.max(0.06, Math.min(0.96, ll))
    }

    function loadFromConfig() {
        const _rev = m3Root.colorRev
        if (editScope === "global" || m3Root.colorEditKey === "") {
            useSynced = m3Root.globalUseSyncedColor
            curHex = useSynced
                ? colorToHex(m3Root.themeHub ? m3Root.themeHub.accentA : m3Root.colPrimary)
                : m3Root.globalCustomHex
        } else {
            useSynced = m3Root.widgetUseSynced(m3Root.colorEditKey)
            curHex = useSynced
                ? colorToHex(m3Root.themeHub ? m3Root.themeHub.accentA : m3Root.colPrimary)
                : m3Root.widgetCustomHex(m3Root.colorEditKey)
        }
        loadHslFromHex(curHex)
        if (!hexInput.activeFocus)
            hexInput.text = curHex
        if (!nameInput.activeFocus)
            nameInput.text = m3Root.userDisplayName
        curRot = showRotation ? m3Root.widgetRotation(m3Root.colorEditKey) : 0
        curLocked = showRotation ? m3Root.widgetLocked(m3Root.colorEditKey) : false
        curClickThrough = showRotation ? m3Root.widgetClickThrough(m3Root.colorEditKey) : false
    }

    function applyRotation(deg) {
        if (m3Root.colorEditKey === "")
            return
        let d = Math.round(deg)
        while (d > 180) d -= 360
        while (d < -180) d += 360
        curRot = d
        m3Root.setWidgetRotation(m3Root.colorEditKey, d)
    }

    function applyColor(hexStr, syncedFlag) {
        const syncedNow = !!syncedFlag
        const cleanHex = syncedNow
            ? colorToHex(m3Root.themeHub ? m3Root.themeHub.accentA : m3Root.colPrimary)
            : ((/^#[0-9A-Fa-f]{6}$/.test(hexStr || "")) ? hexStr.toUpperCase() : curHex)
        useSynced = syncedNow
        curHex = cleanHex
        if (syncedNow)
            loadHslFromHex(cleanHex)
        if (!hexInput.activeFocus)
            hexInput.text = cleanHex
        const persistHex = syncedNow ? "" : cleanHex
        if (editScope === "global" || m3Root.colorEditKey === "")
            m3Root.setGlobalColorConfig(useSynced, persistHex)
        else
            m3Root.setWidgetColorConfig(m3Root.colorEditKey, useSynced, persistHex)
    }

    x: targetX; y: targetY; width: targetW; height: targetH
    blurBehind: false
    color: "transparent"

    Timer {
        id: colorFocusTimer
        interval: 45
        repeat: false
        onTriggered: {
            if (m3Root.colorModalOpen) {
                m3ColorWin.focusActivate()
                colorModalCard.forceActiveFocus()
                colorFocusRetryTimer.restart()
            }
        }
    }
    Timer {
        id: colorFocusRetryTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (m3Root.colorModalOpen && !colorModalCard.activeFocus && !hexInput.activeFocus && !nameInput.activeFocus) {
                m3ColorWin.focusActivate()
                colorModalCard.forceActiveFocus()
            }
        }
    }

    Component.onCompleted: {
        syncGeo()
        editScope = (m3Root.colorEditKey !== "" ? "widget" : "global")
        loadFromConfig()
    }
    onTargetXChanged: syncGeo()
    onTargetYChanged: syncGeo()
    onTargetHChanged: syncGeo()
    onVisibleChanged: {
        if (visible) {
            syncGeo()
            editScope = (m3Root.colorEditKey !== "" ? "widget" : "global")
            loadFromConfig()
            focusActivate()
            colorModalCard.forceActiveFocus()
            colorFocusTimer.restart()
        } else {
            draggingNow = false
            colorFocusTimer.stop()
            colorFocusRetryTimer.stop()
        }
    }
    onWindowDeactivated: {
        if (m3Root.colorModalOpen && !draggingNow && !pickingFile) {
            m3Root.colorModalClosedAt = Date.now()
            m3Root.colorModalOpen = false
        }
    }

    Connections {
        target: m3Root
        function onColorEditKeyChanged() {
            if (m3Root.colorModalOpen) {
                m3ColorWin.editScope = (m3Root.colorEditKey !== "" ? "widget" : "global")
                m3ColorWin.loadFromConfig()
            }
        }
        function onUserDisplayNameChanged() {
            if (m3Root.colorModalOpen && !nameInput.activeFocus)
                nameInput.text = m3Root.userDisplayName
        }
        function onWidgetRotRevChanged() {
            if (m3Root.colorModalOpen && m3ColorWin.showRotation)
                m3ColorWin.curRot = m3Root.widgetRotation(m3Root.colorEditKey)
        }
        function onWidgetLockRevChanged() {
            if (m3Root.colorModalOpen && m3ColorWin.showRotation) {
                m3ColorWin.curLocked = m3Root.widgetLocked(m3Root.colorEditKey)
                m3ColorWin.curClickThrough = m3Root.widgetClickThrough(m3Root.colorEditKey)
            }
        }
    }

    Rectangle {
        id: colorModalCard
        focus: true
        anchors.fill: parent
        radius: 28
        color: m3Root.colLayer1
        border.width: 1; border.color: m3Root.colLayer0Border

        MouseArea {
            id: colorModalDragMa
            anchors.fill: parent
            z: -1
            cursorShape: m3ColorWin.draggingNow ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: {
                m3ColorWin.draggingNow = true
                m3ColorWin.lastDragMs = Date.now()
                m3ColorWin.beginNativeDrag(0, 44, m3Root.sw - 80, m3Root.sh - 80)
            }
            onPositionChanged: {
                if (!m3ColorWin.draggingNow)
                    return
                const now = Date.now()
                if ((now - m3ColorWin.lastDragMs) >= 16) {
                    m3ColorWin.lastDragMs = now
                    m3ColorWin.stepNativeDrag()
                }
            }
            onReleased: {
                if (m3ColorWin.draggingNow) {
                    m3ColorWin.stepNativeDrag()
                    m3ColorWin.endNativeDrag()
                    m3ColorWin.savedX = m3ColorWin.x
                    m3ColorWin.savedY = m3ColorWin.y
                    m3ColorWin.draggingNow = false
                }
            }
            onCanceled: {
                if (m3ColorWin.draggingNow) {
                    m3ColorWin.endNativeDrag()
                    m3ColorWin.draggingNow = false
                }
            }
        }

        Keys.onEscapePressed: {
            m3Root.colorModalClosedAt = Date.now()
            m3Root.colorModalOpen = false
        }

        Item {
            anchors.fill: parent; anchors.margins: 18

            // Header
            Item {
                id: colorModalHeader
                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                height: 34
                MouseArea {
                    id: colorHeaderDragMa
                    anchors.left: parent.left
                    anchors.right: colorCloseBtn.left
                    anchors.rightMargin: 8
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    cursorShape: m3ColorWin.draggingNow ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    onPressed: {
                        m3ColorWin.draggingNow = true
                        m3ColorWin.lastDragMs = Date.now()
                        m3ColorWin.beginNativeDrag(0, 44, m3Root.sw - 80, m3Root.sh - 80)
                    }
                    onPositionChanged: {
                        if (!m3ColorWin.draggingNow)
                            return
                        const now = Date.now()
                        if ((now - m3ColorWin.lastDragMs) >= 16) {
                            m3ColorWin.lastDragMs = now
                            m3ColorWin.stepNativeDrag()
                        }
                    }
                    onReleased: {
                        if (m3ColorWin.draggingNow) {
                            m3ColorWin.stepNativeDrag()
                            m3ColorWin.endNativeDrag()
                            m3ColorWin.savedX = m3ColorWin.x
                            m3ColorWin.savedY = m3ColorWin.y
                            m3ColorWin.draggingNow = false
                        }
                    }
                    onCanceled: {
                        if (m3ColorWin.draggingNow) {
                            m3ColorWin.endNativeDrag()
                            m3ColorWin.draggingNow = false
                        }
                    }
                }
                Row {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 10
                    Rectangle {
                        width: 32; height: 32; radius: 16; color: m3Root.colPrimaryContainer
                        Text {
                            anchors.centerIn: parent
                            font.family: m3Root.iconFontName; font.pixelSize: 17
                            text: m3Root.hasSymbols ? "palette" : "🎨"
                            color: m3Root.colPrimary
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 242; elide: Text.ElideRight
                        text: m3ColorWin.editScope === "global" ? m3Root.tr("Color · All Theme", "Màu sắc · Toàn giao diện") : (m3Root.tr("Style · ", "Kiểu dáng · ") + (m3Root.colorEditTitle || "Widget"))
                        font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold
                        color: m3Root.colOnLayer0
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: m3Root.iconFontName; font.pixelSize: 16
                        text: m3Root.hasSymbols ? "drag_indicator" : "⋮⋮"
                        color: m3Root.colOnLayer1; opacity: 0.55
                    }
                }
                Rectangle {
                    id: colorCloseBtn
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 28; height: 28; radius: 14
                    color: colorCloseMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                    Text {
                        anchors.centerIn: parent
                        font.family: m3Root.iconFontName; font.pixelSize: 15
                        text: m3Root.hasSymbols ? "close" : "✕"
                        color: m3Root.colOnLayer0
                    }
                    MouseArea {
                        id: colorCloseMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            m3Root.colorModalClosedAt = Date.now()
                            m3Root.colorModalOpen = false
                        }
                    }
                }
            }

            Flickable {
                id: colorBodyScroll
                anchors.top: colorModalHeader.bottom; anchors.topMargin: m3ColorWin.showRotation ? 10 : 12
                anchors.left: parent.left; anchors.right: parent.right
                anchors.bottom: colorModalFooter.top; anchors.bottomMargin: m3ColorWin.showRotation ? 10 : 12
                clip: true
                contentWidth: width
                contentHeight: colorBodyCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: colorBodyCol
                    width: colorBodyScroll.width
                    spacing: m3ColorWin.showRotation ? 10 : 12

            // User Card Profile Card (Name & Avatar when editing userCard)
            Rectangle {
                visible: m3ColorWin.showUserProfile
                width: parent.width; height: 126; radius: 16
                color: m3Root.colLayer0
                border.width: 1; border.color: m3Root.colLayer0Border

                Row {
                    anchors.fill: parent; anchors.margins: 12; spacing: 12

                    Rectangle {
                        width: 62; height: 62; radius: 31
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3Root.colPrimaryContainer
                        border.width: 2; border.color: m3Root.colPrimary

                        Text {
                            visible: modalAvImg.status !== Image.Ready
                            anchors.centerIn: parent
                            text: (m3Root.userDisplayName || "U").charAt(0).toUpperCase()
                            font.family: "Segoe UI"; font.pixelSize: 24; font.weight: Font.Bold
                            color: m3Root.colOnPrimaryContainer
                        }

                        Rectangle {
                            id: modalAvMask
                            anchors.fill: parent; anchors.margins: 2; radius: 29
                            visible: false; layer.enabled: true
                        }

                        Item {
                            anchors.fill: parent; anchors.margins: 2
                            visible: m3Root.userAvatarUrl !== "" && modalAvImg.status === Image.Ready
                            layer.enabled: visible
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: modalAvMask
                            }
                            Image {
                                id: modalAvImg
                                anchors.fill: parent
                                source: m3Root.userAvatarUrl
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true; cache: true; smooth: true
                            }
                        }

                        MouseArea {
                            id: modalAvMa
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                m3ColorWin.pickingFile = true
                                const url = SystemControl.pickImageFile(m3Root.tr("Choose Profile Avatar", "Chọn ảnh đại diện"))
                                m3ColorWin.pickingFile = false
                                if (url !== "")
                                    m3Root.setUserAvatar(url)
                                m3ColorWin.focusActivate()
                            }
                        }
                    }

                    Column {
                        width: parent.width - 74
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7

                        Item {
                            width: parent.width; height: 18
                            Text {
                                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                text: m3Root.tr("Profile Name & Avatar", "Tên hiển thị & Ảnh đại diện")
                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                color: m3Root.colOnLayer0
                            }
                            Text {
                                visible: {
                                    const _n = m3Root.userDisplayName
                                    return ConfigStore.stringValue("widgets.profile.name", "") !== ""
                                }
                                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                text: m3Root.tr("Reset Name", "Đặt lại tên")
                                font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                color: m3Root.colPrimary
                                MouseArea {
                                    anchors.fill: parent; anchors.margins: -3; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        m3Root.setUserDisplayName("")
                                        nameInput.text = m3Root.userDisplayName
                                    }
                                }
                            }
                        }

                        Rectangle {
                            width: parent.width; height: 34; radius: 11
                            color: m3Root.colLayer1
                            border.width: 1
                            border.color: nameInput.activeFocus ? m3Root.colPrimary : m3Root.colLayer0Border

                            TextInput {
                                id: nameInput
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                color: m3Root.colOnLayer0
                                maximumLength: 32
                                selectByMouse: true
                                onTextEdited: {
                                    if (text.trim() !== "")
                                        m3Root.setUserDisplayName(text)
                                }
                                onEditingFinished: {
                                    if (text.trim() === "")
                                        text = m3Root.userDisplayName
                                    else
                                        m3Root.setUserDisplayName(text)
                                }
                                onAccepted: colorModalCard.forceActiveFocus()
                            }
                        }

                        Row {
                            width: parent.width; height: 26; spacing: 6
                            Rectangle {
                                width: m3Root.userAvatarUrl !== "" ? (parent.width - 74) : parent.width
                                height: 26; radius: 13
                                color: pickModalAvMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent
                                    text: m3Root.userAvatarUrl !== "" ? m3Root.tr("Change Avatar", "Đổi ảnh đại diện") : m3Root.tr("Choose Avatar Image", "Chọn ảnh đại diện")
                                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                    color: m3Root.colOnLayer0
                                }
                                MouseArea {
                                    id: pickModalAvMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        m3ColorWin.pickingFile = true
                                        const url = SystemControl.pickImageFile(m3Root.tr("Choose Profile Avatar", "Chọn ảnh đại diện"))
                                        m3ColorWin.pickingFile = false
                                        if (url !== "")
                                            m3Root.setUserAvatar(url)
                                        m3ColorWin.focusActivate()
                                    }
                                }
                            }
                            Rectangle {
                                visible: m3Root.userAvatarUrl !== ""
                                width: 68; height: 26; radius: 13
                                color: clrModalAvMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Text {
                                    anchors.centerIn: parent
                                    text: m3Root.tr("Clear", "Xóa")
                                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                    color: m3Root.colOnLayer1
                                }
                                MouseArea {
                                    id: clrModalAvMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: m3Root.setUserAvatar("")
                                }
                            }
                        }
                    }
                }
            }

            // Scope switcher (This Widget vs All Theme)
            Rectangle {
                visible: m3Root.colorEditKey !== ""
                width: parent.width; height: 34; radius: 17
                color: m3Root.colLayer0
                border.width: 1; border.color: m3Root.colLayer0Border

                Row {
                    anchors.fill: parent; anchors.margins: 3; spacing: 4
                    Rectangle {
                        width: (parent.width - 4) * 0.5; height: parent.height; radius: 14
                        color: m3ColorWin.editScope === "widget" ? m3Root.colPrimary : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: m3Root.tr("This Widget", "Widget này")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3ColorWin.editScope === "widget" ? m3Root.colOnPrimary : m3Root.colOnLayer1
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                m3ColorWin.editScope = "widget"
                                m3ColorWin.loadFromConfig()
                            }
                        }
                    }
                    Rectangle {
                        width: (parent.width - 4) * 0.5; height: parent.height; radius: 14
                        color: m3ColorWin.editScope === "global" ? m3Root.colPrimary : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: m3Root.tr("All Theme (Global)", "Toàn bộ giao diện")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3ColorWin.editScope === "global" ? m3Root.colOnPrimary : m3Root.colOnLayer1
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                m3ColorWin.editScope = "global"
                                m3ColorWin.loadFromConfig()
                            }
                        }
                    }
                }
            }

            // [✓] Use Synced Color checkbox card
            Rectangle {
                width: parent.width; height: 52; radius: 16
                color: m3ColorWin.useSynced ? m3Root.colPrimaryContainer : m3Root.colLayer2
                border.width: 1
                border.color: m3ColorWin.useSynced ? m3Root.colPrimary : m3Root.colLayer0Border

                Row {
                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14; spacing: 12
                    Rectangle {
                        width: 22; height: 22; radius: 7
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3ColorWin.useSynced ? m3Root.colPrimary : "transparent"
                        border.width: 2; border.color: m3Root.colPrimary
                        Text {
                            visible: m3ColorWin.useSynced
                            anchors.centerIn: parent
                            text: "✓"; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold
                            color: m3Root.colOnPrimary
                        }
                    }
                    Column {
                        width: parent.width - 68
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1
                        Text {
                            text: m3Root.tr("Use Synced Color", "Dùng màu đồng bộ")
                            font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold
                            color: m3ColorWin.useSynced ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                        }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: m3Root.tr("Auto-sync with desktop wallpaper palette", "Tự động đồng bộ theo bảng màu hình nền")
                            font.family: "Segoe UI"; font.pixelSize: 10
                            color: m3ColorWin.useSynced ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer1
                            opacity: 0.78
                        }
                    }
                    Rectangle {
                        width: 18; height: 18; radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3Root.themeHub ? m3Root.themeHub.accentA : "#7AE0B8"
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.35)
                    }
                }

                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: m3ColorWin.applyColor(m3ColorWin.curHex, !m3ColorWin.useSynced)
                }
            }

            // Live swatch + Editable Hex input
            Row {
                width: parent.width; height: 36; spacing: 10
                Rectangle {
                    width: 48; height: 36; radius: 12
                    color: m3ColorWin.useSynced
                           ? (m3Root.themeHub ? m3Root.themeHub.accentA : m3Root.colPrimary)
                           : m3Root.parseHexColor(m3ColorWin.curHex, m3Root.colPrimary)
                    border.width: 1; border.color: m3Root.colLayer0Border
                }
                Rectangle {
                    width: parent.width - 58; height: 36; radius: 12
                    color: m3Root.colLayer0
                    border.width: hexInput.activeFocus ? 1 : 1
                    border.color: hexInput.activeFocus ? m3Root.colPrimary : m3Root.colLayer0Border

                    Row {
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "HEX"
                            font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3Root.colOnLayer1; opacity: 0.7
                        }
                        TextInput {
                            id: hexInput
                            width: parent.width - 36
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: "Consolas"; font.pixelSize: 13; font.weight: Font.Bold
                            color: m3Root.colOnLayer0
                            maximumLength: 7
                            selectByMouse: true
                            text: m3ColorWin.curHex
                            onTextEdited: {
                                let v = text.trim()
                                if (v.length === 6 && v[0] !== "#")
                                    v = "#" + v
                                if (/^#[0-9A-Fa-f]{6}$/.test(v)) {
                                    m3ColorWin.loadHslFromHex(v)
                                    m3ColorWin.applyColor(v, false)
                                }
                            }
                            onAccepted: {
                                colorModalCard.forceActiveFocus()
                            }
                        }
                    }
                }
            }

            // 16 Preset Swatches (2x8 grid)
            Grid {
                width: parent.width
                columns: 8
                columnSpacing: 11
                rowSpacing: 10
                Repeater {
                    model: m3ColorWin.swatches
                    delegate: Rectangle {
                        id: swatchRect
                        required property string modelData
                        readonly property bool isSel: !m3ColorWin.useSynced && m3ColorWin.curHex.toUpperCase() === modelData.toUpperCase()
                        width: 36; height: 32; radius: 12
                        color: modelData
                        border.width: isSel ? 3 : 1
                        border.color: isSel ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.22)
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                m3ColorWin.loadHslFromHex(modelData)
                                m3ColorWin.applyColor(modelData, false)
                            }
                        }
                    }
                }
            }

            // Interactive HSL Sliders
            Column {
                width: parent.width; spacing: 8

                // HUE
                Item {
                    width: parent.width; height: 28
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: m3Root.tr("Hue", "Sắc độ"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                        color: m3Root.colOnLayer1
                    }
                    Item {
                        anchors.left: parent.left; anchors.leftMargin: 78
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 10; radius: 5
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.00; color: "#FF0000" }
                                GradientStop { position: 0.17; color: "#FFFF00" }
                                GradientStop { position: 0.33; color: "#00FF00" }
                                GradientStop { position: 0.50; color: "#00FFFF" }
                                GradientStop { position: 0.67; color: "#0000FF" }
                                GradientStop { position: 0.83; color: "#FF00FF" }
                                GradientStop { position: 1.00; color: "#FF0000" }
                            }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, m3ColorWin.curH * (parent.width - width)))
                            width: 16; height: 16; radius: 8
                            color: Qt.hsla(m3ColorWin.curH, 1.0, 0.5, 1.0)
                            border.width: 2; border.color: "#FFFFFF"
                        }
                        MouseArea {
                            anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
                            function updateHue(mx) {
                                const frac = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)))
                                m3ColorWin.curH = frac
                                m3ColorWin.applyColor(m3ColorWin.hslToHex(m3ColorWin.curH, m3ColorWin.curS, m3ColorWin.curL), false)
                            }
                            onPressed: mouse => updateHue(mouse.x)
                            onPositionChanged: mouse => { if (pressed) updateHue(mouse.x) }
                        }
                    }
                }

                // SATURATION
                Item {
                    width: parent.width; height: 28
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: m3Root.tr("Saturation", "Độ bão hòa"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                        color: m3Root.colOnLayer1
                    }
                    Item {
                        anchors.left: parent.left; anchors.leftMargin: 78
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 10; radius: 5
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: Qt.hsla(m3ColorWin.curH, 0.0, m3ColorWin.curL, 1.0) }
                                GradientStop { position: 1.0; color: Qt.hsla(m3ColorWin.curH, 1.0, m3ColorWin.curL, 1.0) }
                            }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, m3ColorWin.curS * (parent.width - width)))
                            width: 16; height: 16; radius: 8
                            color: Qt.hsla(m3ColorWin.curH, m3ColorWin.curS, m3ColorWin.curL, 1.0)
                            border.width: 2; border.color: "#FFFFFF"
                        }
                        MouseArea {
                            anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
                            function updateSat(mx) {
                                const frac = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)))
                                m3ColorWin.curS = frac
                                m3ColorWin.applyColor(m3ColorWin.hslToHex(m3ColorWin.curH, m3ColorWin.curS, m3ColorWin.curL), false)
                            }
                            onPressed: mouse => updateSat(mouse.x)
                            onPositionChanged: mouse => { if (pressed) updateSat(mouse.x) }
                        }
                    }
                }

                // LIGHTNESS
                Item {
                    width: parent.width; height: 28
                    Text {
                        anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                        text: m3Root.tr("Lightness", "Độ sáng"); font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                        color: m3Root.colOnLayer1
                    }
                    Item {
                        anchors.left: parent.left; anchors.leftMargin: 78
                        anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                        height: 24
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 10; radius: 5
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "#141418" }
                                GradientStop { position: 0.5; color: Qt.hsla(m3ColorWin.curH, m3ColorWin.curS, 0.5, 1.0) }
                                GradientStop { position: 1.0; color: "#FFFFFF" }
                            }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, ((m3ColorWin.curL - 0.06) / 0.90) * (parent.width - width)))
                            width: 16; height: 16; radius: 8
                            color: Qt.hsla(m3ColorWin.curH, m3ColorWin.curS, m3ColorWin.curL, 1.0)
                            border.width: 2; border.color: "#FFFFFF"
                        }
                        MouseArea {
                            anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
                            function updateLight(mx) {
                                const frac = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)))
                                m3ColorWin.curL = 0.06 + frac * 0.90
                                m3ColorWin.applyColor(m3ColorWin.hslToHex(m3ColorWin.curH, m3ColorWin.curS, m3ColorWin.curL), false)
                            }
                            onPressed: mouse => updateLight(mouse.x)
                            onPositionChanged: mouse => { if (pressed) updateLight(mouse.x) }
                        }
                    }
                }
            }

            // Widget Rotation Card (only when editing an individual widget)
            Rectangle {
                visible: m3ColorWin.showRotation
                width: parent.width; height: 78; radius: 16
                color: m3Root.colLayer0
                border.width: 1; border.color: m3Root.colLayer0Border

                Column {
                    anchors.fill: parent; anchors.margins: 11; spacing: 8

                    Item {
                        width: parent.width; height: 24
                        Row {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: m3Root.iconFontName; font.pixelSize: 15
                                text: m3Root.hasSymbols ? "rotate_right" : "⟳"
                                color: m3Root.colPrimary
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: m3Root.tr("Rotation", "Xoay góc")
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                color: m3Root.colOnLayer0
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: m3ColorWin.curRot + "°"
                                font.family: "Consolas"; font.pixelSize: 11; font.weight: Font.Bold
                                color: m3Root.colPrimary
                            }
                        }

                        Row {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 4
                            Repeater {
                                model: [-90, -15, 0, 15, 90]
                                delegate: Rectangle {
                                    id: rotChipRect
                                    required property int modelData
                                    readonly property bool isCur: m3ColorWin.curRot === modelData
                                    height: 22; width: rotChipTxt.implicitWidth + 12; radius: 11
                                    color: isCur ? m3Root.colPrimary : m3Root.colLayer2
                                    Text {
                                        id: rotChipTxt
                                        anchors.centerIn: parent
                                        text: (modelData > 0 ? ("+" + modelData) : modelData) + "°"
                                        font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                                        color: parent.isCur ? m3Root.colOnPrimary : m3Root.colOnLayer1
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: m3ColorWin.applyRotation(modelData)
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        width: parent.width; height: 24
                        Rectangle {
                            id: rotTrack
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width; height: 8; radius: 4
                            color: m3Root.colLayer2

                            Rectangle {
                                anchors.centerIn: parent
                                width: 2; height: 12; radius: 1
                                color: m3Root.colOnLayer1; opacity: 0.45
                            }

                            readonly property real thumbCenterX: ((m3ColorWin.curRot + 180.0) / 360.0) * width
                            readonly property real midX: width * 0.5
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.min(parent.midX, parent.thumbCenterX)
                                width: Math.abs(parent.thumbCenterX - parent.midX)
                                height: 8; radius: 4
                                color: m3Root.colPrimary
                            }
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.max(0, Math.min(parent.width - width, ((m3ColorWin.curRot + 180.0) / 360.0) * (parent.width - width)))
                            width: 16; height: 16; radius: 8
                            color: m3Root.colPrimary
                            border.width: 2; border.color: "#FFFFFF"
                        }
                        MouseArea {
                            anchors.fill: parent; preventStealing: true; cursorShape: Qt.PointingHandCursor
                            function updateRot(mx) {
                                const frac = Math.max(0.0, Math.min(1.0, mx / Math.max(1, width)))
                                let deg = Math.round(-180 + frac * 360)
                                const snaps = [-180, -90, 0, 90, 180]
                                for (let i = 0; i < snaps.length; ++i) {
                                    if (Math.abs(deg - snaps[i]) <= 4) {
                                        deg = snaps[i]
                                        break
                                    }
                                }
                                m3ColorWin.applyRotation(deg)
                            }
                            onPressed: mouse => updateRot(mouse.x)
                            onPositionChanged: mouse => { if (pressed) updateRot(mouse.x) }
                        }
                    }
                }
            }

            // Lock Position + Click-Through pills (Rainmeter style)
            Row {
                visible: m3ColorWin.showRotation
                width: parent.width; height: 38; spacing: 8

                Rectangle {
                    width: (parent.width - 8) * 0.5; height: 38; radius: 14
                    color: m3ColorWin.curLocked ? m3Root.colPrimaryContainer : m3Root.colLayer0
                    border.width: 1
                    border.color: m3ColorWin.curLocked ? m3Root.colPrimary : m3Root.colLayer0Border

                    Row {
                        anchors.centerIn: parent; spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? (m3ColorWin.curLocked ? "lock" : "lock_open") : (m3ColorWin.curLocked ? "🔒" : "🔓")
                            color: m3ColorWin.curLocked ? m3Root.colPrimary : m3Root.colOnLayer1
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: m3Root.tr("Lock Position", "Khóa vị trí")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3ColorWin.curLocked ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: m3Root.setWidgetLocked(m3Root.colorEditKey, !m3ColorWin.curLocked)
                    }
                }

                Rectangle {
                    width: (parent.width - 8) * 0.5; height: 38; radius: 14
                    color: m3ColorWin.curClickThrough ? m3Root.colPrimaryContainer : m3Root.colLayer0
                    border.width: 1
                    border.color: m3ColorWin.curClickThrough ? m3Root.colPrimary : m3Root.colLayer0Border

                    Row {
                        anchors.centerIn: parent; spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? (m3ColorWin.curClickThrough ? "do_not_touch" : "touch_app") : "👻"
                            color: m3ColorWin.curClickThrough ? m3Root.colPrimary : m3Root.colOnLayer1
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: m3Root.tr("Click-Through", "Xuyên chuột")
                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                            color: m3ColorWin.curClickThrough ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                        }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: m3Root.setWidgetClickThrough(m3Root.colorEditKey, !m3ColorWin.curClickThrough)
                    }
                }
            }
                }
            }

            // Footer action pills
            Item {
                id: colorModalFooter
                anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                height: 36
                Rectangle {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    width: 156; height: 34; radius: 17
                    color: resetSyncMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                    Text {
                        anchors.centerIn: parent
                        text: m3Root.tr("Reset to Synced", "Khôi phục đồng bộ")
                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                        color: m3Root.colOnLayer0
                    }
                    MouseArea {
                        id: resetSyncMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: m3ColorWin.applyColor(m3ColorWin.curHex, true)
                    }
                }

                Rectangle {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 108; height: 34; radius: 17
                    color: m3Root.colPrimary
                    Text {
                        anchors.centerIn: parent
                        text: m3Root.tr("Done", "Xong")
                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                        color: m3Root.colOnPrimary
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (m3ColorWin.showUserProfile && nameInput.text.trim() !== "")
                                m3Root.setUserDisplayName(nameInput.text)
                            m3Root.colorModalClosedAt = Date.now()
                            m3Root.colorModalOpen = false
                        }
                    }
                }
            }
        }
    }
}
