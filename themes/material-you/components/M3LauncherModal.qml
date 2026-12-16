import QtQuick
import Quickshell
import SekaiDesk

PanelWindow {
    id: m3LauncherWin
    required property var m3Root

    property real popK: m3Root.launcherOpen ? 1.0 : 0.0
    Behavior on popK {
        NumberAnimation {
            duration: 150
            easing.type: Easing.OutCubic
        }
    }

    visible: m3Root.launcherOpen || popK > 0.01
    readonly property int targetW: Math.min(880, m3Root.sw - 72)
    readonly property int targetH: Math.min(620, m3Root.sh - 120)
    readonly property int targetX: Math.round((m3Root.sw - targetW) * 0.5)
    readonly property int targetY: Math.round((m3Root.sh - targetH) * 0.42)

    property double openedAt: 0
    property bool keyNav: false
    property int gridIndex: -1

    // Multi-select & folder / hidden-apps overlays
    property bool selectMode: false
    property var selectedMap: ({})
    readonly property int selectedCount: Object.keys(selectedMap || {}).length
    property string openFolderId: ""
    property bool hiddenSheetOpen: false

    // Flow-style Action Palette state
    property bool actionPaletteOpen: false
    property var actionTargetItem: null
    property string actionFolderId: ""
    property string actionQuery: ""
    property int actionSelectedIdx: 0

    // Drag-to-group / multi-drag / drag-out state
    property var draggingApp: null
    property var draggingTargets: []
    property int dragSourceIndex: -1
    property int dragHoverIndex: -1
    property real dragGhostX: 0
    property real dragGhostY: 0
    property string dragFromFolderId: ""
    property bool dragOutsideFolder: false

    readonly property string trimmedQuery: (m3Root.launcherQuery || "").trim()
    readonly property string lowerQuery: trimmedQuery.toLowerCase()

    function syncGeo() {
        setPanelGeometry(targetX, targetY, targetW, targetH)
    }

    function clearDragState() {
        draggingApp = null
        draggingTargets = []
        dragSourceIndex = -1
        dragHoverIndex = -1
        dragFromFolderId = ""
        dragOutsideFolder = false
        m3AppGridView.interactive = true
    }

    function isDragMemberTarget(target) {
        const k = String(target || "").trim().toLowerCase()
        if (!k || !draggingTargets)
            return false
        for (let i = 0; i < draggingTargets.length; ++i) {
            if (String(draggingTargets[i] || "").trim().toLowerCase() === k)
                return true
        }
        return false
    }

    function isSelectedTarget(target) {
        const k = String(target || "").trim().toLowerCase()
        return k !== "" && !!(selectedMap && selectedMap[k])
    }

    function toggleSelectApp(app) {
        if (!app || !app.target)
            return
        const k = String(app.target).trim().toLowerCase()
        if (!k)
            return
        const next = Object.assign({}, selectedMap || {})
        if (next[k])
            delete next[k]
        else
            next[k] = { target: String(app.target), name: String(app.name || "") }
        selectedMap = next
    }

    function clearSelection() {
        selectMode = false
        selectedMap = ({})
    }

    function isPinnedTarget(target) {
        const k = String(target || "").trim().toLowerCase()
        if (!k)
            return false
        const pinned = AppLauncher.pinnedApps || []
        for (let i = 0; i < pinned.length; ++i) {
            if (String((pinned[i] && pinned[i].target) || "").trim().toLowerCase() === k)
                return true
        }
        return false
    }

    function evalMath(expr) {
        let s = String(expr || "").trim()
        if (/^calc\s+/i.test(s))
            s = s.replace(/^calc\s+/i, "").trim()
        if (!s || !/^[0-9+\-*/().%\s]+$/.test(s))
            return ""
        if (!/[+\-*/%]/.test(s))
            return ""
        try {
            const val = Function("\"use strict\"; return (" + s + ");")()
            if (typeof val === "number" && isFinite(val)) {
                const rounded = Math.round(val * 1000000) / 1000000
                return String(rounded)
            }
        } catch (e) {
            return ""
        }
        return ""
    }

    readonly property string calcResult: evalMath(trimmedQuery)

    function preserveScrollAndRun(fn) {
        const savedY = m3AppGridView.contentY
        if (fn)
            fn()
        Qt.callLater(() => {
            const maxY = Math.max(0, m3AppGridView.contentHeight - m3AppGridView.height)
            m3AppGridView.contentY = Math.max(0, Math.min(maxY, savedY))
        })
    }

    function closeLauncher() {
        actionPaletteOpen = false
        actionTargetItem = null
        actionFolderId = ""
        actionQuery = ""
        hiddenSheetOpen = false
        openFolderId = ""
        clearSelection()
        clearDragState()
        m3Root.launcherClosedAt = Date.now()
        m3Root.launcherOpen = false
    }

    function launchApp(app, modifiers) {
        if (!app || !app.target)
            return
        const mods = modifiers || 0
        const isShift = (mods & Qt.ShiftModifier) !== 0
        const isCtrl = (mods & Qt.ControlModifier) !== 0
        if (isCtrl) {
            AppLauncher.revealInExplorer(app.target)
            closeLauncher()
            return
        }
        AppLauncher.recordUsage(app.target)
        if (isShift)
            AppLauncher.runElevated(app.target, app.args || "")
        else
            AppLauncher.launch(app.target, app.args || "")
        closeLauncher()
    }

    function openActionPalette(item, folderId) {
        if (!item)
            return
        actionTargetItem = item
        actionFolderId = String(folderId || "")
        actionQuery = ""
        actionSelectedIdx = 0
        if (m3ActionFilterInput)
            m3ActionFilterInput.text = ""
        actionPaletteOpen = true
        Qt.callLater(() => {
            m3LauncherWin.focusActivate()
            if (m3ActionFilterInput)
                m3ActionFilterInput.forceActiveFocus()
        })
    }

    function closeActionPalette() {
        actionPaletteOpen = false
        actionTargetItem = null
        actionFolderId = ""
        actionQuery = ""
        Qt.callLater(() => {
            if (m3Root.launcherOpen) {
                m3LauncherWin.focusActivate()
                if (openFolderId !== "" && m3FolderTitleInput && m3FolderTitleInput.activeFocus)
                    return
                m3SearchInput.forceActiveFocus()
            }
        })
    }

    function executeActionRow(act) {
        if (!act || !actionTargetItem)
            return
        const a = actionTargetItem
        const fid = actionFolderId
        const id = act.id
        closeActionPalette()
        Qt.callLater(() => {
            if (id === "open_folder") {
                openFolderId = String(a.id || "")
            } else if (id === "rename_folder") {
                openFolderId = String(a.id || "")
                m3FolderRenameFocusTimer.restart()
            } else if (id === "delete_folder") {
                preserveScrollAndRun(() => AppLauncher.deleteFolder(String(a.id || "")))
            } else if (id === "remove_folder") {
                preserveScrollAndRun(() => AppLauncher.removeAppFromFolder(fid, String(a.target || "")))
            } else if (id === "diff_user" && a.target) {
                AppLauncher.runAsDifferentUser(a.target, a.args || "")
                closeLauncher()
            } else if (id === "admin" && a.target) {
                AppLauncher.runElevated(a.target, a.args || "")
                closeLauncher()
            } else if (id === "containing_folder" && a.target) {
                AppLauncher.openContainingFolder(a.target)
                closeLauncher()
            } else if (id === "target_folder" && a.target) {
                AppLauncher.openTargetFolder(a.target)
                closeLauncher()
            } else if (id === "pin_toggle" && a.target) {
                if (isPinnedTarget(a.target))
                    AppLauncher.removePinnedByTarget(a.target)
                else
                    AppLauncher.addPinnedApp(a.name || m3Root.tr("App", "Ứng dụng"), a.target, a.args || "")
            } else if (id === "hide" && a.target) {
                preserveScrollAndRun(() => AppLauncher.hideApp(a.target, a.name || ""))
            }
        })
    }

    function triggerShortcut(keyChar) {
        const list = filteredActions
        for (let i = 0; i < list.length; ++i) {
            if (list[i].shortcutKey === keyChar) {
                executeActionRow(list[i])
                return true
            }
        }
        return false
    }

    readonly property var appEntries: {
        const installed = AppLauncher.installedApps || []
        const _hiddenLen = (AppLauncher.hiddenApps || []).length
        const q = trimmedQuery
        const qLow = lowerQuery
        if (q === "") {
            const all = []
            for (let i = 0; i < installed.length; ++i) {
                const a = installed[i]
                if (a && a.target && !AppLauncher.isHidden(a.target))
                    all.push(a)
            }
            return all
        }
        const ranked = AppLauncher.searchApps(q) || []
        const seen = {}
        const merged = []
        for (let i = 0; i < ranked.length; ++i) {
            const a = ranked[i]
            const key = String(a.target || a.name || "").toLowerCase()
            if (key && !seen[key]) {
                seen[key] = true
                merged.push(a)
            }
        }
        for (let j = 0; j < installed.length && merged.length < 60; ++j) {
            const b = installed[j]
            if (!b || !b.target)
                continue
            const key = String(b.target || "").toLowerCase()
            if (!seen[key] && String(b.name || "").toLowerCase().indexOf(qLow) >= 0) {
                seen[key] = true
                merged.push(b)
            }
        }
        return merged
    }

    readonly property var drawerItems: {
        const apps = appEntries || []
        if (trimmedQuery !== "") {
            const out = []
            for (let i = 0; i < apps.length; ++i) {
                const a = apps[i]
                out.push({
                    kind: "app",
                    id: "",
                    name: a.name || "",
                    target: a.target || "",
                    args: a.args || "",
                    category: a.category || "App",
                    apps: []
                })
            }
            return out
        }

        const byTarget = {}
        const byName = {}
        for (let i = 0; i < apps.length; ++i) {
            const k = String(apps[i].target || "").trim().toLowerCase()
            const nk = String(apps[i].name || "").trim().toLowerCase()
            if (k)
                byTarget[k] = apps[i]
            if (nk && !byName[nk])
                byName[nk] = apps[i]
        }

        const folders = AppLauncher.drawerFolders || []
        const inFolder = {}
        const inFolderNames = {}
        const result = []

        for (let f = 0; f < folders.length; ++f) {
            const fld = folders[f]
            if (!fld || !fld.id)
                continue
            const rawList = fld.apps || []
            const resolved = []
            for (let j = 0; j < rawList.length; ++j) {
                const t = String(rawList[j] || "").trim()
                const k = t.toLowerCase()
                if (!k || AppLauncher.isHidden(t) || inFolder[k])
                    continue
                const parts = t.replace(/\//g, "\\").split("\\")
                const leaf = (parts[parts.length - 1] || t).replace(/\.(lnk|exe|url)$/i, "")
                const matchObj = byTarget[k] || byName[leaf.toLowerCase()]
                const resolvedItem = matchObj || { name: leaf, target: t, args: "", category: "Custom" }
                const rk = String(resolvedItem.target || "").trim().toLowerCase()
                const rnk = String(resolvedItem.name || "").trim().toLowerCase()
                if ((rk && inFolder[rk]) || (rnk && inFolderNames[rnk]))
                    continue
                inFolder[k] = true
                if (rk)
                    inFolder[rk] = true
                if (rnk)
                    inFolderNames[rnk] = true
                resolved.push(resolvedItem)
            }
            if (resolved.length > 0) {
                result.push({
                    kind: "folder",
                    id: String(fld.id),
                    name: String(fld.name || m3Root.tr("Folder", "Thư mục")),
                    target: "",
                    args: "",
                    category: "Folder",
                    apps: resolved
                })
            }
        }

        for (let i = 0; i < apps.length; ++i) {
            const a = apps[i]
            const k = String(a.target || "").trim().toLowerCase()
            const nk = String(a.name || "").trim().toLowerCase()
            if ((k && inFolder[k]) || (nk && inFolderNames[nk]))
                continue
            result.push({
                kind: "app",
                id: "",
                name: a.name || "",
                target: a.target || "",
                args: a.args || "",
                category: a.category || "App",
                apps: []
            })
        }
        return result
    }

    readonly property var openFolderObj: {
        if (openFolderId === "")
            return null
        const items = drawerItems || []
        for (let i = 0; i < items.length; ++i) {
            if (items[i].kind === "folder" && items[i].id === openFolderId)
                return items[i]
        }
        return null
    }

    readonly property var baseActions: {
        if (!actionTargetItem)
            return []
        if (actionTargetItem.kind === "folder") {
            return [
                { id: "open_folder",   icon: "folder_open",   fallback: "📂", label: m3Root.tr("Open Folder", "Mở thư mục"),        shortcut: "Alt+1", shortcutKey: "1" },
                { id: "rename_folder", icon: "edit",          fallback: "✎",  label: m3Root.tr("Rename Folder", "Đổi tên thư mục"),   shortcut: "Alt+2", shortcutKey: "2" },
                { id: "delete_folder", icon: "folder_delete", fallback: "✕",  label: m3Root.tr("Ungroup Folder", "Tách nhóm thư mục"), shortcut: "Alt+3", shortcutKey: "3" }
            ]
        }
        const pinned = isPinnedTarget(actionTargetItem.target)
        const list = []
        if (actionFolderId !== "")
            list.push({ id: "remove_folder", icon: "folder_off", fallback: "↩", label: m3Root.tr("Remove from Folder", "Xóa khỏi thư mục"), shortcut: "Alt+R", shortcutKey: "r" })
        list.push({ id: "diff_user",         icon: "switch_account",       fallback: "👤", label: m3Root.tr("Run As Different User", "Chạy với người dùng khác"), shortcut: "Alt+1", shortcutKey: "1" })
        list.push({ id: "admin",             icon: "admin_panel_settings", fallback: "🛡", label: m3Root.tr("Run As Administrator", "Chạy với quyền Quản trị"),  shortcut: "Alt+2", shortcutKey: "2" })
        list.push({ id: "containing_folder", icon: "folder_open",          fallback: "📁", label: m3Root.tr("Open containing folder", "Mở thư mục chứa"),          shortcut: "Alt+3", shortcutKey: "3" })
        list.push({ id: "target_folder",     icon: "snippet_folder",       fallback: "📂", label: m3Root.tr("Open target folder", "Mở thư mục đích"),          shortcut: "Alt+4", shortcutKey: "4" })
        list.push({ id: "pin_toggle",        icon: pinned ? "keep_off" : "keep", fallback: "📌", label: pinned ? m3Root.tr("Unpin from Dock", "Bỏ ghim khỏi Dock") : m3Root.tr("Pin to Dock", "Ghim vào Dock"), shortcut: "Alt+5", shortcutKey: "5" })
        list.push({ id: "hide",              icon: "visibility_off",       fallback: "⊖",  label: m3Root.tr("Hide", "Ẩn ứng dụng"),              shortcut: "Alt+6", shortcutKey: "6" })
        return list
    }

    readonly property var filteredActions: {
        const list = baseActions || []
        const q = actionQuery.trim().toLowerCase()
        if (q === "")
            return list
        const out = []
        for (let i = 0; i < list.length; ++i) {
            if (list[i].label.toLowerCase().indexOf(q) >= 0 || list[i].shortcut.toLowerCase().indexOf(q) >= 0)
                out.push(list[i])
        }
        return out
    }

    function navigateKey(key) {
        if (openFolderId !== "" || hiddenSheetOpen || actionPaletteOpen)
            return
        const n = drawerItems.length
        if (n === 0)
            return
        keyNav = true
        if (key === Qt.Key_Up) {
            gridIndex = (gridIndex < 0) ? 0 : Math.max(0, gridIndex - 6)
        } else if (key === Qt.Key_Down) {
            gridIndex = (gridIndex < 0) ? 0 : Math.min(n - 1, gridIndex + 6)
        } else if (key === Qt.Key_Left) {
            gridIndex = (gridIndex < 0) ? 0 : Math.max(0, gridIndex - 1)
        } else if (key === Qt.Key_Right) {
            gridIndex = (gridIndex < 0) ? 0 : Math.min(n - 1, gridIndex + 1)
        }
        m3AppGridView.positionViewAtIndex(gridIndex, GridView.Contain)
    }

    x: targetX
    y: targetY
    width: targetW
    height: targetH
    blurBehind: false
    color: "transparent"

    Timer {
        id: launcherFocusTimer
        interval: 45
        repeat: false
        onTriggered: {
            if (m3Root.launcherOpen) {
                m3LauncherWin.focusActivate()
                if (m3LauncherWin.actionPaletteOpen && m3ActionFilterInput)
                    m3ActionFilterInput.forceActiveFocus()
                else
                    m3SearchInput.forceActiveFocus()
                launcherFocusRetryTimer.restart()
            }
        }
    }
    Timer {
        id: launcherFocusRetryTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (m3Root.launcherOpen && !m3SearchInput.activeFocus && !m3LauncherWin.actionPaletteOpen) {
                m3LauncherWin.focusActivate()
                m3SearchInput.forceActiveFocus()
            }
        }
    }
    Timer {
        id: searchDebounceTimer
        interval: 60
        repeat: false
        onTriggered: {
            m3Root.launcherQuery = m3SearchInput.text
            m3LauncherWin.gridIndex = (m3Root.launcherQuery.trim() !== "" && m3LauncherWin.drawerItems.length > 0) ? 0 : -1
        }
    }
    Timer {
        id: m3FolderRenameFocusTimer
        interval: 45
        repeat: false
        onTriggered: {
            if (m3FolderTitleInput) {
                m3FolderTitleInput.forceActiveFocus()
                m3FolderTitleInput.selectAll()
            }
        }
    }

    Component.onCompleted: syncGeo()
    onTargetXChanged: syncGeo()
    onTargetYChanged: syncGeo()
    onTargetWChanged: syncGeo()
    onTargetHChanged: syncGeo()
    onVisibleChanged: {
        if (visible && m3Root.launcherOpen) {
            openedAt = Date.now()
            focusActivate()
            m3SearchInput.forceActiveFocus()
            launcherFocusTimer.restart()
        } else if (!visible) {
            launcherFocusTimer.stop()
            launcherFocusRetryTimer.stop()
            searchDebounceTimer.stop()
            if (m3SearchInput.text !== "")
                m3SearchInput.text = ""
            if (m3Root.launcherQuery !== "")
                m3Root.launcherQuery = ""
            gridIndex = -1
            keyNav = false
            openFolderId = ""
            hiddenSheetOpen = false
            actionPaletteOpen = false
            actionTargetItem = null
            clearSelection()
            clearDragState()
        }
    }
    onWindowDeactivated: {
        if (m3Root.launcherOpen && !draggingApp && (Date.now() - openedAt) > 220)
            closeLauncher()
    }

    Rectangle {
        id: m3LauncherShell
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: Math.round((1.0 - m3LauncherWin.popK) * 12)
        anchors.bottomMargin: -Math.round((1.0 - m3LauncherWin.popK) * 12)
        radius: 34
        color: m3Root.colLayer0
        border.width: 1
        border.color: m3Root.colLayer0Border
        opacity: m3LauncherWin.popK

        Column {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            // =================================================================
            // Top Row: M3 Expressive Search Pill + Action Chips
            // =================================================================
            Item {
                width: parent.width
                height: 52

                Rectangle {
                    id: m3SearchPill
                    anchors.left: parent.left
                    anchors.right: m3HeaderChips.left
                    anchors.rightMargin: 10
                    height: 52
                    radius: 26
                    color: m3Root.colLayer2
                    border.width: m3SearchInput.activeFocus ? 2 : 1
                    border.color: m3SearchInput.activeFocus ? m3Root.colPrimary : m3Root.colLayer0Border

                    Rectangle {
                        x: 9
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34; height: 34; radius: 17
                        color: m3Root.colPrimaryContainer
                        Text {
                            anchors.centerIn: parent
                            font.family: m3Root.iconFontName; font.pixelSize: 18
                            text: m3Root.hasSymbols ? "search" : "🔍"
                            color: m3Root.colPrimary
                        }
                    }

                    TextInput {
                        id: m3SearchInput
                        anchors.left: parent.left; anchors.leftMargin: 52
                        anchors.right: m3SearchClearBtn.visible ? m3SearchClearBtn.left : parent.right
                        anchors.rightMargin: m3SearchClearBtn.visible ? 8 : 18
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: "Segoe UI"; font.pixelSize: 15
                        color: m3Root.colOnLayer0
                        selectByMouse: true
                        onTextChanged: searchDebounceTimer.restart()

                        Keys.onEscapePressed: {
                            if (m3LauncherWin.actionPaletteOpen) {
                                m3LauncherWin.closeActionPalette()
                            } else if (m3LauncherWin.hiddenSheetOpen) {
                                m3LauncherWin.hiddenSheetOpen = false
                            } else if (m3LauncherWin.openFolderId !== "") {
                                m3LauncherWin.openFolderId = ""
                            } else if (m3LauncherWin.selectMode) {
                                m3LauncherWin.clearSelection()
                            } else if (text !== "") {
                                text = ""
                            } else {
                                m3LauncherWin.closeLauncher()
                            }
                        }
                        Keys.onUpPressed: m3LauncherWin.navigateKey(Qt.Key_Up)
                        Keys.onDownPressed: m3LauncherWin.navigateKey(Qt.Key_Down)
                        Keys.onLeftPressed: event => {
                            if (text === "" || m3LauncherWin.keyNav) {
                                m3LauncherWin.navigateKey(Qt.Key_Left)
                                event.accepted = true
                            }
                        }
                        Keys.onRightPressed: event => {
                            if (text === "" || m3LauncherWin.keyNav) {
                                m3LauncherWin.navigateKey(Qt.Key_Right)
                                event.accepted = true
                            }
                        }
                        Keys.onTabPressed: event => {
                            event.accepted = true
                            const items = m3LauncherWin.drawerItems
                            if (items.length > 0) {
                                const idx = (m3LauncherWin.gridIndex >= 0 && m3LauncherWin.gridIndex < items.length) ? m3LauncherWin.gridIndex : 0
                                m3LauncherWin.openActionPalette(items[idx], "")
                            }
                        }
                        Keys.onReturnPressed: event => {
                            searchDebounceTimer.stop()
                            m3Root.launcherQuery = text
                            if (m3LauncherWin.calcResult !== "") {
                                ClipboardService.copyText(m3LauncherWin.calcResult)
                                m3LauncherWin.closeLauncher()
                                return
                            }
                            const items = m3LauncherWin.drawerItems
                            if (items.length > 0) {
                                const idx = (m3LauncherWin.gridIndex >= 0 && m3LauncherWin.gridIndex < items.length) ? m3LauncherWin.gridIndex : 0
                                const pick = items[idx]
                                if (pick.kind === "folder")
                                    m3LauncherWin.openFolderId = pick.id
                                else
                                    m3LauncherWin.launchApp(pick, event.modifiers)
                            } else if (m3LauncherWin.trimmedQuery !== "") {
                                AppLauncher.launch("https://www.google.com/search?q=" + encodeURIComponent(m3LauncherWin.trimmedQuery), "")
                                m3LauncherWin.closeLauncher()
                            }
                        }

                        Text {
                            visible: parent.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: m3Root.tr("Search apps, math (e.g. 128*4), or press Tab for actions...", "Tìm ứng dụng, tính toán (vd: 128*4), hoặc nhấn Tab mở tùy chọn...")
                            font.family: "Segoe UI"; font.pixelSize: 14
                            color: m3Root.colOnLayer1; opacity: 0.58
                        }
                    }

                    Rectangle {
                        id: m3SearchClearBtn
                        visible: m3SearchInput.text !== ""
                        anchors.right: parent.right; anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 28; height: 28; radius: 14
                        color: m3SearchClearMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer1
                        Text {
                            anchors.centerIn: parent
                            font.family: m3Root.iconFontName; font.pixelSize: 15
                            text: m3Root.hasSymbols ? "close" : "✕"
                            color: m3Root.colOnLayer0
                        }
                        MouseArea {
                            id: m3SearchClearMa
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: { m3SearchInput.text = ""; m3SearchInput.forceActiveFocus() }
                        }
                    }
                }

                Row {
                    id: m3HeaderChips
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    // Select / Multi-group toggle pill
                    Rectangle {
                        height: 44
                        width: m3SelectChipRow.implicitWidth + 24
                        radius: 22
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3LauncherWin.selectMode
                               ? m3Root.colPrimary
                               : (m3SelectChipMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2)
                        border.width: 1
                        border.color: m3LauncherWin.selectMode ? m3Root.colPrimary : m3Root.colLayer0Border

                        Row {
                            id: m3SelectChipRow
                            anchors.centerIn: parent; spacing: 6
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: m3Root.iconFontName; font.pixelSize: 17
                                text: m3Root.hasSymbols ? "checklist" : "☑"
                                color: m3LauncherWin.selectMode ? m3Root.colOnPrimary : m3Root.colPrimary
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                text: m3LauncherWin.selectMode ? m3Root.tr("Done (" + m3LauncherWin.selectedCount + ")", "Xong (" + m3LauncherWin.selectedCount + ")") : m3Root.tr("Select", "Chọn")
                                color: m3LauncherWin.selectMode ? m3Root.colOnPrimary : m3Root.colOnLayer0
                            }
                        }
                        MouseArea {
                            id: m3SelectChipMa
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (m3LauncherWin.selectMode)
                                    m3LauncherWin.clearSelection()
                                else
                                    m3LauncherWin.selectMode = true
                            }
                        }
                    }

                    // Hidden Apps pill
                    Rectangle {
                        readonly property int hidCount: (AppLauncher.hiddenApps || []).length
                        visible: hidCount > 0
                        height: 44
                        width: m3HiddenChipRow.implicitWidth + 22
                        radius: 22
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3HiddenChipMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                        border.width: 1; border.color: m3Root.colLayer0Border

                        Row {
                            id: m3HiddenChipRow
                            anchors.centerIn: parent; spacing: 5
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: m3Root.iconFontName; font.pixelSize: 16
                                text: m3Root.hasSymbols ? "visibility_off" : "🙈"
                                color: m3Root.colPrimary
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                text: String((AppLauncher.hiddenApps || []).length)
                                color: m3Root.colOnLayer0
                            }
                        }
                        MouseArea {
                            id: m3HiddenChipMa
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: m3LauncherWin.hiddenSheetOpen = !m3LauncherWin.hiddenSheetOpen
                        }
                    }

                    // Refresh Installed Apps Circle
                    Rectangle {
                        width: 44; height: 44; radius: 22
                        anchors.verticalCenter: parent.verticalCenter
                        color: m3RefreshMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                        border.width: 1; border.color: m3Root.colLayer0Border
                        Text {
                            anchors.centerIn: parent
                            font.family: m3Root.iconFontName; font.pixelSize: 19
                            text: m3Root.hasSymbols ? "refresh" : "↻"
                            color: m3Root.colPrimary
                        }
                        MouseArea {
                            id: m3RefreshMa
                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                            onClicked: Qt.callLater(() => AppLauncher.refreshInstalledApps())
                        }
                    }
                }
            }

            // =================================================================
            // Optional Instant Math / Web Fallback Banner
            // =================================================================
            Rectangle {
                id: m3BannerCard
                visible: m3LauncherWin.calcResult !== "" || (m3LauncherWin.trimmedQuery !== "" && m3LauncherWin.drawerItems.length === 0)
                width: parent.width
                height: visible ? 46 : 0
                radius: 23
                color: m3Root.colPrimaryContainer
                border.width: 1; border.color: m3Root.colPrimary

                Row {
                    anchors.fill: parent; anchors.leftMargin: 16; anchors.rightMargin: 16; spacing: 10
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: m3Root.iconFontName; font.pixelSize: 20
                        text: m3LauncherWin.calcResult !== "" ? (m3Root.hasSymbols ? "calculate" : "=") : (m3Root.hasSymbols ? "travel_explore" : "🌐")
                        color: m3Root.colPrimary
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 130
                        elide: Text.ElideRight
                        font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold
                        color: m3Root.colOnPrimaryContainer
                        text: m3LauncherWin.calcResult !== ""
                              ? (m3LauncherWin.trimmedQuery + "  =  " + m3LauncherWin.calcResult)
                              : m3Root.tr("Search web for \u201c" + m3LauncherWin.trimmedQuery + "\u201d", "Tìm trên web cho \u201c" + m3LauncherWin.trimmedQuery + "\u201d")
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                        color: m3Root.colPrimary
                        text: m3LauncherWin.calcResult !== "" ? m3Root.tr("Enter / Copy", "Enter / Sao chép") : m3Root.tr("Enter / Open", "Enter / Mở")
                    }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (m3LauncherWin.calcResult !== "")
                            ClipboardService.copyText(m3LauncherWin.calcResult)
                        else if (m3LauncherWin.trimmedQuery !== "")
                            AppLauncher.launch("https://www.google.com/search?q=" + encodeURIComponent(m3LauncherWin.trimmedQuery), "")
                        m3LauncherWin.closeLauncher()
                    }
                }
            }

            // =================================================================
            // Recessed M3 Expressive App & Folder Tray
            // =================================================================
            Rectangle {
                id: m3AppTray
                width: parent.width
                height: parent.height - 52 - 12 - (m3BannerCard.visible ? (46 + 12) : 0) - 20 - 12
                radius: 26
                color: m3Root.colLayer1
                border.width: 1; border.color: m3Root.colLayer0Border
                clip: true

                GridView {
                    id: m3AppGridView
                    anchors.fill: parent
                    anchors.margins: 12
                    topMargin: 4
                    bottomMargin: (m3LauncherWin.selectMode && m3LauncherWin.trimmedQuery === "") ? 68 : 6
                    cellWidth: Math.floor(width / 6)
                    cellHeight: 108
                    cacheBuffer: 120
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: m3LauncherWin.drawerItems

                    delegate: Item {
                        id: m3AppTile
                        required property var modelData
                        required property int index
                        readonly property bool isFolder: modelData.kind === "folder"
                        readonly property bool isSelected: !isFolder && m3LauncherWin.isSelectedTarget(modelData.target)
                        readonly property bool isDragged: m3LauncherWin.draggingApp !== null && !isFolder && m3LauncherWin.isDragMemberTarget(modelData.target)
                        readonly property bool isDropHover: m3LauncherWin.draggingApp !== null && m3LauncherWin.dragHoverIndex === index && !isDragged
                        readonly property bool isKeyFocused: m3LauncherWin.keyNav && m3LauncherWin.gridIndex === index

                        width: m3AppGridView.cellWidth
                        height: m3AppGridView.cellHeight
                        opacity: isDragged ? 0.32 : 1.0

                        Rectangle {
                            anchors.fill: parent; anchors.margins: 4; radius: 20
                            color: (isDropHover || isKeyFocused || isSelected || m3AppTileMa.containsMouse)
                                   ? m3Root.colPrimaryContainer : "transparent"
                            border.width: (isDropHover || isKeyFocused || isSelected) ? 2 : 0
                            border.color: m3Root.colPrimary

                            Column {
                                anchors.centerIn: parent
                                width: parent.width - 12
                                spacing: 7

                                // Folder squircle (2x2 mini-grid) OR Masked App icon squircle
                                Item {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 54; height: 54
                                    scale: (m3AppTileMa.containsMouse || m3AppTile.isDropHover) ? 1.08 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: m3AppTile.isFolder ? 18 : 16
                                        color: m3AppTile.isFolder
                                               ? Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, 0.18)
                                               : m3Root.colLayer2
                                        border.width: m3AppTile.isFolder ? 1 : 0
                                        border.color: Qt.rgba(m3Root.colPrimary.r, m3Root.colPrimary.g, m3Root.colPrimary.b, 0.35)
                                    }

                                    // Folder 2x2 icon grid
                                    Grid {
                                        visible: m3AppTile.isFolder
                                        anchors.centerIn: parent
                                        columns: 2; spacing: 3
                                        Repeater {
                                            model: m3AppTile.isFolder ? (m3AppTile.modelData.apps || []).slice(0, 4) : []
                                            delegate: Rectangle {
                                                required property var modelData
                                                width: 19; height: 19; radius: 5
                                                color: m3Root.colLayer0; clip: true
                                                Image {
                                                    anchors.fill: parent; anchors.margins: 1
                                                    sourceSize: Qt.size(32, 32)
                                                    asynchronous: true; cache: true; smooth: true
                                                    fillMode: Image.PreserveAspectFit
                                                    source: modelData.target ? ("image://winicon/" + encodeURIComponent(modelData.target)) : ""
                                                }
                                            }
                                        }
                                    }

                                    // Folder item count badge
                                    Rectangle {
                                        visible: m3AppTile.isFolder && (m3AppTile.modelData.apps || []).length > 4
                                        anchors.right: parent.right; anchors.bottom: parent.bottom
                                        anchors.rightMargin: -4; anchors.bottomMargin: -4
                                        width: 20; height: 20; radius: 10
                                        color: m3Root.colPrimary
                                        Text {
                                            anchors.centerIn: parent
                                            text: String((m3AppTile.modelData.apps || []).length)
                                            font.family: "Segoe UI"; font.pixelSize: 9; font.weight: Font.Bold
                                            color: m3Root.colOnPrimary
                                        }
                                    }

                                    // Regular App batched icon (zero offscreen FBOs)
                                    Image {
                                        anchors.centerIn: parent
                                        width: 38; height: 38
                                        sourceSize: Qt.size(64, 64)
                                        asynchronous: true; cache: true; smooth: true
                                        fillMode: Image.PreserveAspectFit
                                        visible: !m3AppTile.isFolder
                                        source: (!m3AppTile.isFolder && m3AppTile.modelData.target)
                                                ? ("image://winicon/" + encodeURIComponent(m3AppTile.modelData.target))
                                                : ""
                                    }
                                }

                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: m3AppTile.modelData.name || ""
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                                    color: m3Root.colOnLayer0
                                }
                            }

                            // Multi-select checkmark dot
                            Rectangle {
                                visible: m3LauncherWin.selectMode && !m3AppTile.isFolder
                                anchors.top: parent.top; anchors.right: parent.right; anchors.margins: 7
                                width: 20; height: 20; radius: 10
                                color: m3AppTile.isSelected ? m3Root.colPrimary : m3Root.colLayer0
                                border.width: 2; border.color: m3Root.colPrimary
                                Text {
                                    visible: m3AppTile.isSelected
                                    anchors.centerIn: parent
                                    text: "\u2713"
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: m3Root.colOnPrimary
                                }
                            }

                            MouseArea {
                                id: m3AppTileMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                pressAndHoldInterval: 180
                                cursorShape: m3LauncherWin.draggingApp ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                property real pressX: 0
                                property real pressY: 0

                                function startTileDrag(mx, my) {
                                    m3AppGridView.interactive = false
                                    let dragList = []
                                    if (m3LauncherWin.selectMode) {
                                        if (!m3LauncherWin.isSelectedTarget(m3AppTile.modelData.target))
                                            m3LauncherWin.toggleSelectApp(m3AppTile.modelData)
                                        const map = m3LauncherWin.selectedMap || {}
                                        for (const k in map) {
                                            if (map[k] && map[k].target)
                                                dragList.push(map[k].target)
                                        }
                                    }
                                    if (dragList.length === 0 && m3AppTile.modelData.target)
                                        dragList = [String(m3AppTile.modelData.target)]
                                    m3LauncherWin.draggingTargets = dragList
                                    m3LauncherWin.draggingApp = m3AppTile.modelData
                                    m3LauncherWin.dragFromFolderId = ""
                                    m3LauncherWin.dragSourceIndex = m3AppTile.index
                                    m3LauncherWin.dragHoverIndex = -1
                                    const p = m3AppTile.mapToItem(m3LauncherShell, mx, my)
                                    m3LauncherWin.dragGhostX = p.x
                                    m3LauncherWin.dragGhostY = p.y
                                }

                                onPressed: mouse => {
                                    pressX = mouse.x
                                    pressY = mouse.y
                                }
                                onPressAndHold: mouse => {
                                    if (mouse.button !== Qt.LeftButton || m3AppTile.isFolder || m3LauncherWin.trimmedQuery !== "")
                                        return
                                    startTileDrag(mouse.x, mouse.y)
                                }
                                onPositionChanged: mouse => {
                                    if (pressed && (mouse.buttons & Qt.LeftButton) && !m3LauncherWin.draggingApp
                                            && !m3AppTile.isFolder && m3LauncherWin.trimmedQuery === ""
                                            && Math.hypot(mouse.x - pressX, mouse.y - pressY) > 10) {
                                        startTileDrag(mouse.x, mouse.y)
                                    }
                                    if (m3LauncherWin.draggingApp && m3LauncherWin.dragSourceIndex === m3AppTile.index && m3LauncherWin.dragFromFolderId === "") {
                                        const p = m3AppTile.mapToItem(m3LauncherShell, mouse.x, mouse.y)
                                        m3LauncherWin.dragGhostX = p.x
                                        m3LauncherWin.dragGhostY = p.y
                                        const gPt = m3AppTile.mapToItem(m3AppGridView, mouse.x, mouse.y)
                                        const hit = m3AppGridView.indexAt(gPt.x, gPt.y + m3AppGridView.contentY)
                                        m3LauncherWin.dragHoverIndex = (hit >= 0 && hit !== m3AppTile.index) ? hit : -1
                                        return
                                    }
                                    if (m3LauncherWin.keyNav && m3LauncherWin.gridIndex !== m3AppTile.index)
                                        m3LauncherWin.keyNav = false
                                }
                                onReleased: mouse => {
                                    if (mouse.button === Qt.LeftButton && m3LauncherWin.draggingApp
                                            && m3LauncherWin.dragSourceIndex === m3AppTile.index && m3LauncherWin.dragFromFolderId === "") {
                                        const targets = (m3LauncherWin.draggingTargets && m3LauncherWin.draggingTargets.length > 0)
                                            ? m3LauncherWin.draggingTargets.slice()
                                            : [String(m3LauncherWin.draggingApp.target || "")]
                                        const hoverIdx = m3LauncherWin.dragHoverIndex
                                        const srcIdx = m3LauncherWin.dragSourceIndex
                                        const wasSelect = m3LauncherWin.selectMode
                                        m3LauncherWin.clearDragState()
                                        if (hoverIdx >= 0 && hoverIdx < m3LauncherWin.drawerItems.length && targets.length > 0) {
                                            const dst = m3LauncherWin.drawerItems[hoverIdx]
                                            if (dst && dst.kind === "folder" && dst.id) {
                                                const fid = String(dst.id)
                                                if (wasSelect)
                                                    m3LauncherWin.clearSelection()
                                                Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.addAppsToFolder(fid, targets)))
                                            } else if (dst && dst.kind === "app" && dst.target && hoverIdx !== srcIdx) {
                                                const dstTarget = String(dst.target)
                                                const dstNorm = dstTarget.trim().toLowerCase()
                                                let dstInStack = false
                                                for (let i = 0; i < targets.length; ++i) {
                                                    if (String(targets[i] || "").trim().toLowerCase() === dstNorm) {
                                                        dstInStack = true
                                                        break
                                                    }
                                                }
                                                if (!dstInStack) {
                                                    if (wasSelect)
                                                        m3LauncherWin.clearSelection()
                                                    if (targets.length > 1) {
                                                        const combined = [dstTarget].concat(targets)
                                                        Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.createFolderMulti(m3Root.tr("Folder", "Thư mục"), combined)))
                                                    } else {
                                                        const t0 = targets[0]
                                                        Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.createFolder(m3Root.tr("Folder", "Thư mục"), dstTarget, t0)))
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                onCanceled: {
                                    if (m3LauncherWin.dragSourceIndex === m3AppTile.index && m3LauncherWin.dragFromFolderId === "")
                                        m3LauncherWin.clearDragState()
                                }
                                onClicked: mouse => {
                                    if (m3LauncherWin.draggingApp)
                                        return
                                    if (mouse.button === Qt.RightButton) {
                                        m3LauncherWin.openActionPalette(m3AppTile.modelData, "")
                                    } else if (m3AppTile.isFolder) {
                                        if (m3LauncherWin.selectMode && m3LauncherWin.selectedCount > 0) {
                                            const map = m3LauncherWin.selectedMap || {}
                                            const targets = []
                                            for (const k in map) {
                                                if (map[k] && map[k].target)
                                                    targets.push(map[k].target)
                                            }
                                            const fid = String(m3AppTile.modelData.id || "")
                                            m3LauncherWin.clearSelection()
                                            if (fid !== "" && targets.length > 0)
                                                Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.addAppsToFolder(fid, targets)))
                                        } else {
                                            m3LauncherWin.openFolderId = String(m3AppTile.modelData.id || "")
                                        }
                                    } else if (m3LauncherWin.selectMode || (mouse.modifiers & Qt.ControlModifier) !== 0) {
                                        if (!m3LauncherWin.selectMode)
                                            m3LauncherWin.selectMode = true
                                        m3LauncherWin.toggleSelectApp(m3AppTile.modelData)
                                    } else {
                                        const appCopy = m3AppTile.modelData
                                        const mods = mouse.modifiers
                                        Qt.callLater(() => m3LauncherWin.launchApp(appCopy, mods))
                                    }
                                }
                            }
                        }
                    }
                }

                // Slim scrollbar cue
                Rectangle {
                    visible: m3AppGridView.contentHeight > m3AppGridView.height
                    anchors.right: parent.right; anchors.rightMargin: 5
                    y: 12 + (parent.height - 24 - height) * (m3AppGridView.contentY / Math.max(1, m3AppGridView.contentHeight - m3AppGridView.height))
                    width: 4
                    height: Math.max(28, (parent.height - 24) * m3AppGridView.height / Math.max(1, m3AppGridView.contentHeight))
                    radius: 2
                    color: m3Root.colPrimary; opacity: 0.45
                }

                // Floating M3 Multi-Select Action Dock
                Rectangle {
                    id: m3MultiSelectDock
                    visible: m3LauncherWin.selectMode && m3LauncherWin.trimmedQuery === ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom; anchors.bottomMargin: 12
                    width: Math.min(parent.width - 24, m3MsRow.implicitWidth + 28)
                    height: 50; radius: 25
                    color: m3Root.colLayer2
                    border.width: 1.5; border.color: m3Root.colPrimary
                    z: 20

                    Row {
                        id: m3MsRow
                        anchors.centerIn: parent; spacing: 10
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: m3Root.tr(m3LauncherWin.selectedCount + " selected", "Đã chọn " + m3LauncherWin.selectedCount)
                            font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.Bold
                            color: m3Root.colOnLayer0
                        }
                        Rectangle {
                            id: m3MsGroupBtn
                            enabled: m3LauncherWin.selectedCount >= 2
                            opacity: enabled ? 1.0 : 0.45
                            height: 34; width: 86; radius: 17
                            anchors.verticalCenter: parent.verticalCenter
                            color: m3MsGroupMa.containsMouse && enabled ? m3Root.colPrimary : m3Root.colPrimaryContainer
                            Text {
                                anchors.centerIn: parent; text: m3Root.tr("Group", "Nhóm")
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                color: m3MsGroupMa.containsMouse && m3MsGroupBtn.enabled ? m3Root.colOnPrimary : m3Root.colPrimary
                            }
                            MouseArea {
                                id: m3MsGroupMa
                                anchors.fill: parent; hoverEnabled: true
                                cursorShape: m3MsGroupBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (!m3MsGroupBtn.enabled)
                                        return
                                    const map = m3LauncherWin.selectedMap || {}
                                    const targets = []
                                    for (const k in map) {
                                        if (map[k] && map[k].target)
                                            targets.push(map[k].target)
                                    }
                                    m3LauncherWin.clearSelection()
                                    if (targets.length >= 2) {
                                        Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => {
                                            const fid = AppLauncher.createFolderMulti(m3Root.tr("Folder", "Thư mục"), targets)
                                            if (fid && fid.length > 0) {
                                                m3LauncherWin.openFolderId = fid
                                                m3FolderRenameFocusTimer.restart()
                                            }
                                        }))
                                    }
                                }
                            }
                        }
                        Rectangle {
                            id: m3MsHideBtn
                            enabled: m3LauncherWin.selectedCount >= 1
                            opacity: enabled ? 1.0 : 0.45
                            height: 34; width: 72; radius: 17
                            anchors.verticalCenter: parent.verticalCenter
                            color: m3MsHideMa.containsMouse && enabled ? m3Root.colSurfaceVariant : m3Root.colLayer1
                            border.width: 1; border.color: m3Root.colLayer0Border
                            Text {
                                anchors.centerIn: parent; text: m3Root.tr("Hide", "Ẩn")
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                color: m3Root.colOnLayer0
                            }
                            MouseArea {
                                id: m3MsHideMa
                                anchors.fill: parent; hoverEnabled: true
                                cursorShape: m3MsHideBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (!m3MsHideBtn.enabled)
                                        return
                                    const map = m3LauncherWin.selectedMap || {}
                                    const list = []
                                    for (const k in map) {
                                        if (map[k] && map[k].target)
                                            list.push(map[k])
                                    }
                                    m3LauncherWin.clearSelection()
                                    if (list.length > 0)
                                        Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.hideApps(list)))
                                }
                            }
                        }
                        Rectangle {
                            width: 34; height: 34; radius: 17
                            anchors.verticalCenter: parent.verticalCenter
                            color: m3MsCancelMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer1
                            Text {
                                anchors.centerIn: parent
                                font.family: m3Root.iconFontName; font.pixelSize: 16
                                text: m3Root.hasSymbols ? "close" : "✕"
                                color: m3Root.colOnLayer0
                            }
                            MouseArea {
                                id: m3MsCancelMa
                                anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: m3LauncherWin.clearSelection()
                            }
                        }
                    }
                }
            }

            // =================================================================
            // Footer Shortcut Hint
            // =================================================================
            Text {
                id: m3LauncherFooter
                width: parent.width
                height: 20
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                font.family: "Segoe UI"; font.pixelSize: 11
                color: m3Root.colOnLayer1; opacity: 0.7
                text: m3Root.tr("Enter Launch  \u00B7  Shift+Enter Admin  \u00B7  Right-Click / Tab Actions  \u00B7  Drag to Group  \u00B7  Ctrl+Click Select", "Enter: Mở  \u00B7  Shift+Enter: Quản trị  \u00B7  Chuột phải / Tab: Tùy chọn  \u00B7  Kéo để nhóm  \u00B7  Ctrl+Nhấp: Chọn")
            }
        }

        // =====================================================================
        // Inline M3 Folder Sheet Overlay
        // =====================================================================
        Rectangle {
            id: m3FolderOverlay
            anchors.fill: parent
            radius: 34
            color: Qt.rgba(0, 0, 0, 0.48)
            visible: m3LauncherWin.openFolderId !== "" && m3LauncherWin.openFolderObj !== null
            z: 40

            MouseArea {
                anchors.fill: parent
                onClicked: m3LauncherWin.openFolderId = ""
            }

            Rectangle {
                id: m3FolderCard
                anchors.centerIn: parent
                width: Math.min(560, parent.width - 56)
                height: Math.min(410, parent.height - 56)
                radius: 28
                color: m3Root.colLayer1
                border.width: 1.5; border.color: m3Root.colPrimary

                MouseArea { anchors.fill: parent }

                Column {
                    anchors.fill: parent; anchors.margins: 18; spacing: 10

                    Item {
                        width: parent.width; height: 38

                        Rectangle {
                            anchors.left: parent.left; anchors.right: m3FldActionsRow.left; anchors.rightMargin: 10
                            height: 38; radius: 19
                            color: m3Root.colLayer2
                            border.width: m3FolderTitleInput.activeFocus ? 1.5 : 1
                            border.color: m3FolderTitleInput.activeFocus ? m3Root.colPrimary : m3Root.colLayer0Border

                            TextInput {
                                id: m3FolderTitleInput
                                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: "Segoe UI"; font.pixelSize: 14; font.weight: Font.Bold
                                color: m3Root.colOnLayer0
                                selectByMouse: true
                                text: m3LauncherWin.openFolderObj ? (m3LauncherWin.openFolderObj.name || m3Root.tr("Folder", "Thư mục")) : m3Root.tr("Folder", "Thư mục")
                                function commitName() {
                                    const fid = m3LauncherWin.openFolderId
                                    const nm = text.trim()
                                    if (fid !== "" && nm !== "" && m3LauncherWin.openFolderObj && nm !== m3LauncherWin.openFolderObj.name)
                                        AppLauncher.renameFolder(fid, nm)
                                }
                                onAccepted: { commitName(); m3SearchInput.forceActiveFocus() }
                                onActiveFocusChanged: if (!activeFocus) commitName()
                                Keys.onEscapePressed: m3LauncherWin.openFolderId = ""
                            }
                        }

                        Row {
                            id: m3FldActionsRow
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Rectangle {
                                height: 36; width: m3UngroupRow.implicitWidth + 20; radius: 18
                                color: m3UngroupMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                border.width: 1; border.color: m3Root.colLayer0Border
                                Row {
                                    id: m3UngroupRow; anchors.centerIn: parent; spacing: 5
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.family: m3Root.iconFontName; font.pixelSize: 16
                                        text: m3Root.hasSymbols ? "folder_delete" : "✕"
                                        color: m3Root.colPrimary
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: m3Root.tr("Ungroup", "Tách nhóm")
                                        font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.DemiBold
                                        color: m3Root.colOnLayer0
                                    }
                                }
                                MouseArea {
                                    id: m3UngroupMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const fid = m3LauncherWin.openFolderId
                                        m3LauncherWin.openFolderId = ""
                                        if (fid !== "")
                                            Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.deleteFolder(fid)))
                                    }
                                }
                            }

                            Rectangle {
                                width: 36; height: 36; radius: 18
                                color: m3FldCloseMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                Text {
                                    anchors.centerIn: parent
                                    font.family: m3Root.iconFontName; font.pixelSize: 18
                                    text: m3Root.hasSymbols ? "close" : "✕"
                                    color: m3Root.colOnLayer0
                                }
                                MouseArea {
                                    id: m3FldCloseMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: m3LauncherWin.openFolderId = ""
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        font.family: "Segoe UI"; font.pixelSize: 11
                        color: m3Root.colOnLayer1; opacity: 0.72
                        text: m3Root.tr("Drag an app outside this card to remove it from the folder  \u00B7  Right-click for actions", "Kéo ứng dụng ra ngoài thẻ để xóa khỏi thư mục  \u00B7  Chuột phải để xem tùy chọn")
                    }

                    GridView {
                        id: m3FolderAppGrid
                        width: parent.width
                        height: parent.height - 76
                        cellWidth: Math.floor(width / 4)
                        cellHeight: 100
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: m3LauncherWin.openFolderObj ? (m3LauncherWin.openFolderObj.apps || []) : []

                        delegate: Item {
                            id: m3FldAppTile
                            required property var modelData
                            required property int index
                            readonly property bool isBeingDragged: m3LauncherWin.draggingApp !== null
                                && m3LauncherWin.dragFromFolderId === m3LauncherWin.openFolderId
                                && m3LauncherWin.dragSourceIndex === index

                            width: m3FolderAppGrid.cellWidth
                            height: m3FolderAppGrid.cellHeight
                            opacity: isBeingDragged ? 0.30 : 1.0

                            Rectangle {
                                anchors.fill: parent; anchors.margins: 4; radius: 18
                                color: m3FldAppMa.containsMouse ? m3Root.colPrimaryContainer : "transparent"

                                Column {
                                    anchors.centerIn: parent; width: parent.width - 10; spacing: 6
                                    Item {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        width: 50; height: 50
                                        Rectangle { anchors.fill: parent; radius: 15; color: m3Root.colLayer2 }
                                        Image {
                                            anchors.centerIn: parent
                                            width: 36; height: 36
                                            sourceSize: Qt.size(64, 64)
                                            asynchronous: true; cache: true; smooth: true
                                            fillMode: Image.PreserveAspectFit
                                            source: m3FldAppTile.modelData.target ? ("image://winicon/" + encodeURIComponent(m3FldAppTile.modelData.target)) : ""
                                        }
                                    }
                                    Text {
                                        width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                        text: m3FldAppTile.modelData.name || ""
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                                        color: m3Root.colOnLayer0
                                    }
                                }

                                MouseArea {
                                    id: m3FldAppMa
                                    anchors.fill: parent; hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    pressAndHoldInterval: 180
                                    cursorShape: m3LauncherWin.draggingApp ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                    property real pressX: 0
                                    property real pressY: 0

                                    function beginFolderDrag(mx, my) {
                                        m3LauncherWin.draggingApp = m3FldAppTile.modelData
                                        m3LauncherWin.draggingTargets = [String(m3FldAppTile.modelData.target || "")]
                                        m3LauncherWin.dragFromFolderId = m3LauncherWin.openFolderId
                                        m3LauncherWin.dragSourceIndex = m3FldAppTile.index
                                        m3LauncherWin.dragOutsideFolder = false
                                        const p = m3FldAppTile.mapToItem(m3LauncherShell, mx, my)
                                        m3LauncherWin.dragGhostX = p.x
                                        m3LauncherWin.dragGhostY = p.y
                                    }

                                    onPressed: mouse => { pressX = mouse.x; pressY = mouse.y }
                                    onPressAndHold: mouse => {
                                        if (mouse.button === Qt.LeftButton)
                                            beginFolderDrag(mouse.x, mouse.y)
                                    }
                                    onPositionChanged: mouse => {
                                        if (pressed && (mouse.buttons & Qt.LeftButton) && !m3LauncherWin.draggingApp
                                                && Math.hypot(mouse.x - pressX, mouse.y - pressY) > 10) {
                                            beginFolderDrag(mouse.x, mouse.y)
                                        }
                                        if (m3LauncherWin.draggingApp && m3LauncherWin.dragFromFolderId === m3LauncherWin.openFolderId && m3LauncherWin.dragSourceIndex === m3FldAppTile.index) {
                                            const p = m3FldAppTile.mapToItem(m3LauncherShell, mouse.x, mouse.y)
                                            m3LauncherWin.dragGhostX = p.x
                                            m3LauncherWin.dragGhostY = p.y
                                            const cPt = m3FldAppTile.mapToItem(m3FolderCard, mouse.x, mouse.y)
                                            m3LauncherWin.dragOutsideFolder = (cPt.x < -12 || cPt.x > m3FolderCard.width + 12 || cPt.y < -12 || cPt.y > m3FolderCard.height + 12)
                                        }
                                    }
                                    onReleased: mouse => {
                                        if (mouse.button === Qt.LeftButton && m3LauncherWin.draggingApp
                                                && m3LauncherWin.dragFromFolderId === m3LauncherWin.openFolderId && m3LauncherWin.dragSourceIndex === m3FldAppTile.index) {
                                            const fid = m3LauncherWin.dragFromFolderId
                                            const srcTarget = String(m3LauncherWin.draggingApp.target || "")
                                            const outside = m3LauncherWin.dragOutsideFolder
                                            m3LauncherWin.clearDragState()
                                            if (outside && fid !== "" && srcTarget !== "")
                                                Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.removeAppFromFolder(fid, srcTarget)))
                                        }
                                    }
                                    onCanceled: {
                                        if (m3LauncherWin.dragFromFolderId === m3LauncherWin.openFolderId && m3LauncherWin.dragSourceIndex === m3FldAppTile.index)
                                            m3LauncherWin.clearDragState()
                                    }
                                    onClicked: mouse => {
                                        if (m3LauncherWin.draggingApp)
                                            return
                                        if (mouse.button === Qt.RightButton) {
                                            m3LauncherWin.openActionPalette(m3FldAppTile.modelData, m3LauncherWin.openFolderId)
                                        } else {
                                            const appCopy = m3FldAppTile.modelData
                                            const mods = mouse.modifiers
                                            Qt.callLater(() => m3LauncherWin.launchApp(appCopy, mods))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // Hidden Apps Manager Sheet
        // =====================================================================
        Rectangle {
            id: m3HiddenOverlay
            anchors.fill: parent; radius: 34
            color: Qt.rgba(0, 0, 0, 0.48)
            visible: m3LauncherWin.hiddenSheetOpen
            z: 45

            MouseArea { anchors.fill: parent; onClicked: m3LauncherWin.hiddenSheetOpen = false }

            Rectangle {
                id: m3HiddenCard
                anchors.centerIn: parent
                width: Math.min(480, parent.width - 64)
                height: Math.min(400, parent.height - 64)
                radius: 28
                color: m3Root.colLayer1
                border.width: 1.5; border.color: m3Root.colPrimary

                MouseArea { anchors.fill: parent }

                Column {
                    anchors.fill: parent; anchors.margins: 18; spacing: 10

                    Item {
                        width: parent.width; height: 34
                        Text {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            text: m3Root.tr("Hidden Apps (" + (AppLauncher.hiddenApps || []).length + ")", "Ứng dụng đã ẩn (" + (AppLauncher.hiddenApps || []).length + ")")
                            font.family: "Segoe UI"; font.pixelSize: 15; font.weight: Font.Bold
                            color: m3Root.colOnLayer0
                        }
                        Row {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                            Rectangle {
                                height: 32; width: Math.max(96, m3UnhideAllTxt.implicitWidth + 22); radius: 16
                                color: m3UnhideAllMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                Text {
                                    id: m3UnhideAllTxt
                                    anchors.centerIn: parent; text: m3Root.tr("Restore All", "Khôi phục hết")
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                    color: m3UnhideAllMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                                }
                                MouseArea {
                                    id: m3UnhideAllMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        m3LauncherWin.hiddenSheetOpen = false
                                        Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.clearHiddenApps()))
                                    }
                                }
                            }
                            Rectangle {
                                width: 32; height: 32; radius: 16
                                color: m3HidCloseMa.containsMouse ? m3Root.colPrimaryContainer : m3Root.colLayer2
                                Text { anchors.centerIn: parent; font.family: m3Root.iconFontName; font.pixelSize: 17; text: m3Root.hasSymbols ? "close" : "✕"; color: m3Root.colOnLayer0 }
                                MouseArea { id: m3HidCloseMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: m3LauncherWin.hiddenSheetOpen = false }
                            }
                        }
                    }

                    ListView {
                        id: m3HiddenList
                        width: parent.width; height: parent.height - 44
                        spacing: 6; clip: true
                        model: AppLauncher.hiddenApps || []
                        delegate: Rectangle {
                            id: m3HidRow
                            required property var modelData
                            width: ListView.view.width; height: 48; radius: 14
                            color: m3Root.colLayer2
                            Row {
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                                Image {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 28; height: 28; sourceSize: Qt.size(48, 48); asynchronous: true; cache: true; smooth: true
                                    source: m3HidRow.modelData.target ? ("image://winicon/" + encodeURIComponent(m3HidRow.modelData.target)) : ""
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width - 120; elide: Text.ElideRight
                                    text: m3HidRow.modelData.name || m3HidRow.modelData.target || m3Root.tr("App", "Ứng dụng")
                                    font.family: "Segoe UI"; font.pixelSize: 13; font.weight: Font.DemiBold
                                    color: m3Root.colOnLayer0
                                }
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(76, m3HidRestTxt.implicitWidth + 20); height: 30; radius: 15
                                    color: m3HidRestMa.containsMouse ? m3Root.colPrimary : m3Root.colPrimaryContainer
                                    Text {
                                        id: m3HidRestTxt
                                        anchors.centerIn: parent; text: m3Root.tr("Restore", "Khôi phục")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                                        color: m3HidRestMa.containsMouse ? m3Root.colOnPrimary : m3Root.colPrimary
                                    }
                                    MouseArea {
                                        id: m3HidRestMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const t = String(m3HidRow.modelData.target || "")
                                            if (t !== "")
                                                Qt.callLater(() => m3LauncherWin.preserveScrollAndRun(() => AppLauncher.unhideApp(t)))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // Flow-Style M3 Expressive Right-Click Action Palette (Alt+1..6)
        // =====================================================================
        Rectangle {
            id: m3ActionPaletteOverlay
            anchors.fill: parent; radius: 34
            color: Qt.rgba(0, 0, 0, 0.50)
            visible: m3LauncherWin.actionPaletteOpen && m3LauncherWin.actionTargetItem !== null
            z: 60

            MouseArea { anchors.fill: parent; onClicked: m3LauncherWin.closeActionPalette() }

            Rectangle {
                id: m3ActionPaletteCard
                anchors.centerIn: parent
                width: Math.min(480, parent.width - 56)
                height: 62 + Math.max(46, m3LauncherWin.filteredActions.length * 48) + 18
                radius: 24
                color: m3Root.colLayer0
                border.width: 1.5; border.color: m3Root.colPrimary

                MouseArea { anchors.fill: parent }

                Column {
                    anchors.fill: parent; anchors.margins: 10; spacing: 8

                    // Flow-style top bar: target icon + filter input + search icon
                    Rectangle {
                        width: parent.width; height: 46; radius: 16
                        color: m3Root.colLayer2
                        border.width: 1; border.color: m3Root.colLayer0Border

                        Row {
                            anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10

                            Image {
                                visible: m3LauncherWin.actionTargetItem && m3LauncherWin.actionTargetItem.kind !== "folder"
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24; height: 24; sourceSize: Qt.size(48, 48); asynchronous: true; cache: true; smooth: true
                                source: (m3LauncherWin.actionTargetItem && m3LauncherWin.actionTargetItem.target)
                                        ? ("image://winicon/" + encodeURIComponent(m3LauncherWin.actionTargetItem.target)) : ""
                            }
                            Text {
                                visible: m3LauncherWin.actionTargetItem && m3LauncherWin.actionTargetItem.kind === "folder"
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: m3Root.iconFontName; font.pixelSize: 20
                                text: m3Root.hasSymbols ? "folder" : "📁"
                                color: m3Root.colPrimary
                            }
                            Text {
                                id: m3ActionTargetBadge
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(130, implicitWidth)
                                elide: Text.ElideRight
                                text: m3LauncherWin.actionTargetItem ? (m3LauncherWin.actionTargetItem.name || m3Root.tr("App", "Ứng dụng")) : ""
                                font.family: "Segoe UI"; font.pixelSize: 12; font.weight: Font.Bold
                                color: m3Root.colPrimary
                            }

                            Rectangle { width: 1; height: 20; anchors.verticalCenter: parent.verticalCenter; color: m3Root.colLayer0Border }

                            TextInput {
                                id: m3ActionFilterInput
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.max(80, parent.width - 104 - m3ActionTargetBadge.width)
                                font.family: "Segoe UI"; font.pixelSize: 14
                                color: m3Root.colOnLayer0
                                selectByMouse: true
                                onTextChanged: {
                                    m3LauncherWin.actionQuery = text
                                    m3LauncherWin.actionSelectedIdx = 0
                                }
                                Keys.onEscapePressed: m3LauncherWin.closeActionPalette()
                                Keys.onUpPressed: {
                                    const n = m3LauncherWin.filteredActions.length
                                    if (n > 0)
                                        m3LauncherWin.actionSelectedIdx = (m3LauncherWin.actionSelectedIdx - 1 + n) % n
                                }
                                Keys.onDownPressed: {
                                    const n = m3LauncherWin.filteredActions.length
                                    if (n > 0)
                                        m3LauncherWin.actionSelectedIdx = (m3LauncherWin.actionSelectedIdx + 1) % n
                                }
                                Keys.onReturnPressed: {
                                    const list = m3LauncherWin.filteredActions
                                    if (list.length > 0) {
                                        const idx = Math.max(0, Math.min(list.length - 1, m3LauncherWin.actionSelectedIdx))
                                        m3LauncherWin.executeActionRow(list[idx])
                                    }
                                }
                                Keys.onPressed: event => {
                                    if ((event.modifiers & Qt.AltModifier) !== 0) {
                                        let ch = ""
                                        if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9)
                                            ch = String(event.key - Qt.Key_0)
                                        else if (event.key === Qt.Key_R)
                                            ch = "r"
                                        if (ch !== "" && m3LauncherWin.triggerShortcut(ch))
                                            event.accepted = true
                                    }
                                }
                                Text {
                                    visible: parent.text === ""
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: m3Root.tr("Type here to search...", "Nhập để tìm tùy chọn...")
                                    font.family: "Segoe UI"; font.pixelSize: 13
                                    color: m3Root.colOnLayer1; opacity: 0.55
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: m3Root.iconFontName; font.pixelSize: 19
                                text: m3Root.hasSymbols ? "search" : "🔍"
                                color: m3Root.colOnLayer1; opacity: 0.65
                            }
                        }
                    }

                    // Action rows list
                    Column {
                        width: parent.width; spacing: 4
                        Repeater {
                            model: m3LauncherWin.filteredActions
                            delegate: Rectangle {
                                id: m3ActRow
                                required property var modelData
                                required property int index
                                readonly property bool activeRow: index === m3LauncherWin.actionSelectedIdx
                                width: parent.width; height: 44; radius: 14
                                color: activeRow ? m3Root.colPrimaryContainer : "transparent"

                                Row {
                                    anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 12; spacing: 12
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        font.family: m3Root.iconFontName; font.pixelSize: 20
                                        text: m3Root.hasSymbols ? m3ActRow.modelData.icon : m3ActRow.modelData.fallback
                                        color: m3ActRow.activeRow ? m3Root.colPrimary : m3Root.colOnLayer1
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 96; elide: Text.ElideRight
                                        text: m3ActRow.modelData.label
                                        font.family: "Segoe UI"; font.pixelSize: 13; font.weight: m3ActRow.activeRow ? Font.Bold : Font.DemiBold
                                        color: m3ActRow.activeRow ? m3Root.colPrimary : m3Root.colOnLayer0
                                    }
                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        height: 24; width: m3ActKeyTxt.implicitWidth + 14; radius: 8
                                        color: m3ActRow.activeRow ? m3Root.colLayer0 : m3Root.colLayer2
                                        border.width: 1; border.color: m3Root.colLayer0Border
                                        Text {
                                            id: m3ActKeyTxt
                                            anchors.centerIn: parent
                                            text: m3ActRow.modelData.shortcut
                                            font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.DemiBold
                                            color: m3Root.colOnLayer1
                                        }
                                    }
                                }

                                MouseArea {
                                    id: m3ActRowMa
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onEntered: m3LauncherWin.actionSelectedIdx = m3ActRow.index
                                    onClicked: m3LauncherWin.executeActionRow(m3ActRow.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        // =====================================================================
        // Floating M3 Drag Ghost (Group / Multi-Drag / Folder Drag-Out)
        // =====================================================================
        Item {
            id: m3DragGhost
            readonly property int stackCount: (m3LauncherWin.draggingTargets && m3LauncherWin.draggingTargets.length > 0)
                ? m3LauncherWin.draggingTargets.length : 1
            visible: m3LauncherWin.draggingApp !== null
            x: m3LauncherWin.dragGhostX - width * 0.5
            y: m3LauncherWin.dragGhostY - 36
            width: 80; height: 80
            scale: 1.08
            z: 80

            Rectangle {
                visible: m3DragGhost.stackCount > 1
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: 6
                anchors.verticalCenterOffset: 5
                rotation: 6
                width: 64; height: 64; radius: 18
                color: m3Root.colLayer2
                border.width: 1.5; border.color: m3Root.colPrimary
            }

            Rectangle {
                anchors.centerIn: parent
                width: 66; height: 66; radius: 18
                color: m3LauncherWin.dragOutsideFolder ? Qt.rgba(0.95, 0.25, 0.35, 0.22) : m3Root.colLayer0
                border.width: 2
                border.color: m3LauncherWin.dragOutsideFolder ? "#F43F5E" : m3Root.colPrimary
            }

            Image {
                anchors.centerIn: parent
                width: 48; height: 48; sourceSize: Qt.size(48, 48); smooth: true
                source: (m3LauncherWin.draggingApp && m3LauncherWin.draggingApp.target)
                        ? ("image://winicon/" + encodeURIComponent(m3LauncherWin.draggingApp.target)) : ""
            }

            Rectangle {
                visible: m3DragGhost.stackCount > 1
                anchors.right: parent.right; anchors.top: parent.top
                width: Math.max(22, m3GhostCountTxt.implicitWidth + 10)
                height: 22; radius: 11
                color: m3Root.colPrimary
                Text {
                    id: m3GhostCountTxt
                    anchors.centerIn: parent
                    text: String(m3DragGhost.stackCount)
                    font.family: "Segoe UI"; font.pixelSize: 11; font.weight: Font.Bold
                    color: m3Root.colOnPrimary
                }
            }

            Rectangle {
                visible: m3LauncherWin.dragOutsideFolder
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.bottom; anchors.topMargin: 4
                height: 22; width: m3DropRemoveTxt.implicitWidth + 16; radius: 11
                color: "#F43F5E"
                Text {
                    id: m3DropRemoveTxt
                    anchors.centerIn: parent
                    text: m3Root.tr("Remove from folder", "Xóa khỏi thư mục")
                    font.family: "Segoe UI"; font.pixelSize: 10; font.weight: Font.Bold
                    color: "#FFFFFF"
                }
            }
        }
    }
}
