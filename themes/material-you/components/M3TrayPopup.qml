import QtQuick
import Quickshell
import SekaiDesk

PanelWindow {
    id: m3TrayWin
    required property var m3Root

    visible: m3Root.trayPopupOpen
    readonly property var trayList: TrayService.items || []
    readonly property int itemCount: trayList.length
    readonly property int maxSlots: (m3Root.themeHub && m3Root.themeHub.maxPinnedTraySlots !== undefined) ? m3Root.themeHub.maxPinnedTraySlots : 8
    readonly property int pinnedCount: (TrayService.pinnedItems || []).length
    readonly property bool barFull: pinnedCount >= maxSlots
    readonly property int targetW: 316
    readonly property int targetH: Math.max(150, Math.min(440, 96 + Math.max(1, itemCount) * 44))
    readonly property int targetX: m3Root.barPopupX(targetW, "right")
    readonly property int targetY: m3Root.barPopupY(targetH)

    function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }

    x: targetX; y: targetY; width: targetW; height: targetH
    blurBehind: false
    color: "transparent"

    Timer {
        id: trayFocusTimer
        interval: 45
        repeat: false
        onTriggered: {
            if (m3Root.trayPopupOpen) {
                m3TrayWin.focusActivate()
                trayCard.forceActiveFocus()
                trayFocusRetryTimer.restart()
            }
        }
    }
    Timer {
        id: trayFocusRetryTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (m3Root.trayPopupOpen && !trayCard.activeFocus) {
                m3TrayWin.focusActivate()
                trayCard.forceActiveFocus()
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
            trayCard.forceActiveFocus()
            trayFocusTimer.restart()
        } else {
            trayFocusTimer.stop()
            trayFocusRetryTimer.stop()
        }
    }
    onWindowDeactivated: {
        if (m3Root.trayPopupOpen) {
            m3Root.trayPopupClosedAt = Date.now()
            m3Root.trayPopupOpen = false
        }
    }

    Rectangle {
        id: trayCard
        focus: true
        anchors.fill: parent
        radius: 26
        color: m3Root.colLayer1
        border.width: 1; border.color: m3Root.colLayer0Border

        Keys.onEscapePressed: {
            m3Root.trayPopupClosedAt = Date.now()
            m3Root.trayPopupOpen = false
        }

        Column {
            anchors.fill: parent; anchors.margins: 16; spacing: 10

            Item {
                width: parent.width; height: 34
                Row {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    Rectangle {
                        width: 30; height: 30; radius: 15; color: m3Root.colPrimaryContainer
                        Text {
                            anchors.centerIn: parent
                            font.family: m3Root.iconFontName; font.pixelSize: 16
                            text: m3Root.hasSymbols ? "apps" : "❖"
                            color: m3Root.colPrimary
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: m3Root.tr("System Tray (" + m3TrayWin.itemCount + ")", "Khay hệ thống (" + m3TrayWin.itemCount + ")")
                        font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold
                        color: m3Root.colOnLayer0
                    }
                }

                Rectangle {
                    anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                    width: 28; height: 28; radius: 14
                    color: trayRefreshMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                    Text {
                        anchors.centerIn: parent
                        font.family: m3Root.iconFontName; font.pixelSize: 15
                        text: m3Root.hasSymbols ? "refresh" : "↻"
                        color: trayRefreshMa.containsMouse ? m3Root.colPrimary : m3Root.colOnLayer1
                    }
                    MouseArea {
                        id: trayRefreshMa
                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: Qt.callLater(() => TrayService.refresh())
                    }
                }
            }

            Item {
                width: parent.width
                height: Math.max(40, parent.height - 62)

                Text {
                    visible: m3TrayWin.itemCount === 0
                    anchors.centerIn: parent
                    text: m3Root.tr("No background tray icons detected", "Không phát hiện biểu tượng nền nào")
                    font.family: "Segoe UI"; font.pixelSize: 12
                    color: m3Root.colOnLayer1; opacity: 0.75
                }

                ListView {
                    id: trayListView
                    visible: m3TrayWin.itemCount > 0
                    anchors.fill: parent
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: (typeof TrayService.model !== "undefined" && TrayService.model) ? TrayService.model : m3TrayWin.trayList

                    delegate: Rectangle {
                        id: trayRowItem
                        required property var modelData
                        readonly property bool isPinned: !!modelData.pinned
                        readonly property int pinOrder: (modelData.pinOrder !== undefined) ? modelData.pinOrder : -1
                        readonly property bool canMovePrev: isPinned && pinOrder > 0
                        readonly property bool canMoveNext: isPinned && pinOrder >= 0 && pinOrder < (m3TrayWin.pinnedCount - 1)
                        readonly property bool canPin: isPinned || !m3TrayWin.barFull
                        width: ListView.view.width
                        height: 38
                        radius: 14
                        color: trayRowMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2

                        Row {
                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: trayRowItem.isPinned ? 92 : 42; spacing: 10

                            Rectangle {
                                width: 28; height: 28; radius: 10
                                anchors.verticalCenter: parent.verticalCenter
                                color: m3Root.colLayer1

                                Image {
                                    anchors.centerIn: parent
                                    width: 18; height: 18
                                    visible: (modelData.iconUrl || "") !== ""
                                    source: modelData.iconUrl || ""
                                    sourceSize: Qt.size(32, 32)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                    cache: true
                                }

                                Rectangle {
                                    visible: (modelData.iconUrl || "") === ""
                                    anchors.centerIn: parent
                                    width: 8; height: 8; radius: 4
                                    color: m3Root.colPrimary
                                }
                            }

                            Text {
                                width: Math.max(40, parent.width - 38)
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                text: (modelData.tip || m3Root.tr("Tray App", "Ứng dụng khay")).replace(/\r?\n+/g, " · ")
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Medium
                                color: trayRowMa.containsMouse ? m3Root.colOnPrimaryContainer : m3Root.colOnLayer0
                            }
                        }

                        MouseArea {
                            id: trayRowMa
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            anchors.right: m3RowActions.left
                            anchors.rightMargin: 4
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                const idx = modelData.index
                                const isRight = (mouse.button === Qt.RightButton)
                                m3Root.trayPopupClosedAt = Date.now()
                                m3Root.trayPopupOpen = false
                                Qt.callLater(() => TrayService.activateItem(idx, isRight))
                            }
                        }

                        Row {
                            id: m3RowActions
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4

                            Rectangle {
                                visible: trayRowItem.isPinned
                                width: 22
                                height: 22
                                radius: 11
                                anchors.verticalCenter: parent.verticalCenter
                                opacity: trayRowItem.canMovePrev ? 1.0 : 0.3
                                color: movePrevMa.containsMouse && trayRowItem.canMovePrev ? m3Root.colPrimaryContainer : m3Root.colLayer1
                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName
                                    font.pixelSize: 14
                                    text: m3Root.hasSymbols ? "chevron_left" : "‹"
                                    color: movePrevMa.containsMouse && trayRowItem.canMovePrev ? m3Root.colPrimary : m3Root.colOnLayer1
                                }
                                MouseArea {
                                    id: movePrevMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: trayRowItem.canMovePrev
                                    cursorShape: trayRowItem.canMovePrev ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        const key = modelData.pinKey || ""
                                        Qt.callLater(() => TrayService.movePinnedKey(key, -1))
                                    }
                                }
                            }

                            Rectangle {
                                visible: trayRowItem.isPinned
                                width: 22
                                height: 22
                                radius: 11
                                anchors.verticalCenter: parent.verticalCenter
                                opacity: trayRowItem.canMoveNext ? 1.0 : 0.3
                                color: moveNextMa.containsMouse && trayRowItem.canMoveNext ? m3Root.colPrimaryContainer : m3Root.colLayer1
                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName
                                    font.pixelSize: 14
                                    text: m3Root.hasSymbols ? "chevron_right" : "›"
                                    color: moveNextMa.containsMouse && trayRowItem.canMoveNext ? m3Root.colPrimary : m3Root.colOnLayer1
                                }
                                MouseArea {
                                    id: moveNextMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: trayRowItem.canMoveNext
                                    cursorShape: trayRowItem.canMoveNext ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        const key = modelData.pinKey || ""
                                        Qt.callLater(() => TrayService.movePinnedKey(key, 1))
                                    }
                                }
                            }

                            Rectangle {
                                width: 26
                                height: 26
                                radius: 13
                                anchors.verticalCenter: parent.verticalCenter
                                opacity: trayRowItem.canPin ? 1.0 : 0.35
                                color: trayRowItem.isPinned
                                       ? m3Root.colPrimary
                                       : (pinBtnMa.containsMouse && trayRowItem.canPin ? m3Root.colPrimaryContainer : m3Root.colLayer1)

                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName
                                    font.pixelSize: 14
                                    text: m3Root.hasSymbols ? "keep" : "📌"
                                    color: trayRowItem.isPinned
                                           ? m3Root.colOnPrimary
                                           : (pinBtnMa.containsMouse && trayRowItem.canPin ? m3Root.colPrimary : m3Root.colOnLayer1)
                                }

                                MouseArea {
                                    id: pinBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: trayRowItem.canPin
                                    cursorShape: trayRowItem.canPin ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: {
                                        const idx = modelData.index
                                        const cap = m3TrayWin.maxSlots
                                        Qt.callLater(() => TrayService.togglePin(idx, cap))
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                width: parent.width
                height: 16
                horizontalAlignment: Text.AlignHCenter
                text: m3TrayWin.barFull
                      ? m3Root.tr("Bar tray slots full (" + m3TrayWin.pinnedCount + "/" + m3TrayWin.maxSlots + ") · Unpin one first",
                                  "Thanh đã hết chỗ ghim (" + m3TrayWin.pinnedCount + "/" + m3TrayWin.maxSlots + ") · Gỡ bớt để ghim thêm")
                      : m3Root.tr("Drag bar icons to reorder · Pin (" + m3TrayWin.pinnedCount + "/" + m3TrayWin.maxSlots + ")",
                                  "Kéo icon trên thanh để đổi chỗ · Ghim (" + m3TrayWin.pinnedCount + "/" + m3TrayWin.maxSlots + ")")
                font.family: "Segoe UI"; font.pixelSize: 10
                color: m3TrayWin.barFull ? m3Root.colPrimary : m3Root.colOnLayer1
                opacity: m3TrayWin.barFull ? 0.95 : 0.68
            }
        }
    }
}
