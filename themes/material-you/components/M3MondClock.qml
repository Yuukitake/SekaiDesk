import QtQuick
import SekaiDesk

Item {
    id: mondRoot
    required property var m3Root
    readonly property var wPal: m3Root.widgetPalette("mondClock")
    width: 540
    height: 156

    property int cfgRev: 0
    readonly property bool use24h: {
        const _r = cfgRev
        return ConfigStore.boolValue("m3.clock.mond.use24h", true)
    }
    readonly property string inkMode: {
        const _r = cfgRev
        return ConfigStore.stringValue("m3.clock.mond.ink", "auto")
    }

    readonly property color deepTintedInk: Qt.hsla(m3Root.seedHue, Math.min(0.62, Math.max(0.32, m3Root.seedSat)), 0.22, 1.0)
    readonly property color deepSubInk: Qt.hsla(m3Root.seedHue, Math.min(0.50, m3Root.seedSat), 0.30, 0.92)
    readonly property color brightSubInk: Qt.hsla(m3Root.seedHue, m3Root.seedSat * 0.45, 0.90, 0.92)

    readonly property color mainInk: !wPal.synced
                                     ? wPal.accent
                                     : (inkMode === "auto"
                                        ? (m3Root.wallpaperIsDark ? wPal.primary : deepTintedInk)
                                        : (inkMode === "accent"
                                           ? wPal.primary
                                           : (inkMode === "dark" ? deepTintedInk : "#FFFFFF")))
    readonly property color subInk: !wPal.synced
                                    ? Qt.rgba(wPal.accent.r, wPal.accent.g, wPal.accent.b, 0.86)
                                    : (inkMode === "auto"
                                       ? (m3Root.wallpaperIsDark ? brightSubInk : deepSubInk)
                                       : (inkMode === "accent"
                                          ? brightSubInk
                                          : (inkMode === "dark" ? deepSubInk : "#F8FAFC")))
    readonly property color shadowInk: !wPal.synced
                                       ? (wPal.accent.hslLightness < 0.35 ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.58))
                                       : (inkMode === "auto"
                                          ? (m3Root.wallpaperIsDark ? Qt.rgba(0, 0, 0, 0.58) : Qt.rgba(1, 1, 1, 0.55))
                                          : (inkMode === "accent"
                                             ? Qt.rgba(0, 0, 0, 0.65)
                                             : (inkMode === "dark" ? Qt.rgba(1, 1, 1, 0.50) : Qt.rgba(0, 0, 0, 0.55))))

    FontLoader {
        id: mondAnuratiFont
        source: m3Root.presetDirUrl !== "" ? (m3Root.presetDirUrl + "assets/fonts/Anurati.otf") : ""
    }
    FontLoader {
        id: mondQuicksandFont
        source: m3Root.presetDirUrl !== "" ? (m3Root.presetDirUrl + "assets/fonts/Quicksand.otf") : ""
    }

    readonly property string dayFontFamily: mondAnuratiFont.status === FontLoader.Ready ? mondAnuratiFont.name : "Segoe UI"
    readonly property string bodyFontFamily: mondQuicksandFont.status === FontLoader.Ready ? mondQuicksandFont.name : "Segoe UI"

    readonly property var dObj: m3Root.nowDate
    readonly property var weekNames: ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
    readonly property var monthNames: ["JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"]

    readonly property string dayStr: weekNames[dObj.getDay()]
    readonly property string dateStr: {
        const dd = String(dObj.getDate()).padStart(2, "0")
        const mm = monthNames[dObj.getMonth()]
        const yy = dObj.getFullYear()
        return dd + "  " + mm + ",  " + yy + "."
    }
    readonly property string timeStr: {
        const h24 = dObj.getHours()
        const mins = String(dObj.getMinutes()).padStart(2, "0")
        if (use24h) {
            const hh = String(h24).padStart(2, "0")
            return "- " + hh + ":" + mins + " -"
        }
        const ap = h24 >= 12 ? "PM" : "AM"
        const h12 = (h24 % 12 === 0) ? 12 : (h24 % 12)
        return "- " + String(h12).padStart(2, "0") + ":" + mins + " " + ap + " -"
    }

    HoverHandler { id: mondHover }

    // Day shadow + Anurati spaced weekday
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 8
        text: mondRoot.dayStr
        font.family: mondRoot.dayFontFamily
        font.pixelSize: 44
        font.letterSpacing: 13
        color: mondRoot.shadowInk
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 6
        text: mondRoot.dayStr
        font.family: mondRoot.dayFontFamily
        font.pixelSize: 44
        font.letterSpacing: 13
        color: mondRoot.mainInk
    }

    // Date shadow + Quicksand date
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 74
        text: mondRoot.dateStr
        font.family: mondRoot.bodyFontFamily
        font.pixelSize: 15
        font.letterSpacing: 3
        color: mondRoot.shadowInk
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 73
        text: mondRoot.dateStr
        font.family: mondRoot.bodyFontFamily
        font.pixelSize: 15
        font.letterSpacing: 3
        color: mondRoot.subInk
    }

    // Time shadow + - HH:MM -
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 102
        text: mondRoot.timeStr
        font.family: mondRoot.bodyFontFamily
        font.pixelSize: 15
        font.letterSpacing: 2.2
        color: mondRoot.shadowInk
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 101
        text: mondRoot.timeStr
        font.family: mondRoot.bodyFontFamily
        font.pixelSize: 15
        font.letterSpacing: 2.2
        color: mondRoot.subInk
    }

    // Hover-only quick controls (hidden completely when unhovered)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 126
        height: 26
        width: mondCtrlRow.implicitWidth + 16
        radius: 13
        color: m3Root.colLayer1
        border.width: 1; border.color: m3Root.colLayer0Border
        opacity: mondHover.hovered ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Row {
            id: mondCtrlRow
            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                height: 20; width: 38; radius: 10
                color: mondFmtMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                Text {
                    anchors.centerIn: parent
                    text: mondRoot.use24h ? "24H" : "12H"
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: mondFmtMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                }
                MouseArea {
                    id: mondFmtMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ConfigStore.set("m3.clock.mond.use24h", !mondRoot.use24h)
                        mondRoot.cfgRev += 1
                    }
                }
            }

            Rectangle {
                height: 20; width: mondInkTxt.implicitWidth + 14; radius: 10
                color: mondInkMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                Text {
                    id: mondInkTxt
                    anchors.centerIn: parent
                    text: mondRoot.inkMode === "auto"
                          ? "Auto"
                          : (mondRoot.inkMode === "accent" ? "Accent" : (mondRoot.inkMode === "dark" ? "Dark" : "Light"))
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.DemiBold
                    color: mondInkMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0
                }
                MouseArea {
                    id: mondInkMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const next = mondRoot.inkMode === "auto" ? "accent"
                                   : (mondRoot.inkMode === "accent" ? "dark"
                                   : (mondRoot.inkMode === "dark" ? "light" : "auto"))
                        ConfigStore.set("m3.clock.mond.ink", next)
                        mondRoot.cfgRev += 1
                    }
                }
            }
        }
    }
}
