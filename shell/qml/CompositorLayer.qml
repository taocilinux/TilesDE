import QtQuick
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell
import FlowShell

// The shell as a Wayland compositor (QtWayland.Compositor). Third-party windows become AppWindow cards inside the
// shell scene, so they animate, stack and take input like any other shell page. Replaces tools/tiles-wm.py.
// Main drives it: `p` is the shared app progress (appP), `from` the tapped tile, `kbH` the on-screen keyboard height.
// It reports back through state() (same shape tiles-wm.json had) and the signals below.
Item {
    id: layer
    required property var host            // the shell Window (compositor output)
    property real topInset: 28            // status bar
    property real bottomInset: 56         // nav bar
    property real kbH: 0
    property rect from: Qt.rect(240, 560, 62, 62)
    property real p: 0
    property bool shrink: false
    property bool autoShow: true          // map = open (false while the screen is locked)

    property var wins: ({})               // wid -> AppWindow
    property int shownId: 0               // window the user is in (0 = shell)
    property int cardId: 0                // window being drawn (stays set while the close animation runs)
    property int _next: 1
    readonly property bool imActive: ImBridge.active && shownId > 0
    readonly property alias imTarget: imTarget
    signal stateChanged
    signal windowShown(int id)
    signal windowClosed(int id)           // the shown window went away

    function touch() { Qt.callLater(stateChanged) }
    function state() {
        const l = []
        for (const k in wins) { const w = wins[k]; if (w.registered && !w.dead) l.push({ id: w.wid, app_id: w.appId || "app", title: w.title, thumb: w.thumb }) }
        l.sort((a, b) => a.id - b.id)
        return { shown: shownId, wins: l }
    }
    function addWindow(tl, xs) {
        const id = _next++
        wins[id] = winComp.createObject(layer, { layerRef: layer, toplevel: tl, xdg: xs, wid: id })
    }
    function windowMapped(w) { touch(); if (autoShow) show(w.wid) }
    function show(id) {
        const w = wins[id]; if (!w || w.dead) return
        if (cardId !== id && wins[cardId]) wins[cardId].snap()
        shownId = id; cardId = id
        w.surface.forceActiveFocus(); w.surface.takeFocus()
        windowShown(id); touch()
    }
    function hide() {
        const w = wins[shownId]; if (w) w.snap()
        shownId = 0
        host.contentItem.forceActiveFocus()
        touch()
    }
    function close(id) {
        const w = wins[id]; if (!w) return
        if (w.dead) { _destroy(w); return }
        w.toplevel.sendClose()
        // a hung client does not get to keep a card: terminate it after a grace period
        const pid = w.xdg.surface && w.xdg.surface.client ? w.xdg.surface.client.processId : 0
        if (pid > 1) Qt.callLater(() => killTimer.arm(id, pid))
    }
    function closeAll() { for (const k in wins) close(Number(k)) }
    function windowDestroyed(w) {
        if (w.dead) return
        const wasShown = shownId === w.wid
        if (w.registered && w.visible && w.thumb !== "") { w.dead = true; deadTimer.restart() }
        else _destroy(w)
        if (wasShown) { shownId = 0; host.contentItem.forceActiveFocus(); windowClosed(w.wid) }
        touch()
    }
    function _destroy(w) {
        delete wins[w.wid]
        if (cardId === w.wid) cardId = 0
        w.destroy()
        touch()
    }
    // drop ghosts and release the card once the shell is back on screen
    function sweep() {
        for (const k in wins) if (wins[k].dead && (cardId !== wins[k].wid || p < 0.01)) _destroy(wins[k])
        if (shownId === 0 && cardId !== 0 && p < 0.005) cardId = 0
    }
    onPChanged: if (p < 0.02) sweep()
    Timer { id: deadTimer; interval: 1200; onTriggered: layer.sweep() }
    Timer {
        id: killTimer
        interval: 4000
        property int wid: 0; property int pid: 0
        function arm(i, pr) { wid = i; pid = pr; restart() }
        onTriggered: if (layer.wins[wid] && !layer.wins[wid].dead) Sys.run("kill", ["-TERM", String(pid)], 500)
    }
    // text of Wayland clients -> on-screen keyboard
    Binding { target: ImBridge; property: "polling"; value: layer.shownId > 0 }
    ImTarget { id: imTarget; active: layer.imActive }

    // "show <id>" | "hide" | "close <id>" | "closeall" | "from x y w h" | "replace"   (tiles-wm.py command set)
    function command(cmd) {
        const a = cmd.split(" ")
        if (a[0] === "show") show(Number(a[1]))
        else if (a[0] === "hide") hide()
        else if (a[0] === "close") close(Number(a[1]))
        else if (a[0] === "closeall") closeAll()
        else if (a[0] === "from") host.appRect = Qt.rect(Number(a[1]), Number(a[2]), Number(a[3]), Number(a[4]))
    }

    Component { id: winComp; AppWindow {} }

    WaylandCompositor {
        id: comp
        socketName: CompositorSocket
        useHardwareIntegrationExtension: true
        WaylandOutput {
            compositor: comp
            window: layer.host
            sizeFollowsWindow: true
            scaleFactor: Math.max(1, Math.round(layer.host.width / 540))   // surface px = shell px * this; the shell is 540 px wide
        }
        XdgShell {
            onToplevelCreated: (toplevel, xdgSurface) => layer.addWindow(toplevel, xdgSurface)
        }
        XdgDecorationManagerV1 { preferredMode: XdgToplevel.ServerSideDecoration }   // no client-side title bars
        TextInputManager {}
        TextInputManagerV3 {}
        QtTextInputMethodManager {}
        Component.onCompleted: console.info("tilesde: compositor listening on", socketName)
    }
}
