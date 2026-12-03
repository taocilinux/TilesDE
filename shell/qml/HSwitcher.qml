import QtQuick
import FlowShell

// HydrogenDE recents: horizontal snap carousel of rounded cards; swipe a card up to dismiss, tap to open. Same contract as AppSwitcher.
Item {
    id: root
    signal picked(string name)
    signal closedAll
    signal closedOne(string name)
    property var running: []
    property var thumbs: []
    function thumbFor(n) { const w = thumbs.find(o => o._n === n); return w ? w.thumb : "" }
    visible: opacity > 0.02

    Rectangle { anchors.fill: parent; color: "#aa000000" }
    Text { visible: root.running.length === 0; anchors.centerIn: parent; text: "No recent apps"; color: "#bbffffff"; font.pixelSize: 18; font.family: Theme.font }

    ListView {
        id: lv
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 90; bottom: parent.bottom; bottomMargin: 150 }
        orientation: ListView.Horizontal; spacing: 18
        model: root.running
        snapMode: ListView.SnapOneItem; highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - cw) / 2; preferredHighlightEnd: (width + cw) / 2
        highlightMoveDuration: 260; flickDeceleration: 3000
        readonly property real cw: width * 0.64
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            width: lv.cw; height: lv.height
            readonly property real dist: Math.abs(x - lv.contentX + (lv.width - lv.cw) / 2 - (lv.width - lv.cw) / 2 - 0) 
            property real dy: 0
            readonly property real near: Math.max(0, 1 - Math.abs(cell.x - lv.contentX - (lv.width - lv.cw) / 2) / lv.cw)
            scale: 0.9 + 0.1 * near
            opacity: (1 - Math.min(1, Math.abs(dy) / 300))
            transform: Translate { y: cell.dy }
            Behavior on dy { enabled: !drag.active && !Theme.reduceMotion; SpringAnimation { spring: 4.5; damping: 0.5; epsilon: 0.5 } }
            Row { id: hd; spacing: 8; anchors { bottom: card.top; bottomMargin: 10; left: card.left }
                Text { text: String(cell.modelData); color: "white"; font.pixelSize: 14; font.family: Theme.font } }
            Rectangle {
                id: card
                anchors { top: parent.top; topMargin: 34; bottom: parent.bottom; left: parent.left; right: parent.right }
                radius: 28; clip: true; color: "#26ffffff"; border.color: "#33ffffff"
                Image { anchors.fill: parent; source: root.thumbFor(String(cell.modelData)); visible: source != ""; fillMode: Image.PreserveAspectCrop; verticalAlignment: Image.AlignTop }
                TileGlyph { visible: root.thumbFor(String(cell.modelData)) === ""; anchors.centerIn: parent; size: 64; stroke: 2; name: String(cell.modelData).toLowerCase(); color: "white" }
                MouseArea { anchors.fill: parent; onClicked: root.picked(String(cell.modelData)) }
            }
            DragHandler { id: drag; target: null; xAxis.enabled: false; dragThreshold: 12
                onTranslationChanged: if (active) cell.dy = Math.min(0, translation.y)
                onActiveChanged: if (!active) { if (cell.dy < -140 || centroid.velocity.y < -900) { cell.dy = -lv.height; dismiss.start() } else cell.dy = 0 } }
            Timer { id: dismiss; interval: 160; onTriggered: root.closedOne(String(cell.modelData)) }
        }
    }
    Rectangle {
        visible: root.running.length > 0
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 84 }
        width: 56; height: 56; radius: 28; color: "#38ffffff"; scale: allMa.pressed ? 0.9 : 1
        TileGlyph { anchors.centerIn: parent; size: 24; stroke: 2.2; name: "close"; color: "white" }
        MouseArea { id: allMa; anchors.fill: parent; onClicked: root.closedAll() }
    }
}
