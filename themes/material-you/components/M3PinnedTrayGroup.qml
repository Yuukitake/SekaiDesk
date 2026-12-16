import QtQuick
import SekaiDesk

Rectangle {
    id: root
    required property var m3Root
    property bool vertical: false
    property int slotSize: 22
    property int iconSize: 14
    property int maxSlots: 8
    property int fixedWidth: 0
    property color pillColor: Qt.rgba(m3Root.colSurfaceVariant.r, m3Root.colSurfaceVariant.g, m3Root.colSurfaceVariant.b, 0.72)

    readonly property var visiblePinned: {
        const list = TrayService.pinnedItems || []
        const cap = Math.max(0, maxSlots)
        return list.length > cap ? list.slice(0, cap) : list
    }
    readonly property int cnt: visiblePinned.length
    readonly property int cols: vertical ? 1 : Math.max(1, cnt)
    readonly property int rows: vertical ? Math.max(1, cnt) : 1
    readonly property int colGap: vertical ? 0 : 3
    readonly property int rowGap: vertical ? 3 : 0
    readonly property int stepX: slotSize + colGap
    readonly property int stepY: slotSize + rowGap
    readonly property int contentW: cnt > 0 ? (cols * slotSize + Math.max(0, cols - 1) * colGap) : 0
    readonly property int contentH: cnt > 0 ? (rows * slotSize + Math.max(0, rows - 1) * rowGap) : 0

    property int dragFromIdx: -1
    property int dragToIdx: -1
    property real dragStartX: 0
    property real dragStartY: 0
    property real dragBaseX: 0
    property real dragBaseY: 0
    property real dragDx: 0
    property real dragDy: 0
    property bool dragActive: false

    function resetDrag() {
        dragFromIdx = -1
        dragToIdx = -1
        dragDx = 0
        dragDy = 0
        dragActive = false
    }

    visible: cnt > 0
    width: fixedWidth > 0 ? fixedWidth : (contentW + 8)
    height: vertical ? (contentH + 8) : (slotSize + 4)
    radius: Math.round((vertical ? width : height) * 0.5)
    color: pillColor

    Item {
        id: trayCanvas
        anchors.centerIn: parent
        width: root.contentW
        height: root.contentH

        Repeater {
            model: root.visiblePinned
            delegate: Rectangle {
                id: slotItem
                required property var modelData
                required property int index

                readonly property bool isDraggingThis: root.dragActive && root.dragFromIdx === index
                readonly property int shiftedIdx: {
                    if (!root.dragActive || root.dragFromIdx < 0 || isDraggingThis)
                        return index
                    const fromI = root.dragFromIdx
                    const toI = root.dragToIdx
                    if (fromI < toI && index > fromI && index <= toI)
                        return index - 1
                    if (fromI > toI && index < fromI && index >= toI)
                        return index + 1
                    return index
                }
                readonly property real restX: (shiftedIdx % root.cols) * root.stepX
                readonly property real restY: Math.floor(shiftedIdx / root.cols) * root.stepY

                width: root.slotSize
                height: root.slotSize
                x: isDraggingThis ? Math.max(-4, Math.min(trayCanvas.width - width + 4, root.dragBaseX + root.dragDx)) : restX
                y: isDraggingThis ? Math.max(-4, Math.min(trayCanvas.height - height + 4, root.dragBaseY + root.dragDy)) : restY
                z: isDraggingThis ? 20 : (pinMa.containsMouse ? 5 : 1)
                scale: isDraggingThis ? 1.16 : 1.0
                radius: Math.round(root.slotSize * 0.42)
                color: isDraggingThis || pinMa.containsMouse ? m3Root.colPrimaryContainer : "transparent"

                Behavior on x { enabled: !slotItem.isDraggingThis; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: !slotItem.isDraggingThis; NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }

                Image {
                    anchors.centerIn: parent
                    width: root.iconSize
                    height: root.iconSize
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
                    width: 6
                    height: 6
                    radius: 3
                    color: m3Root.colPrimary
                }

                MouseArea {
                    id: pinMa
                    anchors.fill: parent
                    hoverEnabled: true
                    preventStealing: root.dragActive
                    cursorShape: slotItem.isDraggingThis ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                    onPressed: mouse => {
                        if (mouse.button === Qt.LeftButton) {
                            const pt = slotItem.mapToItem(trayCanvas, mouse.x, mouse.y)
                            root.dragFromIdx = index
                            root.dragToIdx = index
                            root.dragStartX = pt.x
                            root.dragStartY = pt.y
                            root.dragBaseX = slotItem.restX
                            root.dragBaseY = slotItem.restY
                            root.dragDx = 0
                            root.dragDy = 0
                            root.dragActive = false
                        }
                    }

                    onPositionChanged: mouse => {
                        if (root.dragFromIdx === index && (mouse.buttons & Qt.LeftButton)) {
                            const pt = slotItem.mapToItem(trayCanvas, mouse.x, mouse.y)
                            const dx = pt.x - root.dragStartX
                            const dy = pt.y - root.dragStartY
                            if (!root.dragActive && (dx * dx + dy * dy) > 25)
                                root.dragActive = true
                            if (root.dragActive) {
                                root.dragDx = dx
                                root.dragDy = dy
                                const cx = Math.max(0, Math.min(trayCanvas.width, root.dragBaseX + dx + root.slotSize * 0.5))
                                const cy = Math.max(0, Math.min(trayCanvas.height, root.dragBaseY + dy + root.slotSize * 0.5))
                                const hoverCol = Math.max(0, Math.min(root.cols - 1, Math.floor(cx / root.stepX)))
                                const hoverRow = Math.max(0, Math.min(root.rows - 1, Math.floor(cy / root.stepY)))
                                root.dragToIdx = Math.max(0, Math.min(root.cnt - 1, hoverRow * root.cols + hoverCol))
                            }
                        }
                    }

                    onReleased: mouse => {
                        const idx = modelData.index
                        const key = modelData.pinKey || ""
                        if (mouse.button === Qt.MiddleButton) {
                            root.resetDrag()
                            Qt.callLater(() => TrayService.setPinned(key, false, -1))
                            return
                        }
                        if (mouse.button === Qt.RightButton) {
                            root.resetDrag()
                            Qt.callLater(() => TrayService.activateItem(idx, true))
                            return
                        }
                        if (mouse.button === Qt.LeftButton) {
                            const wasDrag = root.dragActive
                            const fromI = root.dragFromIdx
                            const toI = root.dragToIdx
                            root.resetDrag()
                            if (wasDrag) {
                                if (fromI >= 0 && toI >= 0 && fromI !== toI)
                                    Qt.callLater(() => TrayService.reorderPinned(fromI, toI))
                            } else {
                                Qt.callLater(() => TrayService.activateItem(idx, false))
                            }
                        }
                    }

                    onCanceled: {
                        if (root.dragFromIdx === index)
                            root.resetDrag()
                    }
                }
            }
        }
    }
}
