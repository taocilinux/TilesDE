import QtQuick
import FlowShell

// HydrogenDE home: paged icon grid + dock, swipe-up app drawer (springs), search. Same contract as HomeScreen
// (signal launched, searchOpen, pagerP, showApps/showStart/goBack, start/allApps shims) so Main.qml drives either.
Item {
    id: root
    property bool searchOpen: false
    property string query: ""
    property real dim: 0
    property int topInset: 48
    property int bottomInset: 96
    property real kbH: 0
    signal launched(string name, rect r, bool real)

    // ---- Main.qml compat ----
    readonly property bool editing: false
    property real pagerP: drawer.value                 // 0 = home, 1 = drawer
    property bool pagerDrag: false
    property alias start: startShim
    property alias allApps: appsShim
    QtObject { id: startShim; property bool editing: false
        function exitEdit() {} function enterEdit() {} function scrollTop() { pager.set(0) } function command(k, v) {} }
    QtObject { id: appsShim; property bool menuShown: false; property QtObject alpha: QtObject { property bool open: false }
        function closeOverlays() {} signal searchRequested() }
    function showApps() { drawer.target = 1 }
    function showStart() { drawer.target = 0; searchOpen = false; if (pager.page !== 0 && !pager.dragging) pager.set(0) }
    function goBack() {
        if (searchOpen) { searchOpen = false; return true }
        if (drawer.target > 0.5) { drawer.target = 0; return true }
        if (pager.page !== 0) { pager.set(0); return true }
        return false
    }
    function launchByName(name, r) { root.launched(name, r, false) }
    onSearchOpenChanged: { if (searchOpen) { drawer.target = 1; Qt.callLater(() => sInput.forceActiveFocus()) } else { query = ""; sInput.text = ""; sInput.focus = false } }

    // ---- app list ----
    readonly property var builtins: ["Phone","Messages","Camera","Browser","Photos","Music","Maps","Mail","Calendar","Clock","Notes","Files",
        "Weather","Calculator","Contacts","Terminal","Store","Wallet","Videos","Settings","Games","Podcasts","Radio","Reminders","Voice Recorder","Noxal"]
    property var names: []
    function rebuild() {
        const seen = {}, out = []
        const add = n => { const k = n.toLowerCase(); if (!seen[k]) { seen[k] = 1; out.push(n) } }
        for (const b of builtins) add(b)
        try { if (typeof Apps !== "undefined" && Apps) for (let i = 0; i < Apps.count; i++) { const a = Apps.get(i); if (a && a.name) add(a.name) } } catch (e) {}
        names = out
    }
    Component.onCompleted: rebuild()
    Connections { target: (typeof Apps !== "undefined") ? Apps : null; ignoreUnknownSignals: true
        function onCountChanged() { Qt.callLater(root.rebuild) } function onModelReset() { Qt.callLater(root.rebuild) } }
    readonly property var dockNames: ["Phone", "Messages", "Browser", "Camera"]
    readonly property var gridNames: names.filter(n => dockNames.indexOf(n) < 0)
    readonly property var sorted: names.slice().sort((a, b) => a.toLowerCase() < b.toLowerCase() ? -1 : 1)
    readonly property var shown: {
        const q = query.toLowerCase()
        return q === "" ? sorted : sorted.filter(n => n.toLowerCase().indexOf(q) >= 0)
    }

    readonly property int cols: 4
    readonly property int rowsPer: Math.max(3, Math.min(6, Math.floor((height - gridTop - dockH - bottomInset - 24) / 112)))
    readonly property int perPage: cols * rowsPer
    readonly property int pages: Math.max(1, Math.ceil(gridNames.length / perPage))
    readonly property real cellW: width / cols
    readonly property real iconS: 58
    readonly property real gridTop: topInset + 120
    readonly property real dockH: 100
    readonly property real cellH: (height - gridTop - dockH - bottomInset - 24) / rowsPer

    function rectOf(item) { return item.mapToItem(root, 0, 0, item.width, item.height) }
    function open(item, n) { root.launched(n, rectOf(item), false) }

    // drawer spring: 0 home .. 1 drawer
    SpringValue { id: drawer; rigid: drag.active; instant: Theme.reduceMotion; stiffness: 380; dampingRatio: 0.9 }

    // ---- home layer ----
    Item {
        id: homeLayer
        anchors.fill: parent
        scale: 1 - 0.07 * drawer.value; opacity: 1 - 0.85 * Math.min(1, drawer.value * 1.4)
        visible: opacity > 0.01

        Text {   // clock + date, top of page 0
            x: 28; y: root.topInset + 6; opacity: pager.page === 0 ? 1 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            text: Qt.formatTime(clk.now, "h:mm"); color: "white"; font.pixelSize: 54; font.family: Theme.font; font.weight: Font.Light
            Text { anchors { left: parent.left; top: parent.bottom; topMargin: -4 } text: Qt.formatDate(clk.now, "dddd, MMM d"); color: "#ccffffff"; font.pixelSize: 14; font.family: Theme.font }
            Timer { id: clk; property date now: new Date(); interval: 10000; running: true; repeat: true; onTriggered: now = new Date() }
        }

        // paged grid: finger-driven, spring settle
        Item {
            id: pager
            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: dock.top }
            property int page: 0
            readonly property real maxX: (root.pages - 1) * root.width
            property real dragStartX: 0
            function set(p) { page = Math.max(0, Math.min(root.pages - 1, p)); px.target = page * root.width }
            readonly property bool dragging: ph.active
            SpringValue { id: px; rigid: ph.active; instant: Theme.reduceMotion; stiffness: 520; dampingRatio: 0.92 }
            DragHandler {
                id: ph; target: null; yAxis.enabled: false; dragThreshold: 10
                onActiveChanged: {
                    if (active) pager.dragStartX = px.value
                    else {
                        const v = -centroid.velocity.x, moved = px.value - pager.dragStartX
                        pager.set(pager.page + (v > 500 || moved > root.width * 0.3 ? 1 : (v < -500 || moved < -root.width * 0.3 ? -1 : 0)))
                    }
                }
                onTranslationChanged: if (active) px.target = Math.max(-30, Math.min(pager.maxX + 30, pager.dragStartX - translation.x))
            }
            Repeater {
                model: root.pages
                Item {
                    required property int index
                    width: root.width; height: pager.height
                    x: index * root.width - px.value
                    visible: x > -root.width && x < root.width
                    Repeater {
                        model: root.gridNames.slice(index * root.perPage, (index + 1) * root.perPage)
                        HIcon {
                            required property int index
                            required property string modelData
                            label: modelData; size: root.iconS
                            x: (index % root.cols) * root.cellW + (root.cellW - width) / 2
                            y: root.gridTop + Math.floor(index / root.cols) * root.cellH
                            onClicked: root.open(this, modelData)
                        }
                    }
                }
            }
            // swipe up from the grid opens the drawer
            DragHandler {
                id: drag; target: null; xAxis.enabled: false; dragThreshold: 10
                enabled: !root.searchOpen
                onTranslationChanged: if (active) drawer.target = Math.max(0, Math.min(1, -translation.y / (root.height * 0.55)))
                onActiveChanged: if (!active) drawer.target = (drawer.target > 0.3 || centroid.velocity.y < -700) ? 1 : 0
            }
        }

        // page dots
        Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: dock.top; bottomMargin: 4 }
            spacing: 8; visible: root.pages > 1
            Repeater { model: root.pages
                Rectangle { required property int index; width: index === pager.page ? 18 : 6; height: 6; radius: 3
                    color: index === pager.page ? "white" : "#80ffffff"
                    Behavior on width { enabled: !Theme.reduceMotion; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } } } }
        }

        // dock: frosted rounded bar
        Rectangle {
            id: dock
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14; bottomMargin: root.bottomInset + 6 }
            height: 82; radius: 32
            color: "#40ffffff"; border.color: "#30ffffff"; border.width: 1
            Row {
                anchors.centerIn: parent; spacing: 0
                Repeater { model: root.dockNames
                    HIcon { required property string modelData; label: modelData; size: 56; showLabel: false
                        width: (dock.width - 12) / 4; onClicked: root.open(this, modelData) } }
            }
        }
    }

    // ---- drawer ----
    Rectangle {
        id: sheet
        width: parent.width; height: parent.height
        y: (1 - drawer.value) * (height * 0.9)
        radius: 28
        color: Theme.dark ? Qt.rgba(0.06, 0.06, 0.07, 0.94) : Qt.rgba(0.97, 0.97, 0.98, 0.94)
        opacity: Math.min(1, drawer.value * 3)
        visible: drawer.value > 0.01

        Rectangle { width: 36; height: 4; radius: 2; color: Theme.textDim; opacity: 0.5; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 } }
        Rectangle {   // search pill
            id: pill
            x: 20; y: root.topInset + 8; width: parent.width - 40; height: 46; radius: 23
            color: Theme.dark ? "#26ffffff" : "#14000000"
            TextInput {
                id: sInput
                anchors { fill: parent; leftMargin: 20; rightMargin: 20 }
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.text; font.pixelSize: 16; font.family: Theme.font; clip: true
                onTextChanged: root.query = text
                onActiveFocusChanged: if (activeFocus) drawer.target = 1
                Text { visible: !sInput.text && !sInput.activeFocus; text: "Search apps"; color: Theme.textDim; font: sInput.font; anchors.verticalCenter: parent.verticalCenter }
            }
        }
        GridView {
            id: dgrid
            anchors { left: parent.left; right: parent.right; top: pill.bottom; bottom: parent.bottom; topMargin: 14; bottomMargin: root.bottomInset + root.kbH }
            cellWidth: width / root.cols; cellHeight: 100
            clip: true; model: root.shown; boundsBehavior: Flickable.DragOverBounds
            flickDeceleration: 2800; maximumFlickVelocity: 7000
            // pull down at the top closes the drawer
            onContentYChanged: if (draggingVertically && contentY < -60 && drawer.target > 0.5) { drawer.target = 0 }
            delegate: Item {
                required property string modelData
                width: dgrid.cellWidth; height: dgrid.cellHeight
                HIcon { anchors.horizontalCenter: parent.horizontalCenter; label: modelData; size: 54; labelColor: Theme.text
                    onClicked: { root.searchOpen = false; root.open(this, modelData) } }
            }
        }
    }
}
