import QtQuick
import Quickshell
import SekaiDesk

PanelWindow {
    id: m3PreviewWin
    required property var m3Root

    visible: !m3Root.fullscreenActive && m3Root.previewActive
    readonly property var wins: m3Root.previewWindows || []
    readonly property int winCount: wins.length
    readonly property bool isVertEdge: m3Root.dockEdge === "left" || m3Root.dockEdge === "right"
    readonly property int cardW: 224
    readonly property int cardH: 152
    readonly property int gap: 10
    readonly property int pad: 12
    readonly property int shownCount: Math.max(1, Math.min(4, winCount))

    readonly property int targetW: isVertEdge
        ? (cardW + pad * 2)
        : Math.min(m3Root.sw - 24, shownCount * cardW + (shownCount - 1) * gap + pad * 2)
    readonly property int targetH: isVertEdge
        ? Math.min(m3Root.sh - 48, shownCount * cardH + (shownCount - 1) * gap + pad * 2)
        : (cardH + pad * 2)
    readonly property int edgeOffset: m3Root.unifiedBarDock ? (m3Root.barThickness + 10) : 84

    readonly property int targetX: m3Root.dockEdge === "left"
        ? edgeOffset
        : (m3Root.dockEdge === "right"
           ? Math.max(12, m3Root.sw - targetW - edgeOffset)
           : Math.max(12, Math.min(m3Root.sw - targetW - 12, m3Root.previewAnchorX - Math.round(targetW * 0.5))))
    readonly property int targetY: m3Root.dockEdge === "top"
        ? edgeOffset
        : (m3Root.dockEdge === "bottom"
           ? Math.max(48, m3Root.sh - targetH - edgeOffset)
           : Math.max(16, Math.min(m3Root.sh - targetH - 16, m3Root.previewAnchorY - Math.round(targetH * 0.5))))

    function syncGeo() { setPanelGeometry(targetX, targetY, targetW, targetH) }

    x: targetX; y: targetY; width: targetW; height: targetH
    blurBehind: false
    color: "transparent"

    Component.onCompleted: syncGeo()
    onTargetXChanged: syncGeo()
    onTargetYChanged: syncGeo()
    onTargetWChanged: syncGeo()
    onTargetHChanged: syncGeo()
    onVisibleChanged: if (visible) syncGeo()

    Rectangle {
        id: m3PrevCard
        anchors.fill: parent
        radius: 22
        color: m3Root.colLayer1
        border.width: 1; border.color: m3Root.colLayer0Border

        HoverHandler {
            id: m3PrevCardHover
            onHoveredChanged: {
                m3Root.previewCardHovered = hovered
                if (hovered)
                    m3Root.keepDockPreviewOpen()
                else
                    m3Root.cancelDockPreviewSoon()
            }
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: m3PreviewWin.pad
            contentWidth: m3PrevGrid.implicitWidth
            contentHeight: m3PrevGrid.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Grid {
                id: m3PrevGrid
                columns: m3PreviewWin.isVertEdge ? 1 : Math.max(1, m3PreviewWin.winCount)
                spacing: m3PreviewWin.gap

                Repeater {
                    model: m3PreviewWin.wins
                    delegate: Rectangle {
                        id: prevTileCard
                        required property var modelData
                        width: m3PreviewWin.cardW
                        height: m3PreviewWin.cardH
                        radius: 16
                        color: m3Root.colLayer2
                        border.width: prevTileMa.containsMouse ? 1.5 : 1
                        border.color: prevTileMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer0Border
                        clip: true

                        Item {
                            id: prevTileHdr
                            anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                            anchors.margins: 8
                            height: 24

                            Text {
                                anchors.left: parent.left
                                anchors.right: prevHdrBtns.left; anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: prevTileCard.modelData.title || m3Root.previewAppName || m3Root.tr("Window", "Cửa sổ")
                                font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                color: m3Root.colOnLayer0
                                elide: Text.ElideRight
                            }

                            Row {
                                id: prevHdrBtns
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4

                                Rectangle {
                                    width: 20; height: 20; radius: 10
                                    color: prevMinMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer0
                                    Text {
                                        anchors.centerIn: parent
                                        text: "–"; font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                        color: m3Root.colOnLayer0
                                    }
                                    MouseArea {
                                        id: prevMinMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const h = prevTileCard.modelData.hwnd
                                            Qt.callLater(() => WindowTracker.minimizeHwnd(h))
                                        }
                                    }
                                }

                                Rectangle {
                                    width: 20; height: 20; radius: 10
                                    color: prevClsMa.containsMouse ? "#EF4444" : m3Root.colLayer0
                                    Text {
                                        anchors.centerIn: parent
                                        text: "×"; font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold
                                        color: prevClsMa.containsMouse ? "#FFFFFF" : m3Root.colOnLayer0
                                    }
                                    MouseArea {
                                        id: prevClsMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const h = prevTileCard.modelData.hwnd
                                            Qt.callLater(() => {
                                                WindowTracker.closeHwnd(h)
                                                m3Root.refreshDockPreview()
                                            })
                                        }
                                    }
                                }
                            }
                        }

                        DwmThumbnail {
                            anchors {
                                top: prevTileHdr.bottom; topMargin: 4
                                left: parent.left; right: parent.right; bottom: parent.bottom
                                margins: 6
                            }
                            sourceHwnd: prevTileCard.modelData.hwnd || 0
                            active: m3PreviewWin.visible
                        }

                        MouseArea {
                            id: prevTileMa
                            anchors {
                                top: prevTileHdr.bottom
                                left: parent.left; right: parent.right; bottom: parent.bottom
                            }
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                const h = prevTileCard.modelData.hwnd
                                const isMid = (mouse.button === Qt.MiddleButton)
                                Qt.callLater(() => {
                                    if (isMid) {
                                        WindowTracker.closeHwnd(h)
                                        m3Root.refreshDockPreview()
                                    } else {
                                        WindowTracker.activateHwnd(h)
                                        m3Root.closeDockPreview()
                                    }
                                })
                            }
                        }
                    }
                }
            }
        }
    }
}
