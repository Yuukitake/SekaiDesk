import QtQuick
import Quickshell
import SekaiDesk

Item {
    id: powerToolsRoot
    visible: false

    required property var themeHub
    required property bool fullscreenActive
    property bool presetHandlesLauncher: false

    property bool launcherLoaded: false
    property bool pendingAllowOverFullscreen: false
    property string pendingInitQuery: ""
    property bool pendingClipOpen: false
    property bool dropShelfLoaded: false

    signal quickPanelRequested()
    signal dismissQuickPanelRequested()
    signal externalLauncherRequested()

    function ensureLauncherAndOpen(allowOverFs, initQuery, clipMode) {
        if (!launcherLoader.item) {
            pendingAllowOverFullscreen = allowOverFs
            pendingInitQuery = initQuery
            pendingClipOpen = true
            launcherLoaded = true
            return
        }
        const phone = launcherLoader.item
        if (phone.visible && ((clipMode && phone.isClipMode) || (!clipMode && !phone.isClipMode))) {
            phone.closePhone()
            return
        }
        if ((Date.now() - themeHub.spotlightClosedAt) < 80)
            return
        phone.allowOverFullscreen = allowOverFs
        powerToolsRoot.dismissQuickPanelRequested()
        themeHub.clipboardOpen = false
        themeHub.settingsOpen = false
        themeHub.launcherInitialQuery = initQuery
        if (themeHub.spotlightOpen)
            phone.applyInitialQuery(initQuery)
        else
            themeHub.spotlightOpen = true
    }

    Connections {
        target: SystemControl
        function onSpotlightToggleRequested() {
            if (powerToolsRoot.presetHandlesLauncher) {
                powerToolsRoot.dismissQuickPanelRequested()
                themeHub.clipboardOpen = false
                themeHub.settingsOpen = false
                powerToolsRoot.externalLauncherRequested()
                return
            }
            powerToolsRoot.ensureLauncherAndOpen(true, "", false)
        }

        function onClipboardToggleRequested() {
            if (powerToolsRoot.fullscreenActive)
                return
            powerToolsRoot.ensureLauncherAndOpen(false, "clip", true)
        }
    }

    Connections {
        target: themeHub
        function onSpotlightOpenChanged() {
            if (themeHub.spotlightOpen && !powerToolsRoot.presetHandlesLauncher)
                powerToolsRoot.launcherLoaded = true
        }
        function onClipboardOpenChanged() {
            if (!themeHub.clipboardOpen)
                return
            themeHub.clipboardOpen = false
            if (powerToolsRoot.fullscreenActive)
                return
            powerToolsRoot.ensureLauncherAndOpen(false, "clip", true)
        }
        function onDropShelfOpenChanged() {
            if (themeHub.dropShelfOpen)
                powerToolsRoot.dropShelfLoaded = true
        }
    }

    Connections {
        target: DropShelfService
        function onCountChanged() {
            if (DropShelfService.count > 0)
                powerToolsRoot.dropShelfLoaded = true
        }
    }

    Loader {
        id: launcherLoader
        readonly property bool wantActive: powerToolsRoot.launcherLoaded || themeHub.spotlightOpen || themeHub.clipboardOpen
        function syncSource() {
            if (wantActive && status === Loader.Null) {
                setSource(Qt.resolvedUrl("LauncherPhone2D.qml"), {
                    themeHub: powerToolsRoot.themeHub,
                    fullscreenActive: powerToolsRoot.fullscreenActive
                })
            } else if (!wantActive && source !== "") {
                setSource("")
            }
        }
        onWantActiveChanged: syncSource()
        Component.onCompleted: syncSource()
        onLoaded: {
            if (!item) return
            item.themeHub = Qt.binding(() => powerToolsRoot.themeHub)
            item.fullscreenActive = Qt.binding(() => powerToolsRoot.fullscreenActive)
            item.openQuickPanelRequested.connect(() => powerToolsRoot.quickPanelRequested())
            if (powerToolsRoot.pendingClipOpen) {
                powerToolsRoot.pendingClipOpen = false
                const allowFs = powerToolsRoot.pendingAllowOverFullscreen
                const iq = powerToolsRoot.pendingInitQuery
                Qt.callLater(() => {
                    if (!launcherLoader.item) return
                    launcherLoader.item.allowOverFullscreen = allowFs
                    powerToolsRoot.dismissQuickPanelRequested()
                    themeHub.clipboardOpen = false
                    themeHub.settingsOpen = false
                    themeHub.launcherInitialQuery = iq
                    if (themeHub.spotlightOpen)
                        launcherLoader.item.applyInitialQuery(iq)
                    else
                        themeHub.spotlightOpen = true
                })
            }
        }
    }

    Loader {
        id: dropShelfLoader
        readonly property bool wantActive: powerToolsRoot.dropShelfLoaded || themeHub.dropShelfOpen || DropShelfService.count > 0
        function syncSource() {
            if (wantActive && status === Loader.Null) {
                setSource(Qt.resolvedUrl("DropShelfBookshelf.qml"), {
                    themeHub: powerToolsRoot.themeHub,
                    fullscreenActive: powerToolsRoot.fullscreenActive
                })
            } else if (!wantActive && source !== "") {
                setSource("")
            }
        }
        onWantActiveChanged: syncSource()
        Component.onCompleted: syncSource()
        onLoaded: {
            if (!item) return
            item.themeHub = Qt.binding(() => powerToolsRoot.themeHub)
            item.fullscreenActive = Qt.binding(() => powerToolsRoot.fullscreenActive)
        }
    }
}
