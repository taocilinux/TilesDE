import QtQuick
import QtQuick.Window
import FlowShell
import "apps/index.js" as NativeApps

Window {
    id: win
    visible: true
    // FLOWDE_SIZE=WxH sets the window size; the UI keeps its 540 px design width and scales to fit.
    width: StartSize.width; height: StartSize.height
    color: "black"
    title: HydrogenMode ? "HydrogenDE" : "TilesDE"

    // "lock" | "home" | "switcher" | "app"
    readonly property var home: homeLoader.item
    property var openApps: []
    property string appName: ""
    property rect appRect: Qt.rect(240, 560, 62, 62)
    property bool appLaunching: false
    property bool appDrag: false
    property bool appSwipe: false      // left-edge back swipe in progress (finger drives appP)
    property real appP: 0
    // response ~0.4 s, damping ratio ~0.85 (see docs/mobile-motion.md)
    // appP is the goal (set by gestures and page changes); appS is what is drawn: a real spring (SpringValue) that keeps
    // velocity when retargeted, and follows the finger exactly while a drag is active. Opening vs closing use different
    // spring tunes (Android SystemUI launch: k~450, zeta~0.96).
    readonly property real appS: appSpring.value
    SpringValue {
        id: appSpring
        target: win.appP
        rigid: win.appDrag || win.appSwipe
        instant: Theme.reduceMotion
        stiffness: win.appP > 0.5 ? 420 : 520
        dampingRatio: win.appP > 0.5 ? 0.94 : 0.98
    }
    function swPicked(n) { appRect = Qt.rect(root.width / 2 - 31, root.height / 2 - 31, 62, 62); if (!extPick(n)) openApp(n, appRect, false) }
    function swClosedAll() { openApps = []; wmSend("closeall"); page = "home" }
    function swClosedOne(n) { const w = extWins.find(o => o._n === n); if (w) wmSend("close " + w.id); else openApps = openApps.filter(x => x !== n) }
    // Starts on touch-up, never waits for the app: one progress value (appP) drives the shared element.
    function openApp(name, rect, launching) {
        if (name === "Settings") { openSettings(""); return }
        wmSend("from " + Math.round(rect.x) + " " + Math.round(rect.y) + " " + Math.round(rect.width) + " " + Math.round(rect.height))
        // installed (third-party) app: start it through the app model; its window is placed by tiles-wm
        if (NativeApps.source(name) === "" && !launching && typeof Apps !== "undefined" && Apps) {
            for (let i = 0; i < Apps.count; i++) {
                const a = Apps.get(i)
                if (a && a.name === name) {
                    if (extPick(name, a.appId)) return
                    Apps.launch(i); launching = true
                    break
                }
            }
        }
        if (openApps.indexOf(name) < 0) openApps = openApps.concat([name])
        appName = name; appRect = rect; appLaunching = !!launching; shadeP = 0; page = "app"
        if (launching) launchTimer.restart()
    }
    // Settings app: full-screen layer above apps, below the status bar. "" keeps its current page.
    property bool settingsOpen: false
    property string overlay: ""        // "" | "controls"
    function openSettings(name) {
        shadeP = 0; home.searchOpen = false; overlay = ""
        if (page === "lock") page = "home"
        if (!settingsOpen) settings.reset()
        settingsOpen = true
        if (name !== "") settings.open(name)
        settings.forceActiveFocus()
    }
    function closeSettings() { settingsOpen = false; settings.goHome(true) }
    // first vertical Flickable on screen inside item (the visible pivot page)
    function _vflick(item) {
        for (let i = 0; i < item.children.length; ++i) {
            const c = item.children[i]
            if (!c.visible) continue
            if (c.flickableDirection === Flickable.VerticalFlick && c.contentHeight !== undefined) {
                const pt = c.mapToItem(root, 0, 0)
                if (pt.x > -10 && pt.x < root.width / 2) return c
            }
            const r = _vflick(c); if (r) return r
        }
        return null
    }
    function scrollSettings(v) {
        const f = _vflick(settingsOpen ? settings : root); if (!f) return false
        const max = Math.max(0, f.contentHeight - f.height)
        f.contentY = v === "end" ? max : v === "top" ? 0 : Math.max(0, Math.min(max, Number(v)))
        return true
    }
    // Third-party app windows (firefox, foot, ...): tools/tiles-wm.py keeps them inside this window and writes its state to
    // $XDG_RUNTIME_DIR/tiles-wm.json; commands go to its fifo. extShown = sway con_id of the visible one (0 = none).
    property var extWins: []
    property int extShown: 0
    // Compositor mode (CompositorMode): the shell itself is the Wayland compositor (CompositorLayer.qml); tiles-wm.py is only
    // used when the shell runs as a client under Sway.
    readonly property var comp: compLoader.item
    property string wmScript: {
        if (CompositorMode) return ""
        const c = [Sys.home() + "/flowde-shell-build/tools/tiles-wm.py", "/usr/share/tilesde/tiles-wm.py"]
        for (const f of c) if (Sys.exists(f)) return f
        return ""
    }
    function wmSend(cmd) { if (comp) { comp.command(cmd); return } Sys.launch("sh", ["-c", 'echo "$0" > "${XDG_RUNTIME_DIR:-/run/user/1000}/tiles-wm.fifo"', cmd]) }
    readonly property var extNames: extWins.map(w => w._n)
    function extPick(name, appId) {
        const id = (appId || "").replace(/\.desktop$/, "").toLowerCase(), nm = name.toLowerCase()
        const w = extWins.find(o => o._n === name || (id !== "" && o.app_id.toLowerCase() === id) || o.app_id.toLowerCase() === nm)
        if (w) wmSend("show " + w.id)
        return !!w
    }
    function applyWm(d) {
        const l = d.wins; for (let i = 0; i < l.length; ++i) l[i]._n = l[i].app_id.charAt(0).toUpperCase() + l[i].app_id.slice(1)
        const seen = {}
        for (const w of l) { if (seen[w._n]) w._n += " " + w.id; seen[w._n] = 1 }
        const was = win.extShown
        win.extWins = l; win.extShown = d.shown
        if (d.shown > 0 && was !== d.shown && win.page === "lock") win.page = "home"
        if (d.shown > 0 && win.appLaunching) { launchTimer.stop(); win.appLaunching = false; win.openApps = win.openApps.filter(x => x !== win.appName) }
        if (d.shown > 0) {
            win.shadeP = 0
            if (!win.comp) win.page = win.page === "switcher" ? "home" : win.page
            else if (win.page !== "app") { win.appName = (l.find(o => o.id === d.shown) || {})._n || ""; win.page = "app" }   // window opened from the switcher / by itself
        }
    }
    Timer {
        interval: 400; repeat: true; running: win.wmScript !== "" && !win.asleep; triggeredOnStart: true
        onTriggered: {
            const t = Sys.readText(Sys.runtimeDir() + "/tiles-wm.json", 65536)
            if (t === "" || t === win._extRaw) return
            win._extRaw = t
            try { win.applyWm(JSON.parse(t)) } catch (e) {}
        }
    }
    Connections { target: win.comp; ignoreUnknownSignals: true; function onWmChanged() { win.applyWm(win.comp.wmState()) } }
    property string _extRaw: ""
    Timer { id: launchTimer; interval: 8000; onTriggered: if (win.appLaunching) win.gesture("home") }
    
    property string page: ["shade","centre","search","apps","edit","alpha"].indexOf(StartPage) >= 0 ? "home" : StartPage
    property real lockP: StartPage === "lock" ? 0 : 1
    property real shadeP: StartPage === "shade" ? 1 : 0
    property real switchP: StartPage === "switcher" ? 1 : 0
    property bool lockDragging: false
    property bool navOn: StartPage !== "lock"     // nav buttons arrive after the tiles when unlocking
    Timer { id: navDelay; interval: 380; onTriggered: win.navOn = win.lockP > 0.9 }
    onLockPChanged: { if (lockP < 0.9) { navOn = false; navDelay.stop() } else if (!navOn && !navDelay.running) navDelay.start() }
    onPageChanged: { lockP = page === "lock" ? 0 : 1; switchP = page === "switcher" ? 1 : 0; appP = page === "app" ? 1 : 0 }

    Behavior on lockP { enabled: !win.lockDragging && !Theme.reduceMotion; NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
    Behavior on shadeP { enabled: !shadeDrag.active && !shadeCloseDrag.active && !Theme.reduceMotion; SpringAnimation { spring: 3.4; damping: 0.3; epsilon: 0.002 } }
    Behavior on switchP { enabled: !Theme.reduceMotion; SpringAnimation { spring: 3.2; damping: 0.32; epsilon: 0.002 } }

    Component.onCompleted: {
        if (wmScript !== "") Sys.launch("python3", [wmScript])
        Theme.select(StartTheme)
        Theme.dark = StartDark
        Theme.backdrop = bsrc
        Theme.backdropItem = wall
        Theme.glass = Services.glassQuality
        Theme.reduceTransparency = Services.reduceTransparency
        Theme.reduceMotion = Services.reduceMotion
        Qt.callLater(win.applyStart)
    }
    function applyStart() {
        if (StartPage === "search") home.searchOpen = true
        else if (StartPage === "apps") home.showApps()
        else if (StartPage === "edit") home.start.enterEdit()
        else if (StartPage === "alpha") { home.showApps(); home.allApps.alpha.open = true }
    }
    property bool powerMenu: false
    Binding { target: Theme; property: "animPause"; value: win.asleep || win.appS > 0.99 }
    property bool asleep: false          // screen off: stop idle animations/timers
    property real powerY: 0
    function screenCmd(v) {
        if (v === "powermenu") { shadeP = 0; powerY = 0; powerMenu = true; return }
        if (v === "wake") { asleep = false; return }
        if (v === "sleep") { asleep = true; powerMenu = false; shadeP = 0; settingsOpen = false; overlay = ""; page = "lock"; return }
        if (v === "settings") { openSettings("home"); return }
        if (v === "settings-theme") { openSettings("start+theme"); return }
        if (v === "settings-lock") { openSettings("lock screen"); return }
        if (v === "groups") { openSettings("start+theme"); scrollLater.restart(); return }
        if (v === "controls") { settingsOpen = false; shadeP = 0; if (page === "lock") page = "home"; overlay = "controls"; return }
        if (v.indexOf("settings-") === 0) { openSettings(v.substring(9)); return }
        settingsOpen = false; overlay = ""
        home.searchOpen = false; home.allApps.closeOverlays()
        if (v !== "edit" && home.start.editing) home.start.exitEdit()
        if (v === "shade" || v === "centre") { shadeP = 1; return }
        shadeP = 0
        if (v === "search") { page = "home"; home.showStart(); home.searchOpen = true }
        else if (v === "apps") { page = "home"; home.showApps() }
        else if (v === "alpha") { page = "home"; home.showApps(); home.allApps.alpha.open = true }
        else if (v === "edit") { page = "home"; home.showStart(); home.start.enterEdit() }
        else if (v === "home") { page = "home"; home.showStart() }
        else page = v
    }
    Connections {
        target: Services
        function onChanged() {
            Theme.glass = Services.glassQuality
            Theme.reduceTransparency = Services.reduceTransparency
            Theme.reduceMotion = Services.reduceMotion
        }
        function onGesture(name) { win.gesture(name) }
        // Keys: theme, open, screen, settings (page name|back|home), scroll (px|top|end), get (config|<key>),
        // Start keys (select closesheet tilesize unpintile tilepicture tilelabel), else Personalise.command
        // (preset scheme accent amoled gap radius opacity columns labels badges grain flip weight case motion photo reset ...).
        function onCommand(k, v) {
            if (k === "theme") Theme.select(v)
            else if (k === "open") win.openApp(v, Qt.rect(root.width / 2 - 31, root.height * 0.2, 62, 62), false)
            else if (k === "screen") win.screenCmd(v)
            else if (k === "lockp") { win.lockDragging = true; win.lockP = parseFloat(v) }
            else if (k === "settings") { if (v === "back") settings.back(); else if (v === "close") win.closeSettings(); else win.openSettings(v) }
            else if (k === "scroll") win.scrollSettings(v)
            else if (k === "shot") win.contentItem.grabToImage(function(r) { r.saveToFile(v) })   // test hook: PNG of the window
            else if (k === "get") Services.send(JSON.stringify({ get: v, value: (v === "config" || v === "all" || v === "") ? Personalise.toMap() : Personalise.get(v) }))
            else if (["select", "closesheet", "tilesize", "unpintile", "tilepicture", "tilelabel"].indexOf(k) >= 0) home.start.command(k, v)
            else if (["glass", "reduceTransparency", "reduceMotion"].indexOf(k) >= 0) return
            else if (!Personalise.command(k, String(v))) console.info("tilesde: unknown or invalid command", k, v)
        }
    }

    // on-screen keyboard: shown while a text field has focus (TilesKeyboard types into that field)
    property bool extOsk: false
    onExtShownChanged: if (extShown <= 0) extOsk = false
    readonly property Item focusTarget: {
        if (comp && (comp.imActive || (win.extOsk && win.extShown > 0))) return comp.imTarget          // focused Wayland client field (text-input-v3)
        const f = win.activeFocusItem
        return (f && typeof f.cursorPosition === "number" && typeof f.insert === "function" && !f.readOnly) ? f : null
    }
    property bool oskDismissed: false
    onFocusTargetChanged: oskDismissed = false
    // keyboard belongs to the app when the focused field lives inside it: it rides the app frame off screen
    function inApp(it) { while (it) { if (it === appPage || (comp && it === comp)) return true; it = it.parent } return false }
    readonly property bool kbInApp: focusTarget !== null && inApp(focusTarget)
    onAppSChanged: if (appS < 0.01 && page !== "app" && kbInApp) win.contentItem.forceActiveFocus()

    // snapshots of in-shell apps for the switcher cards, taken as the app page is left
    property var nativeThumbs: []
    property bool swHeld: false
    function snapApp() {
        if (page !== "app" || comp || appName === "") return
        const n = appName
        appPage.grabToImage(function (r) {
            if (!r) return
            win.nativeThumbs = win.nativeThumbs.filter(o => o._n !== n).concat([{ _n: n, thumb: r.url }])
        }, Qt.size(Math.round(root.width / 2), Math.round(root.height / 2)))
    }
    function gesture(name) {
        if (name === "home" || name === "switcher") snapApp()
        if (extShown > 0 && name !== "back") wmSend("hide")          // app windows stay running, listed in the switcher
        if (name === "back") { if (page !== "lock" || kb.shown || shadeP > 0.5) backStack(); return }
        if (page === "lock" && name !== "shade" && name !== "qs") return
        if (overlay !== "" && name === "home") { overlay = ""; return }
        if (settingsOpen && (name === "home" || name === "switcher")) closeSettings()
        if (name === "home") {
            shadeP = 0; home.searchOpen = false; home.allApps.closeOverlays()
            const wasStart = (page === "home" && home.pagerP < 0.5 && !home.start.editing)
            if (page === "home") home.start.exitEdit()
            page = "home"; home.showStart()
            if (wasStart) home.start.scrollTop()
        }
        else if (name === "switcher") { shadeP = 0; page = "switcher" }
        else if (name === "shade" || name === "qs") shadeP = 1
        else if (name === "search") { shadeP = 0; page = "home"; home.searchOpen = !home.searchOpen }
    }
    // Back: the first closer that has something to close consumes the gesture (topmost layer first).
    function backStack() {
        const closers = [
            () => { if (!powerMenu) return false; powerMenu = false; return true },
            () => { if (!kb.shown) return false; oskDismissed = true; extOsk = false; return true },          // keyboard
            () => { if (extShown <= 0) return false; wmSend("close " + extShown); return true },             // third-party window
            () => { if (shadeP <= 0.5) return false; shadeP = 0; return true },                              // shade / quick settings
            () => { if (overlay === "") return false; overlay = ""; return true },                           // overlay (controls gallery)
            () => { if (!settingsOpen) return false; settings.back(); return true },                         // settings pages
            () => page === "app" && appPage.systemBack(),                                                    // app inner view
            () => { if (page !== "app") return false; page = "home"; return true },                          // app
            () => { if (page !== "switcher") return false; page = "home"; return true },                     // switcher
            () => page === "home" && home.goBack()                                                           // search / apps / edit
        ]
        for (const close of closers) if (close()) return true
        return false
    }

    // Native session (compositor mode): power button, idle, lock-before-sleep, volume keys, rotation
    function screenSleep() { if (Session.screenOn) { screenCmd("sleep"); lockP = 0; Session.screenOff() } }
    Connections {
        target: Session
        function onPowerPressed() { if (Session.screenOn) win.screenSleep(); else Session.screenWake() }
        function onPowerHeld() { win.screenCmd("powermenu") }
        function onScreenOnChanged() { win.asleep = !Session.screenOn }
        function onIdle() { win.screenSleep() }
        function onLockRequested() { win.screenSleep() }
        function onVolumeKey(d) { Services.volume = Services.volume + d * 0.06 }
    }
    Rectangle { anchors.fill: parent; z: 1000; color: "black"; visible: CompositorMode && !Session.screenOn
        MouseArea { anchors.fill: parent; onClicked: Session.screenWake() } }
    Timer { id: scrollLater; interval: Theme.turnstileMs + 400; onTriggered: win.scrollSettings("end") }

    Item {
        id: root
        // design width 540; height follows the window aspect
        width: 540; height: Math.round(win.height * 540 / Math.max(1, win.width))
        scale: win.width / 540; transformOrigin: Item.TopLeft
        Wallpaper { id: wall; anchors.fill: parent; visible: HydrogenMode || win.lockP < 0.995; active: win.appS < 0.99 }
        Rectangle { anchors.fill: parent; color: "black"; opacity: HydrogenMode ? 0 : win.lockP }
        // one shared, quarter-resolution snapshot of the wallpaper feeds every glass panel
        ShaderEffectSource {
            id: bsrc
            sourceItem: wall; live: false; visible: false
            width: root.width; height: root.height
            textureSize: Qt.size(Math.max(1, root.width / 4), Math.max(1, root.height / 4))
            smooth: true
            Timer { interval: 4000; running: !Theme.reduceMotion && Theme.quality < 2 && !win.asleep && win.appS < 0.99; repeat: true; onTriggered: bsrc.scheduleUpdate() }
            Connections { target: Theme; function onWallpaperSourceChanged() { Qt.callLater(bsrc.scheduleUpdate) } function onNameChanged() { Qt.callLater(bsrc.scheduleUpdate) } function onDarkChanged() { Qt.callLater(bsrc.scheduleUpdate) } }
            Timer { interval: 400; running: true; onTriggered: bsrc.scheduleUpdate() }
        }

        Loader {
            id: homeLoader
            anchors.fill: parent
            sourceComponent: HydrogenMode ? hydComp : tilesComp
            // hidden under a full-screen Settings/controls layer: 3D tile flips otherwise poke through it
            visible: win.overlay === "" && !(win.settingsOpen && settings.opacity > 0.99)
            opacity: win.page === "switcher" ? 0.0 : 1      // lock screen is opaque and slides off, revealing this
            scale: (HydrogenMode ? 1 : (Theme.tiles ? 1 : 0.96 + 0.04 * win.lockP * (1 - win.switchP * 0.6))) * (1 - 0.06 * win.appS)
            transform: Translate { x: win.appDrag ? 0 : -0.3 * root.width * win.appS }   // shifts left under a sliding app page
        }
        Component { id: tilesComp
            HomeScreen {
                anchors.fill: parent
                topInset: 28; bottomInset: 56; kbH: kb.visibleH
                dim: 0.28 * win.appS
                onLaunched: (n, r, real) => win.openApp(n, r, real)
                Connections { target: allApps; function onSearchRequested() { win.gesture("search") } }
            } }
        Component { id: hydComp
            HydrogenHome {
                anchors.fill: parent
                topInset: 28; bottomInset: 56; kbH: kb.visibleH
                dim: 0.28 * win.appS
                onLaunched: (n, r, real) => { Session.haptic("button-pressed"); win.openApp(n, r, real) }
            } }
        Loader {
            anchors.fill: parent
            opacity: win.switchP
            scale: 0.9 + 0.1 * win.switchP
            sourceComponent: HydrogenMode ? hSwComp : swComp
            onLoaded: item.anchors.fill = this
        }
        Component { id: swComp; AppSwitcher { running: win.openApps.concat(win.extNames); thumbs: win.extWins.concat(win.nativeThumbs)
            onPicked: (n) => win.swPicked(n); onClosedAll: win.swClosedAll(); onClosedOne: (n) => win.swClosedOne(n) } }
        Component { id: hSwComp; HSwitcher { running: win.openApps.concat(win.extNames); thumbs: win.extWins.concat(win.nativeThumbs)
            onPicked: (n) => win.swPicked(n); onClosedAll: win.swClosedAll(); onClosedOne: (n) => win.swClosedOne(n) } }
        // Wayland windows of third-party apps (compositor mode only)
        Loader {
            id: compLoader
            anchors.fill: parent; z: 15.5   // above AppPage (launch placeholder)
            Component.onCompleted: if (CompositorMode) setSource("CompositorLayer.qml", {
                host: win, p: Qt.binding(() => win.appS), from: Qt.binding(() => win.appRect), shrink: Qt.binding(() => win.appDrag),
                kbH: Qt.binding(() => kb.visibleH), autoShow: Qt.binding(() => win.page !== "lock") })
        }
        AppPage { id: appPage; anchors.fill: parent; enabled: win.page === "app"; name: win.appName; from: win.appRect; p: win.appS; sw: root.width; sh: root.height; launching: win.appLaunching; kbH: kb.visibleH; z: 15; shrink: win.appDrag; onBack: win.gesture("home") }
        SettingsApp {
            id: settings
            anchors.fill: parent; anchors.bottomMargin: 56 + kb.visibleH; z: 16
            topInset: 36
            visible: opacity > 0.01
            enabled: win.settingsOpen
            opacity: win.settingsOpen ? 1 : 0
            scale: win.settingsOpen ? 1 : 0.94
            Behavior on opacity { enabled: !Theme.reduceMotion; NumberAnimation { duration: Theme.turnstileMs; easing.type: Easing.OutCubic } }
            Behavior on scale { enabled: !Theme.reduceMotion; NumberAnimation { duration: Theme.turnstileMs; easing.type: Easing.OutCubic } }
            onClosed: win.closeSettings()
        }
        Rectangle {
            anchors.fill: parent; z: 17; color: Theme.pageBg
            visible: win.overlay === "controls"
            Loader { anchors.fill: parent; anchors.topMargin: 36; anchors.bottomMargin: 56; active: parent.visible; sourceComponent: ControlsGallery {} }
        }
        Loader { id: lockLoader; anchors.fill: parent; z: 19
            sourceComponent: HydrogenMode ? hLockComp : lockComp }
        Component { id: lockComp; LockScreen { progress: win.lockP; asleep: win.asleep } }
        Component { id: hLockComp; HLock { progress: win.lockP; asleep: win.asleep } }

        // left-edge back swipe: current page follows the finger, the previous one peeks beneath
        EdgeBackGesture {
            id: edgeBack
            z: 18; span: root.width
            anchors { left: parent.left; top: parent.top; topMargin: 60; bottom: parent.bottom; bottomMargin: 56 }
            enabled: win.overlay === "" && win.shadeP < 0.05 && !kb.shown && win.lockP > 0.9
                     && (win.settingsOpen ? settings.depth > 1 : win.page === "app")
            onMoved: (f) => { if (win.settingsOpen) settings.dragBack(f); else { win.appSwipe = true; win.appP = 1 - f } }
            onFinished: (commit) => {
                if (win.settingsOpen) { settings.endBack(commit); return }
                win.appSwipe = false
                if (commit && !appPage.systemBack()) win.gesture("home")
                else if (win.page === "app") win.appP = 1       // cancelled, or the app closed an inner view instead
            }
        }

        // lock: swipe up. Full-size pickable layer so the home screen underneath never takes the touch.
        // MouseArea (touch is delivered as synthesized mouse), follows the finger 1:1, releases into the spring on lockP.
        Item {
            id: lockArea
            anchors.fill: parent; z: 19
            enabled: win.page === "lock"; visible: win.page === "lock"
            property real vy: 0
            DragHandler {
                id: lockDrag
                target: null; xAxis.enabled: false; dragThreshold: 2
                grabPermissions: PointerHandler.CanTakeOverFromAnything
                onTranslationChanged: if (active) {
                    lockArea.vy = centroid.velocity.y
                    win.lockP = Math.max(0, Math.min(1, -translation.y / root.height))
                }
                onActiveChanged: {
                    if (active) { win.lockDragging = true; return }
                    win.lockDragging = false
                    if (win.lockP > 0.25 || lockArea.vy < -900) win.page = "home"
                    else { win.page = "lock"; win.lockP = 0 }
                }
            }
        }

        StatusBar { id: sbar; anchors { top: parent.top; left: parent.left; right: parent.right } z: 20; ink: win.lockP < 0.5 ? "white" : Theme.text }
        // top-edge pull for shade
        Item {
            z: 21; anchors { top: parent.top; left: parent.left; right: parent.right } height: 44
            DragHandler {
                id: shadeDrag
                enabled: win.page !== "lock"
                target: null; xAxis.enabled: false
                onTranslationChanged: if (active) win.shadeP = Math.max(0, Math.min(1, translation.y / (root.height * 0.4)))
                onActiveChanged: if (!active) win.shadeP = win.shadeP > 0.3 ? 1 : 0
            }
        }
        Item {
            id: shadeHost; z: 30; anchors.fill: parent; visible: win.shadeP > 0.001
            Loader { anchors.fill: parent; sourceComponent: HydrogenMode ? hShadeComp : shadeComp }
            // swipe up on shade closes it
            DragHandler {
                id: shadeCloseDrag
                enabled: win.shadeP > 0.05
                target: null; xAxis.enabled: false
                onTranslationChanged: if (active) win.shadeP = Math.max(0, Math.min(1, 1 + translation.y / (root.height * 0.4)))
                onActiveChanged: if (!active) win.shadeP = win.shadeP > 0.7 ? 1 : 0
            }
        }
        Component { id: shadeComp; Shade { width: root.width; height: root.height; progress: win.shadeP
            onOpenSettings: win.openSettings("home"); onLockRequested: { win.shadeP = 0; win.page = "lock"; win.lockP = 0 } } }
        Component { id: hShadeComp; HShade { width: root.width; height: root.height; progress: win.shadeP
            onOpenSettings: win.openSettings("home"); onLockRequested: { win.shadeP = 0; win.page = "lock"; win.lockP = 0 } } }
        // status bar above shade too
        StatusBar { anchors { top: parent.top; left: parent.left; right: parent.right } z: 40; visible: win.shadeP > 0.01; ink: Theme.text }
        TilesKeyboard {
            id: kb; z: 45
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 56 }
            target: win.focusTarget
            shown: win.focusTarget !== null && !win.oskDismissed && win.lockP > 0.9
            onHideRequested: { win.oskDismissed = true; win.extOsk = false }
            transform: Translate { y: win.kbInApp ? Math.max(0, Math.min(1, 1 - win.appS)) * (kb.height + 56) : 0 }
        }
        // keyboard tab for third-party windows (they have no text-input hook yet)
        Rectangle {
            z: 44; visible: win.comp !== null && win.extShown > 0 && !kb.shown && win.lockP > 0.9
            width: 64; height: 26; color: Theme.dark ? "#cc202020" : "#ccdddddd"
            anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 56; rightMargin: 12 }
            Text { anchors.centerIn: parent; text: "\u2328"; color: Theme.text; font.pixelSize: 18 }
            MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: { if (win.comp) { win.extOsk = true; win.oskDismissed = false } } }
        }
        Connections { target: kb; function onVisibleHChanged() { win.wmSend("kb " + (win.extShown > 0 ? Math.round(kb.visibleH) : 0)) } }
        // power menu: hold the power button; swipe down to power off
        Item {
            id: pwr
            z: 60; anchors.fill: parent
            visible: win.powerMenu
            opacity: win.powerMenu ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }
            property bool going: false
            Rectangle { anchors.fill: parent; color: "black"; opacity: 0.88 }
            MouseArea { anchors.fill: parent }
            Rectangle {
                id: pcard
                width: parent.width; height: parent.height
                y: Math.max(0, win.powerY) - (pwr.going ? 0 : 0)
                color: Theme.accent
                Behavior on y { enabled: !pdrag.active && !pwr.going; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Column {
                    anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 120; leftMargin: 36; rightMargin: 36 }
                    spacing: 18
                    Text { text: pwr.going ? "powering off..." : "swipe down to power off"; color: Theme.onColor(Theme.accent); font.pixelSize: 38; font.weight: Font.Light; wrapMode: Text.WordWrap; width: parent.width }
                    Text { visible: !pwr.going; text: "restart"; color: Theme.onColor(Theme.accent); font.pixelSize: 26; opacity: 0.85
                        MouseArea { anchors.fill: parent; anchors.margins: -16; onClicked: { pwr.going = true; Sys.launch("systemctl", ["reboot"]) } } }
                    Text { visible: !pwr.going; text: "cancel"; color: Theme.onColor(Theme.accent); font.pixelSize: 26; opacity: 0.85
                        MouseArea { anchors.fill: parent; anchors.margins: -16; onClicked: win.powerMenu = false } }
                }
                Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 90 } width: 90; height: 6; radius: 3; color: Theme.onColor(Theme.accent); opacity: 0.6; visible: !pwr.going }
                DragHandler {
                    id: pdrag
                    target: null; xAxis.enabled: false
                    enabled: !pwr.going
                    onTranslationChanged: if (active) win.powerY = Math.max(0, translation.y)
                    onActiveChanged: if (!active) {
                        if (win.powerY > root.height * 0.3) { pwr.going = true; win.powerY = root.height; Sys.launch("systemctl", ["poweroff"]) }
                        else win.powerY = 0
                    }
                }
            }
        }
        NavBar {
            z: 50; anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
            visible: opacity > 0.01
            opacity: win.navOn ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220 } }
            ink: Theme.text
            onBack: win.gesture("back")
            onBackHeld: win.gesture("switcher")
            onHome: win.gesture("home")
            onSearch: win.gesture("search")
            Timer { id: holdSw; interval: 320
                onTriggered: if (win.page === "app" && win.appDrag && win.appS < 0.85) { win.swHeld = true; win.appDrag = false; win.gesture("switcher") } }
            onDragged: (dy) => { if (win.page === "app") { holdSw.restart(); win.appDrag = true; win.appP = Math.max(0.15, Math.min(1, 1 - dy / (root.height * 0.6))) } }
            onReleased: (dy, vy) => {
                holdSw.stop()
                if (win.swHeld) { win.swHeld = false; return }
                if (win.page === "app") {
                    win.appDrag = false
                    if (dy > root.height * 0.4 || (dy > root.height * 0.12 && Math.abs(vy) < 350)) win.gesture("switcher")
                    else if (dy > 70 || vy < -900) win.gesture("home"); else win.appP = 1
                } else if (dy > 60) { (dy > root.height * 0.4 || vy >= -900) ? win.gesture("switcher") : win.gesture("home") }
            }
        }
    }
}
