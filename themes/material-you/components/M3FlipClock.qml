import QtQuick
import SekaiDesk

Item {
    id: flipRoot
    required property var m3Root
    readonly property var wPal: m3Root.widgetPalette("flipClock")

    property int cfgRev: 0
    readonly property bool use24h: {
        const _r = cfgRev
        return ConfigStore.boolValue("m3.clock.flip.use24h", true)
    }
    readonly property bool showSecondsCard: {
        const _r = cfgRev
        return ConfigStore.boolValue("m3.clock.flip.showSeconds", false)
    }
    readonly property string flipTheme: {
        const _r = cfgRev
        return ConfigStore.stringValue("m3.clock.flip.theme", "m3")
    }

    width: showSecondsCard ? 464 : 344
    height: 152

    FontLoader {
        id: flipMetroFont
        source: m3Root.presetDirUrl !== "" ? (m3Root.presetDirUrl + "assets/fonts/Metropolis-SemiBold.otf") : ""
    }
    readonly property string numFontFamily: flipMetroFont.status === FontLoader.Ready ? flipMetroFont.name : "Segoe UI"

    readonly property color cardBgTop: !wPal.synced
                                       ? wPal.layer2
                                       : (flipTheme === "light"
                                          ? "#F8FAFC"
                                          : (flipTheme === "dark" ? "#1E2028" : wPal.layer2))
    readonly property color cardBgBot: !wPal.synced
                                       ? wPal.layer1
                                       : (flipTheme === "light"
                                          ? "#E2E8F0"
                                          : (flipTheme === "dark" ? "#15171E" : wPal.layer1))
    readonly property color cardBorder: !wPal.synced
                                        ? wPal.border
                                        : (flipTheme === "light"
                                           ? "#CBD5E1"
                                           : (flipTheme === "dark" ? "#2E3240" : wPal.border))
    readonly property color numInk: !wPal.synced
                                    ? wPal.accent
                                    : (flipTheme === "light"
                                       ? "#0F172A"
                                       : (flipTheme === "dark" ? "#F8FAFC" : wPal.primary))
    readonly property color seamInk: (wPal.synced && flipTheme === "light")
                                     ? Qt.rgba(0, 0, 0, 0.25)
                                     : Qt.rgba(0, 0, 0, 0.52)

    readonly property var dObj: m3Root.nowDate
    readonly property int h24: dObj.getHours()
    readonly property string hourStr: {
        if (use24h)
            return String(h24).padStart(2, "0")
        const h12 = (h24 % 12 === 0) ? 12 : (h24 % 12)
        return String(h12).padStart(2, "0")
    }
    readonly property string minStr: String(dObj.getMinutes()).padStart(2, "0")
    readonly property string secStr: String(dObj.getSeconds()).padStart(2, "0")
    readonly property string ampmStr: use24h ? "24H" : (h24 >= 12 ? "PM" : "AM")

    // Authentic mechanical split-flap card (top half folds down 90 deg -> bottom half unfolds)
    component FlipCard: Rectangle {
        id: card
        property string value: "00"
        property int cardW: 156
        property int cardH: 136
        property int digitSize: 80
        property string cornerLeftText: ""
        property string cornerRightText: ""

        property string prevValue: value
        property string currValue: value
        property bool initialized: false
        property real flipK: 1.0

        width: cardW
        height: cardH
        radius: Math.round(cardW * 0.14)
        color: "transparent"
        border.width: 1
        border.color: flipRoot.cardBorder
        clip: true

        function triggerFlip(fromStr, toStr) {
            prevValue = fromStr
            currValue = toStr
            flipSeq.restart()
        }

        Component.onCompleted: {
            initialized = true
            const n = parseInt(value, 10)
            const prev = isNaN(n) ? value : String((n + 59) % 60).padStart(2, "0")
            if (prev !== value)
                triggerFlip(prev, value)
        }

        onValueChanged: {
            if (!initialized) {
                currValue = value
                prevValue = value
                return
            }
            if (value !== currValue) {
                triggerFlip(currValue, value)
            }
        }

        SequentialAnimation {
            id: flipSeq
            PropertyAction { target: card; property: "flipK"; value: 0.0 }
            NumberAnimation {
                target: card; property: "flipK"
                from: 0.0; to: 0.5; duration: 155; easing.type: Easing.InCubic
            }
            NumberAnimation {
                target: card; property: "flipK"
                from: 0.5; to: 1.0; duration: 245; easing.type: Easing.OutBack; easing.overshoot: 1.15
            }
        }

        // 1. Static TOP half (shows incoming currValue)
        Item {
            x: 0; y: 0; width: card.cardW; height: card.cardH * 0.5
            clip: true
            Rectangle {
                width: card.cardW; height: card.cardH; radius: card.radius
                color: flipRoot.cardBgTop
                border.width: 1; border.color: flipRoot.cardBorder
                Text {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: 2
                    text: card.currValue
                    font.family: flipRoot.numFontFamily; font.pixelSize: card.digitSize; font.weight: Font.Bold
                    color: flipRoot.numInk
                }
            }
        }

        // 2. Static BOTTOM half (shows old prevValue until top flap crosses center seam)
        Item {
            x: 0; y: card.cardH * 0.5; width: card.cardW; height: card.cardH * 0.5
            clip: true
            Rectangle {
                y: -card.cardH * 0.5
                width: card.cardW; height: card.cardH; radius: card.radius
                color: flipRoot.cardBgBot
                border.width: 1; border.color: flipRoot.cardBorder
                Text {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: 2
                    text: card.flipK < 0.5 ? card.prevValue : card.currValue
                    font.family: flipRoot.numFontFamily; font.pixelSize: card.digitSize; font.weight: Font.Bold
                    color: flipRoot.numInk
                }
            }
        }

        // 3. Animated TOP flap folding down onto the center hinge (flipK: 0 -> 0.5)
        Item {
            visible: card.flipK < 0.5
            x: 0; y: 0; width: card.cardW; height: card.cardH * 0.5
            clip: true
            transform: Scale {
                yScale: Math.max(0.0, 1.0 - (card.flipK * 2.0))
                origin.x: card.cardW * 0.5
                origin.y: card.cardH * 0.5
            }
            Rectangle {
                width: card.cardW; height: card.cardH; radius: card.radius
                color: flipRoot.cardBgTop
                border.width: 1; border.color: flipRoot.cardBorder
                Text {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: 2
                    text: card.prevValue
                    font.family: flipRoot.numFontFamily; font.pixelSize: card.digitSize; font.weight: Font.Bold
                    color: flipRoot.numInk
                }
                Rectangle {
                    anchors.fill: parent; radius: card.radius
                    color: "#000000"
                    opacity: Math.min(0.45, card.flipK * 0.9)
                }
            }
        }

        // 4. Animated BOTTOM flap unfolding downward from center hinge (flipK: 0.5 -> 1.0)
        Item {
            visible: card.flipK >= 0.5 && card.flipK < 0.999
            x: 0; y: card.cardH * 0.5; width: card.cardW; height: card.cardH * 0.5
            clip: true
            transform: Scale {
                yScale: Math.max(0.0, Math.min(1.0, (card.flipK - 0.5) * 2.0))
                origin.x: card.cardW * 0.5
                origin.y: 0
            }
            Rectangle {
                y: -card.cardH * 0.5
                width: card.cardW; height: card.cardH; radius: card.radius
                color: flipRoot.cardBgBot
                border.width: 1; border.color: flipRoot.cardBorder
                Text {
                    anchors.centerIn: parent; anchors.verticalCenterOffset: 2
                    text: card.currValue
                    font.family: flipRoot.numFontFamily; font.pixelSize: card.digitSize; font.weight: Font.Bold
                    color: flipRoot.numInk
                }
                Rectangle {
                    anchors.fill: parent; radius: card.radius
                    color: "#000000"
                    opacity: Math.max(0.0, (1.0 - card.flipK) * 0.55)
                }
            }
        }

        // Split seam + mechanical side hinge notches
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.right: parent.right
            height: 2; color: flipRoot.seamInk
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 3
            width: 4; height: 10; radius: 2; color: flipRoot.cardBorder
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right; anchors.rightMargin: 3
            width: 4; height: 10; radius: 2; color: flipRoot.cardBorder
        }

        Text {
            visible: card.cornerLeftText !== ""
            anchors.left: parent.left; anchors.bottom: parent.bottom
            anchors.leftMargin: 12; anchors.bottomMargin: 9
            text: card.cornerLeftText
            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
            color: flipRoot.numInk; opacity: 0.72
        }
        Text {
            visible: card.cornerRightText !== ""
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.rightMargin: 12; anchors.bottomMargin: 9
            text: card.cornerRightText
            font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
            color: flipRoot.numInk; opacity: 0.70
        }
    }

    HoverHandler { id: flipHover }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4
        spacing: 12

        FlipCard {
            id: hourFlipCard
            value: flipRoot.hourStr
            cornerLeftText: flipRoot.ampmStr
        }

        FlipCard {
            id: minFlipCard
            value: flipRoot.minStr
            cornerRightText: flipRoot.showSecondsCard ? "" : (":" + flipRoot.secStr)
        }

        FlipCard {
            id: secFlipCard
            visible: flipRoot.showSecondsCard
            cardW: 108; cardH: 136; digitSize: 54
            value: flipRoot.secStr
            cornerRightText: "SEC"
        }
    }

    // Hover-only controls bar
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        height: 26
        width: flipCtrlRow.implicitWidth + 16
        radius: 13
        color: m3Root.colLayer1
        border.width: 1; border.color: m3Root.colLayer0Border
        opacity: flipHover.hovered ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Row {
            id: flipCtrlRow
            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                height: 20; width: 38; radius: 10
                color: flipFmtMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                Text {
                    anchors.centerIn: parent
                    text: flipRoot.use24h ? "24H" : "12H"
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: flipFmtMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                }
                MouseArea {
                    id: flipFmtMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ConfigStore.set("m3.clock.flip.use24h", !flipRoot.use24h)
                        flipRoot.cfgRev += 1
                    }
                }
            }

            Rectangle {
                height: 20; width: flipSecTxt.implicitWidth + 14; radius: 10
                color: flipRoot.showSecondsCard
                    ? m3Root.colPrimary
                    : (flipSecMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                Text {
                    id: flipSecTxt
                    anchors.centerIn: parent
                    text: flipRoot.showSecondsCard ? ":SS BẬT" : ":SS TẮT"
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: flipRoot.showSecondsCard ? m3Root.colOnPrimary : m3Root.colOnLayer0
                }
                MouseArea {
                    id: flipSecMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ConfigStore.set("m3.clock.flip.showSeconds", !flipRoot.showSecondsCard)
                        flipRoot.cfgRev += 1
                    }
                }
            }

            Rectangle {
                height: 20; width: flipThemeTxt.implicitWidth + 14; radius: 10
                color: flipThemeMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                Text {
                    id: flipThemeTxt
                    anchors.centerIn: parent
                    text: flipRoot.flipTheme === "m3" ? "M3 Tonal" : (flipRoot.flipTheme === "dark" ? "Classic Dark" : "Clean Light")
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.DemiBold
                    color: flipThemeMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0
                }
                MouseArea {
                    id: flipThemeMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const next = flipRoot.flipTheme === "m3" ? "dark" : (flipRoot.flipTheme === "dark" ? "light" : "m3")
                        ConfigStore.set("m3.clock.flip.theme", next)
                        flipRoot.cfgRev += 1
                    }
                }
            }

            Rectangle {
                height: 20; width: 42; radius: 10
                color: flipDemoMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                Text {
                    anchors.centerIn: parent
                    text: "Lật"
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: flipDemoMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0
                }
                MouseArea {
                    id: flipDemoMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        hourFlipCard.triggerFlip(flipRoot.hourStr, flipRoot.hourStr)
                        minFlipCard.triggerFlip(flipRoot.minStr, flipRoot.minStr)
                    }
                }
            }
        }
    }
}
