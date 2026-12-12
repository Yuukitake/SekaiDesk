import QtQuick
import SekaiDesk

Item {
    id: flipRoot
    required property var m3Root
    readonly property var wPal: m3Root.widgetPalette("flipClock")
    width: 344
    height: 152

    property int cfgRev: 0
    readonly property bool use24h: {
        const _r = cfgRev
        return ConfigStore.boolValue("m3.clock.flip.use24h", true)
    }
    readonly property string flipTheme: {
        const _r = cfgRev
        return ConfigStore.stringValue("m3.clock.flip.theme", "m3")
    }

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
                                     ? Qt.rgba(0, 0, 0, 0.22)
                                     : Qt.rgba(0, 0, 0, 0.48)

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

    property string lastHourSeen: ""
    property string lastMinSeen: ""
    property real hourPulse: 1.0
    property real minPulse: 1.0

    onHourStrChanged: {
        if (lastHourSeen !== "" && lastHourSeen !== hourStr)
            hourFlipAnim.restart()
        lastHourSeen = hourStr
    }
    onMinStrChanged: {
        if (lastMinSeen !== "" && lastMinSeen !== minStr)
            minFlipAnim.restart()
        lastMinSeen = minStr
    }

    SequentialAnimation {
        id: hourFlipAnim
        NumberAnimation { target: flipRoot; property: "hourPulse"; to: 0.86; duration: 95; easing.type: Easing.InQuad }
        NumberAnimation { target: flipRoot; property: "hourPulse"; to: 1.0; duration: 185; easing.type: Easing.OutBack }
    }
    SequentialAnimation {
        id: minFlipAnim
        NumberAnimation { target: flipRoot; property: "minPulse"; to: 0.86; duration: 95; easing.type: Easing.InQuad }
        NumberAnimation { target: flipRoot; property: "minPulse"; to: 1.0; duration: 185; easing.type: Easing.OutBack }
    }

    HoverHandler { id: flipHover }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4
        spacing: 12

        // HOUR SPLIT-FLAP CARD
        Rectangle {
            width: 156; height: 136; radius: 22
            border.width: 1; border.color: flipRoot.cardBorder
            transform: Scale { yScale: flipRoot.hourPulse; origin.x: 78; origin.y: 68 }
            gradient: Gradient {
                GradientStop { position: 0.0; color: flipRoot.cardBgTop }
                GradientStop { position: 0.49; color: flipRoot.cardBgTop }
                GradientStop { position: 0.51; color: flipRoot.cardBgBot }
                GradientStop { position: 1.0; color: flipRoot.cardBgBot }
            }

            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 2
                text: flipRoot.hourStr
                font.family: flipRoot.numFontFamily
                font.pixelSize: 80
                font.weight: Font.Bold
                color: flipRoot.numInk
            }

            // Center mechanical split seam + hinge notches
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.right: parent.right
                height: 2.5
                color: flipRoot.seamInk
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.leftMargin: 3
                width: 4; height: 10; radius: 2
                color: flipRoot.cardBorder
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right; anchors.rightMargin: 3
                width: 4; height: 10; radius: 2
                color: flipRoot.cardBorder
            }

            // AM/PM / 24H pill tag
            Text {
                anchors.left: parent.left; anchors.bottom: parent.bottom
                anchors.leftMargin: 12; anchors.bottomMargin: 9
                text: flipRoot.ampmStr
                font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                color: flipRoot.numInk; opacity: 0.72
            }
        }

        // MINUTE SPLIT-FLAP CARD
        Rectangle {
            width: 156; height: 136; radius: 22
            border.width: 1; border.color: flipRoot.cardBorder
            transform: Scale { yScale: flipRoot.minPulse; origin.x: 78; origin.y: 68 }
            gradient: Gradient {
                GradientStop { position: 0.0; color: flipRoot.cardBgTop }
                GradientStop { position: 0.49; color: flipRoot.cardBgTop }
                GradientStop { position: 0.51; color: flipRoot.cardBgBot }
                GradientStop { position: 1.0; color: flipRoot.cardBgBot }
            }

            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 2
                text: flipRoot.minStr
                font.family: flipRoot.numFontFamily
                font.pixelSize: 80
                font.weight: Font.Bold
                color: flipRoot.numInk
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.right: parent.right
                height: 2.5
                color: flipRoot.seamInk
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.leftMargin: 3
                width: 4; height: 10; radius: 2
                color: flipRoot.cardBorder
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right; anchors.rightMargin: 3
                width: 4; height: 10; radius: 2
                color: flipRoot.cardBorder
            }

            // Live seconds corner badge
            Text {
                anchors.right: parent.right; anchors.bottom: parent.bottom
                anchors.rightMargin: 12; anchors.bottomMargin: 9
                text: ":" + flipRoot.secStr
                font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                color: flipRoot.numInk; opacity: 0.68
            }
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
        }
    }
}
