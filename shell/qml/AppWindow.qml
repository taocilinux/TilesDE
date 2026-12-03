import QtQuick
import QtWayland.Compositor
import QtWayland.Compositor.XdgShell
import FlowShell

// One Wayland toplevel as a card in the shell. The window is a real QML item, so the shell animates it exactly like its
// own pages: it grows out of the tapped tile (appP), follows the back-swipe, shrinks on swipe-up, and a snapshot
// stands in for it in the app switcher and while it closes.
Item {
    id: w
    required property var layerRef
    required property var toplevel
    required property var xdg
    required property int wid
    readonly property string appId: toplevel ? toplevel.appId : ""
    readonly property string title: toplevel ? toplevel.title : ""
    property bool registered: false       // mapped at least once
    property bool dead: false             // client gone, snapshot only (finishes its close animation)
    property string thumb: ""             // image:// url of the last snapshot (switcher card, ghost)
    readonly property bool current: layerRef.cardId === wid
    readonly property alias surface: surf
    width: layerRef.width; height: layerRef.height
    visible: current
    z: current ? 1 : 0

    readonly property real frameW: layerRef.width
    readonly property real frameH: Math.max(100, layerRef.height - layerRef.topInset - layerRef.bottomInset - layerRef.kbH)
    function configure() {
        if (dead || !toplevel) return
        toplevel.sendMaximized(Qt.size(Math.round(frameW), Math.round(frameH)))
    }
    onFrameHChanged: configure()
    onFrameWChanged: configure()
    Component.onCompleted: configure()

    // ---- animation (same maths as AppPage) -----------------------------------------------------------------------
    readonly property rect from: layerRef.from
    readonly property bool zoom: !layerRef.shrink && !Theme.reduceMotion && from.width > 8 && from.height > 8 && from.width < width * 1.5
    readonly property real f: Math.max(0, Math.min(1, layerRef.p))
    readonly property real rx: zoom ? from.x * (1 - f) : 0
    readonly property real ry: zoom ? from.y * (1 - f) : 0
    readonly property real rw: zoom ? from.width + (width - from.width) * f : width
    readonly property real rh: zoom ? from.height + (height - from.height) * f : height

    Item {
        id: reveal
        x: w.rx; y: w.ry; width: w.rw; height: w.rh
        clip: w.zoom
        opacity: w.zoom ? Math.min(1, w.f / 0.1) : (layerRef.shrink ? 1 : Math.max(0, Math.min(1, w.f * 1.6)))
        Item {
            id: content
            width: w.width; height: w.height
            transformOrigin: Item.TopLeft
            scale: w.zoom ? w.rw / w.width : (layerRef.shrink ? 0.5 + 0.5 * w.f : 1)
            x: layerRef.shrink && !w.zoom ? (w.width - w.width * scale) / 2 : 0
            y: layerRef.shrink && !w.zoom ? (w.height - w.height * scale) / 2 : 0
            Rectangle { anchors.fill: parent; color: "black" }
            Item {
                id: frame
                x: 0; y: layerRef.topInset; width: w.frameW; height: w.frameH
                clip: true
                Image { anchors.fill: parent; source: w.dead ? w.thumb : ""; visible: w.dead; fillMode: Image.Stretch }
                ShellSurfaceItem {
                    id: surf
                    anchors.fill: parent
                    shellSurface: w.xdg
                    autoCreatePopupItems: true
                    visible: !w.dead
                    inputEventsEnabled: w.current && !w.dead && layerRef.p > 0.9
                    focus: w.current
                    onSurfaceDestroyed: layerRef.windowDestroyed(w)
                }
            }
            // accent plate while the card is still tile-sized
            Rectangle { anchors.fill: parent; color: Theme.accent; visible: w.zoom; opacity: 1 - Math.min(1, w.f / 0.55) }
        }
    }

    // ---- surface events -------------------------------------------------------------------------------------------
    Connections {
        target: w.xdg ? w.xdg.surface : null
        function onHasContentChanged() { if (w.xdg.surface.hasContent && !w.registered) { w.registered = true; layerRef.windowMapped(w) } }
    }
    Connections {
        target: w.toplevel
        function onAppIdChanged() { layerRef.touch() }
        function onTitleChanged() { layerRef.touch() }
    }
    Component.onDestruction: if (layerRef) layerRef.touch()

    // ---- snapshots (switcher card, close ghost) -------------------------------------------------------------------
    function snap() {
        if (dead || !registered || !visible || surf.width < 8) return
        surf.grabToImage(function (r) { if (r) w.thumb = r.url }, Qt.size(Math.round(surf.width / 2), Math.round(surf.height / 2)))
    }
    Timer { interval: 1500; repeat: true; running: w.current && w.registered && !w.dead && layerRef.p > 0.99; onTriggered: w.snap() }
}
