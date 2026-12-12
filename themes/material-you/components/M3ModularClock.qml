import QtQuick
import SekaiDesk

Item {
    id: modRoot
    required property var m3Root
    readonly property var wPal: m3Root.widgetPalette("modularClock")
    width: 400
    height: 224

    property int cfgRev: 0
    readonly property string styleKey: {
        const _r = cfgRev
        return ConfigStore.stringValue("m3.clock.modular.style", "smart")
    }
    readonly property bool use24h: {
        const _r = cfgRev
        return ConfigStore.boolValue("m3.clock.modular.use24h", true)
    }
    readonly property bool glassMode: {
        const _r = cfgRev
        return ConfigStore.boolValue("m3.clock.modular.glass", false)
    }

    FontLoader {
        id: modMetroBold
        source: m3Root.presetDirUrl !== "" ? (m3Root.presetDirUrl + "assets/fonts/Metropolis-SemiBold.otf") : ""
    }
    FontLoader {
        id: modMetroLight
        source: m3Root.presetDirUrl !== "" ? (m3Root.presetDirUrl + "assets/fonts/Metropolis-Light.otf") : ""
    }
    readonly property string boldFontFamily: modMetroBold.status === FontLoader.Ready ? modMetroBold.name : "Segoe UI"
    readonly property string lightFontFamily: modMetroLight.status === FontLoader.Ready ? modMetroLight.name : "Segoe UI"

    readonly property var dObj: m3Root.nowDate
    readonly property int h24: dObj.getHours()
    readonly property int mInt: dObj.getMinutes()
    readonly property int sInt: dObj.getSeconds()
    readonly property string hourStr: {
        if (use24h)
            return String(h24).padStart(2, "0")
        const h12 = (h24 % 12 === 0) ? 12 : (h24 % 12)
        return String(h12).padStart(2, "0")
    }
    readonly property string minStr: String(mInt).padStart(2, "0")
    readonly property string secStr: String(sInt).padStart(2, "0")

    readonly property var dayFullNames: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    readonly property var monthFullNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property string fullDateStr: dayFullNames[dObj.getDay()] + ", " + monthFullNames[dObj.getMonth()] + " " + dObj.getDate()

    // Word clock mappings matching ModularClocks Text.inc
    readonly property var onesWords: ["", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]
    readonly property var teensWords: ["Ten", "Eleven", "Twelve", "Thirteen", "Fourteen", "Fifteen", "Sixteen", "Seventeen", "Eighteen", "Nineteen"]
    readonly property var tensWords: ["", "", "Twenty", "Thirty", "Forty", "Fifty"]

    readonly property string wordHourStr: {
        const h12 = (h24 % 12 === 0) ? 12 : (h24 % 12)
        if (h12 <= 9) return onesWords[h12]
        return teensWords[h12 - 10]
    }
    readonly property string wordMinHead: {
        if (mInt === 0) return "O'Clock"
        if (mInt < 10) return "Oh " + onesWords[mInt]
        if (mInt < 20) return teensWords[mInt - 10]
        return tensWords[Math.floor(mInt / 10)]
    }
    readonly property string wordMinTail: {
        if (mInt < 20 || (mInt % 10) === 0) return ""
        return onesWords[mInt % 10]
    }

    readonly property bool lightFloating: !glassMode && wPal.synced && !m3Root.wallpaperIsDark
    readonly property color mainInk: glassMode
                                     ? (!wPal.synced ? wPal.accent : wPal.onLayer0)
                                     : (!wPal.synced
                                        ? wPal.accent
                                        : (!m3Root.wallpaperIsDark
                                           ? Qt.hsla(m3Root.seedHue, Math.min(0.62, Math.max(0.32, m3Root.seedSat)), 0.22, 1.0)
                                           : "#FFFFFF"))
    readonly property color dimInk: glassMode
                                    ? (!wPal.synced ? Qt.rgba(wPal.accent.r, wPal.accent.g, wPal.accent.b, 0.78) : wPal.onLayer1)
                                    : (!wPal.synced
                                       ? Qt.rgba(wPal.accent.r, wPal.accent.g, wPal.accent.b, 0.82)
                                       : (!m3Root.wallpaperIsDark
                                          ? Qt.hsla(m3Root.seedHue, Math.min(0.48, m3Root.seedSat), 0.32, 0.90)
                                          : Qt.rgba(1, 1, 1, 0.78)))
    readonly property color accentInk: glassMode
                                       ? wPal.primary
                                       : (!wPal.synced
                                          ? wPal.accent
                                          : (!m3Root.wallpaperIsDark
                                             ? Qt.hsla(m3Root.seedHue, Math.min(0.75, Math.max(0.45, m3Root.seedSat)), 0.34, 1.0)
                                             : wPal.primary))
    readonly property color floatShadowInk: lightFloating ? Qt.rgba(1, 1, 1, 0.48) : Qt.rgba(0, 0, 0, 0.45)

    Connections {
        target: m3Root
        function onColorRevChanged() {
            if (modGraphCanvas.visible)
                modGraphCanvas.requestPaint()
            if (modMeasureCanvas.visible)
                modMeasureCanvas.requestPaint()
        }
        function onWallpaperIsDarkChanged() {
            if (modGraphCanvas.visible)
                modGraphCanvas.requestPaint()
        }
    }

    onSIntChanged: {
        if (styleKey === "graph" && modGraphCanvas.visible)
            modGraphCanvas.requestPaint()
        if (styleKey === "measure" && modMeasureCanvas.visible)
            modMeasureCanvas.requestPaint()
    }
    onStyleKeyChanged: {
        if (styleKey === "graph")
            Qt.callLater(() => modGraphCanvas.requestPaint())
        if (styleKey === "measure")
            Qt.callLater(() => modMeasureCanvas.requestPaint())
    }

    HoverHandler { id: modHover }

    // Optional frosted surface card when Glass mode is enabled
    Rectangle {
        anchors.fill: parent
        radius: 28
        visible: modRoot.glassMode
        color: Qt.rgba(modRoot.wPal.layer1.r, modRoot.wPal.layer1.g, modRoot.wPal.layer1.b, 0.78)
        border.width: 1; border.color: modRoot.wPal.border
    }

    // -------------------------------------------------------------------------
    // STYLE 1: Center.inc (Stacked Giant HH / MM)
    // -------------------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: modRoot.styleKey === "center"

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -6
            spacing: -18

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: modRoot.hourStr
                font.family: modRoot.boldFontFamily
                font.pixelSize: 88
                font.weight: Font.Bold
                color: modRoot.mainInk
                style: modRoot.glassMode ? Text.Normal : Text.Raised
                styleColor: modRoot.floatShadowInk
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: modRoot.minStr
                font.family: modRoot.boldFontFamily
                font.pixelSize: 88
                font.weight: Font.Bold
                color: modRoot.accentInk
                style: modRoot.glassMode ? Text.Normal : Text.Raised
                styleColor: modRoot.floatShadowInk
            }
        }
    }

    // -------------------------------------------------------------------------
    // STYLE 2: Smart.inc (Time + Live Weather + Full Date)
    // -------------------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: modRoot.styleKey === "smart"

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -8
            spacing: 4

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: (modRoot.use24h ? modRoot.hourStr : String(Number(modRoot.hourStr))) + ":" + modRoot.minStr
                font.family: modRoot.boldFontFamily
                font.pixelSize: 64
                font.weight: Font.Bold
                color: modRoot.mainInk
                style: modRoot.glassMode ? Text.Normal : Text.Raised
                styleColor: modRoot.floatShadowInk
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: m3Root.iconFontName; font.pixelSize: 20
                    text: m3Root.hasSymbols ? "partly_cloudy_day" : "☁"
                    color: modRoot.accentInk
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (WeatherService.temperature !== undefined ? Math.round(WeatherService.temperature) : "--") + "\u00B0C"
                          + (WeatherService.condition ? ("  \u00B7  " + WeatherService.condition) : "")
                    font.family: modRoot.boldFontFamily
                    font.pixelSize: 16
                    color: modRoot.mainInk
                    style: modRoot.glassMode ? Text.Normal : Text.Raised
                    styleColor: modRoot.floatShadowInk
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: modRoot.fullDateStr
                font.family: modRoot.lightFontFamily
                font.pixelSize: 15
                color: modRoot.dimInk
                style: modRoot.glassMode ? Text.Normal : Text.Raised
                styleColor: modRoot.floatShadowInk
            }
        }
    }

    // -------------------------------------------------------------------------
    // STYLE 3: Text.inc (Typographic English Word Clock)
    // -------------------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: modRoot.styleKey === "text"

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -8
            width: parent.width - 40
            spacing: -4

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignLeft
                text: modRoot.wordHourStr
                font.family: modRoot.boldFontFamily
                font.pixelSize: 42
                font.weight: Font.Bold
                color: modRoot.mainInk
                style: modRoot.glassMode ? Text.Normal : Text.Raised
                styleColor: modRoot.floatShadowInk
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignLeft
                text: modRoot.wordMinHead
                font.family: modRoot.boldFontFamily
                font.pixelSize: 42
                font.weight: Font.Bold
                color: modRoot.accentInk
                style: modRoot.glassMode ? Text.Normal : Text.Raised
                styleColor: modRoot.floatShadowInk
            }
            Text {
                visible: modRoot.wordMinTail !== ""
                width: parent.width
                horizontalAlignment: Text.AlignLeft
                text: modRoot.wordMinTail
                font.family: modRoot.lightFontFamily
                font.pixelSize: 38
                color: modRoot.dimInk
                style: modRoot.glassMode ? Text.Normal : Text.Raised
                styleColor: modRoot.floatShadowInk
            }
        }
    }

    // -------------------------------------------------------------------------
    // STYLE 4: Graph.inc (3-Node Time Polyline Graph + HH / MM / SS)
    // -------------------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: modRoot.styleKey === "graph"

        readonly property real x0: width * 0.20
        readonly property real x1: width * 0.50
        readonly property real x2: width * 0.80
        readonly property real yTop: 28
        readonly property real yBot: height - 56
        readonly property real ySpan: Math.max(10, yBot - yTop)
        readonly property real yh: yBot - ySpan * (modRoot.h24 / 23.0)
        readonly property real ym: yBot - ySpan * (modRoot.mInt / 59.0)
        readonly property real ys: yBot - ySpan * (modRoot.sInt / 59.0)

        Canvas {
            id: modGraphCanvas
            anchors.fill: parent
            antialiasing: true
            onPaint: {
                if (!modRoot.visible || modRoot.styleKey !== "graph")
                    return
                const ctx = getContext("2d")
                ctx.clearRect(0, 0, width, height)
                const p = parent

                // Guide baseline lines
                ctx.save()
                ctx.strokeStyle = modRoot.dimInk
                ctx.globalAlpha = 0.20
                ctx.lineWidth = 1.5
                for (let k = 0; k < 3; ++k) {
                    const gx = (k === 0 ? p.x0 : (k === 1 ? p.x1 : p.x2))
                    ctx.beginPath()
                    ctx.moveTo(gx, p.yTop)
                    ctx.lineTo(gx, p.yBot)
                    ctx.stroke()
                }
                ctx.restore()

                // Connected polyline
                ctx.save()
                ctx.strokeStyle = modRoot.accentInk
                ctx.lineWidth = 4
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.globalAlpha = 0.85
                ctx.beginPath()
                ctx.moveTo(p.x0, p.yh)
                ctx.lineTo(p.x1, p.ym)
                ctx.lineTo(p.x2, p.ys)
                ctx.stroke()
                ctx.restore()

                // Vertex circles
                const pts = [
                    { x: p.x0, y: p.yh },
                    { x: p.x1, y: p.ym },
                    { x: p.x2, y: p.ys }
                ]
                for (let i = 0; i < pts.length; ++i) {
                    ctx.save()
                    ctx.fillStyle = modRoot.accentInk
                    ctx.beginPath()
                    ctx.arc(pts[i].x, pts[i].y, 6.5, 0, Math.PI * 2)
                    ctx.fill()
                    ctx.fillStyle = modRoot.wPal.layer0
                    ctx.beginPath()
                    ctx.arc(pts[i].x, pts[i].y, 2.8, 0, Math.PI * 2)
                    ctx.fill()
                    ctx.restore()
                }
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -6
            spacing: 42

            Column {
                spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modRoot.hourStr
                    font.family: modRoot.boldFontFamily; font.pixelSize: 46; font.weight: Font.Bold
                    color: modRoot.mainInk
                    style: modRoot.glassMode ? Text.Normal : Text.Raised; styleColor: modRoot.floatShadowInk
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "HR"; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: modRoot.accentInk
                }
            }
            Column {
                spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modRoot.minStr
                    font.family: modRoot.boldFontFamily; font.pixelSize: 46; font.weight: Font.Bold
                    color: modRoot.mainInk
                    style: modRoot.glassMode ? Text.Normal : Text.Raised; styleColor: modRoot.floatShadowInk
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "MIN"; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: modRoot.accentInk
                }
            }
            Column {
                spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modRoot.secStr
                    font.family: modRoot.lightFontFamily; font.pixelSize: 46
                    color: modRoot.dimInk
                    style: modRoot.glassMode ? Text.Normal : Text.Raised; styleColor: modRoot.floatShadowInk
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "SEC"; font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: modRoot.dimInk
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // STYLE 5: Measure.inc (Moving Precision Ruler Capsule + HH:MM)
    // -------------------------------------------------------------------------
    Item {
        anchors.fill: parent
        visible: modRoot.styleKey === "measure"

        Rectangle {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -8
            width: 344; height: 146; radius: 34
            color: Qt.rgba(modRoot.wPal.layer1.r, modRoot.wPal.layer1.g, modRoot.wPal.layer1.b, 0.72)
            border.width: 2; border.color: modRoot.wPal.primary
            clip: true

            Canvas {
                id: modMeasureCanvas
                anchors.fill: parent
                onPaint: {
                    if (!modRoot.visible || modRoot.styleKey !== "measure")
                        return
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    const step = 14
                    const offset = (modRoot.sInt % 5) * (step / 5.0)
                    ctx.save()
                    ctx.strokeStyle = modRoot.wPal.primary
                    let idx = 0
                    for (let tx = 16 - offset; tx < width - 12; tx += step) {
                        const major = (idx % 5 === 0)
                        ctx.globalAlpha = major ? 0.55 : 0.25
                        ctx.lineWidth = major ? 2 : 1.2
                        const tickH = major ? 16 : 9
                        // Top ruler ticks
                        ctx.beginPath()
                        ctx.moveTo(tx, 6)
                        ctx.lineTo(tx, 6 + tickH)
                        ctx.stroke()
                        // Bottom ruler ticks
                        ctx.beginPath()
                        ctx.moveTo(tx, height - 6)
                        ctx.lineTo(tx, height - 6 - tickH)
                        ctx.stroke()
                        idx++
                    }
                    ctx.restore()
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modRoot.hourStr + ":" + modRoot.minStr
                    font.family: modRoot.boldFontFamily
                    font.pixelSize: 56
                    font.weight: Font.Bold
                    color: modRoot.wPal.onLayer0
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34; height: 24; radius: 12
                    color: modRoot.wPal.primaryContainer
                    Text {
                        anchors.centerIn: parent
                        text: modRoot.secStr
                        font.family: modRoot.boldFontFamily
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: modRoot.wPal.primary
                    }
                }
            }
        }
    }

    // Hover-only style switcher pill strip
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        height: 28
        width: Math.min(parent.width - 8, modCtrlRow.implicitWidth + 14)
        radius: 14
        color: m3Root.colLayer1
        border.width: 1; border.color: m3Root.colLayer0Border
        opacity: modHover.hovered ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        Row {
            id: modCtrlRow
            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: [
                    { k: "center",  lbl: "Center" },
                    { k: "smart",   lbl: "Smart" },
                    { k: "text",    lbl: "Text" },
                    { k: "graph",   lbl: "Graph" },
                    { k: "measure", lbl: "Measure" }
                ]
                delegate: Rectangle {
                    id: modStylePill
                    required property var modelData
                    readonly property bool activePill: modRoot.styleKey === modelData.k
                    height: 20; width: modPillTxt.implicitWidth + 11; radius: 10
                    color: activePill ? m3Root.colPrimary : (modPillMa.containsMouse ? m3Root.colPrimaryContainer : "transparent")
                    Text {
                        id: modPillTxt
                        anchors.centerIn: parent
                        text: modStylePill.modelData.lbl
                        font.family: "Segoe UI"; font.pixelSize: 10; font.weight: modStylePill.activePill ? Font.Bold : Font.DemiBold
                        color: modStylePill.activePill ? m3Root.colOnPrimary : m3Root.colOnLayer0
                    }
                    MouseArea {
                        id: modPillMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ConfigStore.set("m3.clock.modular.style", modStylePill.modelData.k)
                            modRoot.cfgRev += 1
                        }
                    }
                }
            }

            Rectangle { width: 1; height: 14; anchors.verticalCenter: parent.verticalCenter; color: m3Root.colLayer0Border }

            Rectangle {
                height: 20; width: 32; radius: 10
                color: modFmtMa.containsMouse ? m3Root.colPrimary : m3Root.colLayer2
                Text {
                    anchors.centerIn: parent
                    text: modRoot.use24h ? "24H" : "12H"
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: modFmtMa.containsMouse ? m3Root.colOnPrimary : m3Root.colOnLayer0
                }
                MouseArea {
                    id: modFmtMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ConfigStore.set("m3.clock.modular.use24h", !modRoot.use24h)
                        modRoot.cfgRev += 1
                    }
                }
            }

            Rectangle {
                height: 20; width: 38; radius: 10
                color: modRoot.glassMode ? m3Root.colPrimaryContainer : m3Root.colLayer2
                Text {
                    anchors.centerIn: parent
                    text: "Glass"
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.DemiBold
                    color: modRoot.glassMode ? m3Root.colPrimary : m3Root.colOnLayer1
                }
                MouseArea {
                    id: modGlassMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        ConfigStore.set("m3.clock.modular.glass", !modRoot.glassMode)
                        modRoot.cfgRev += 1
                    }
                }
            }
        }
    }
}
