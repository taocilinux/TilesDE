import QtQuick
import FlowShell

// HydrogenDE shade: frosted dark sheet, round quick toggles, sliders, rounded notification cards. Same contract as Shade.
Item {
    id: root
    property real progress: 0
    property bool expanded: false
    visible: progress > 0.001
    y: -(1 - Math.min(1, Math.max(0, progress))) * height
    signal openSettings
    signal lockRequested
    readonly property color accent: "#2fd19b"
    function glyphFor(app) { const a = String(app).toLowerCase(); return ({ messages: "message", messaging: "message", system: "settings", updates: "settings", contacts: "people" })[a] || a }
    onProgressChanged: if (progress < 0.01) expanded = false

    component Round : Item {
        id: rt
        property string label: ""; property string glyph: ""; property bool active: false; property bool avail: true
        signal toggled
        width: 76; height: 96; opacity: avail ? 1 : 0.4
        scale: ma.pressed ? 0.9 : 1
        Behavior on scale { enabled: !Theme.reduceMotion; SpringAnimation { spring: 5; damping: 0.45; epsilon: 0.002 } }
        Rectangle { id: disc; width: 64; height: 64; radius: 32; anchors.horizontalCenter: parent.horizontalCenter
            color: rt.active ? root.accent : "#2effffff"
            Behavior on color { ColorAnimation { duration: 140 } }
            TileGlyph { anchors.centerIn: parent; size: 28; stroke: 2; name: rt.glyph; color: rt.active ? "#06281d" : "white" } }
        Text { anchors { top: disc.bottom; topMargin: 6; horizontalCenter: parent.horizontalCenter } width: parent.width; horizontalAlignment: Text.AlignHCenter
            text: rt.label; elide: Text.ElideRight; color: "#ddffffff"; font.pixelSize: 11; font.family: Theme.font }
        MouseArea { id: ma; anchors.fill: parent; enabled: rt.avail; onClicked: rt.toggled() }
    }

    Rectangle { anchors.fill: parent; color: "#f2101214"; MouseArea { anchors.fill: parent } }

    Column {
        id: top
        anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 44; leftMargin: 20; rightMargin: 20 }
        spacing: 10
        Row { width: parent.width
            Text { text: Qt.formatTime(new Date(), "h:mm"); color: "white"; font.pixelSize: 40; font.family: Theme.font; font.weight: Font.Light }
            Item { width: parent.width - 150; height: 1 }
            Text { anchors.verticalCenter: parent.verticalCenter; text: Qt.formatDate(new Date(), "ddd, MMM d"); color: "#ccffffff"; font.pixelSize: 14; font.family: Theme.font }
        }
        Grid { columns: 4; width: parent.width; columnSpacing: (width - 4 * 76) / 3; rowSpacing: 4
            Round { avail: Services.wifiAvailable; label: Services.wifi ? (Services.wifiName || "Wi-Fi") : "Wi-Fi"; glyph: "wifi"; active: Services.wifi && Services.wifiAvailable; onToggled: Services.wifi = !Services.wifi }
            Round { avail: Services.bluetoothAvailable; label: "Bluetooth"; glyph: "bluetooth"; active: Services.bluetooth && Services.bluetoothAvailable; onToggled: Services.bluetooth = !Services.bluetooth }
            Round { label: "Auto-rotate"; glyph: "rotate"; active: !Services.rotationLock; onToggled: Services.rotationLock = !Services.rotationLock }
            Round { label: "Do not disturb"; glyph: "moon"; active: Services.dnd; onToggled: Services.dnd = !Services.dnd }
            Round { visible: root.expanded; label: "Airplane"; glyph: "plane"; active: Services.airplane; onToggled: Services.airplane = !Services.airplane }
            Round { visible: root.expanded; label: "Dark mode"; glyph: "sun"; active: Theme.dark; onToggled: Theme.dark = !Theme.dark }
            Round { visible: root.expanded; label: "Sound"; glyph: "sound"; avail: Services.volumeAvailable; active: Services.volume > 0.01; onToggled: Services.volume = (Services.volume > 0.01 ? 0 : 0.45) }
            Round { visible: root.expanded; label: "Animations"; glyph: "motion"; active: !Services.reduceMotion; onToggled: Services.reduceMotion = !Services.reduceMotion }
        }
        Text { anchors.right: parent.right; text: root.expanded ? "Less" : "More"; color: root.accent; font.pixelSize: 13; font.family: Theme.font
            MouseArea { anchors.fill: parent; anchors.margins: -12; onClicked: root.expanded = !root.expanded } }
        SliderRow { width: parent.width; height: 48; glyph: "sun"; value: Services.brightness; onMoved: (v) => Services.brightness = v
            enabled: Services.brightnessAvailable; opacity: enabled ? 1 : 0.4 }
        SliderRow { width: parent.width; height: 48; glyph: "sound"; value: Services.volume; onMoved: (v) => Services.volume = v
            enabled: Services.volumeAvailable; opacity: enabled ? 1 : 0.4 }
    }

    Row {
        id: bar
        anchors { top: top.bottom; topMargin: 10; left: parent.left; right: parent.right; leftMargin: 20; rightMargin: 20 }
        height: 38; spacing: 10
        component Pill : Rectangle { property string t: ""; signal tapped
            height: 34; width: pt.implicitWidth + 28; radius: 17; color: "#2effffff"
            Text { id: pt; anchors.centerIn: parent; text: parent.t; color: "white"; font.pixelSize: 13; font.family: Theme.font }
            MouseArea { anchors.fill: parent; onClicked: parent.tapped() } }
        Pill { t: "Clear all"; onTapped: Services.notifications.clear() }
        Pill { t: "Lock"; onTapped: root.lockRequested() }
        Pill { t: "Settings"; onTapped: root.openSettings() }
    }

    ListView {
        id: nl
        anchors { top: bar.bottom; topMargin: 8; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 16; rightMargin: 16; bottomMargin: 30 }
        spacing: 10; clip: true; model: Services.notifications; boundsBehavior: Flickable.StopAtBounds
        Text { visible: nl.count === 0; anchors { top: parent.top; topMargin: 24; horizontalCenter: parent.horizontalCenter }
            text: "No notifications"; color: "#99ffffff"; font.pixelSize: 15; font.family: Theme.font }
        delegate: Item {
            id: dl
            required property int index; required property string app; required property string title
            required property string body; required property string time; required property int urgency
            width: nl.width; height: card.height
            Rectangle {
                id: card
                width: dl.width; height: col.implicitHeight + 24; radius: 22; color: "#26ffffff"
                opacity: 1 - Math.min(1, Math.abs(x) / (dl.width * 0.8))
                Row { x: 14; y: 12; spacing: 12; width: parent.width - 28
                    Rectangle { width: 38; height: 38; radius: 12; color: root.accent
                        TileGlyph { anchors.centerIn: parent; size: 22; stroke: 2; name: root.glyphFor(dl.app); color: "#06281d" } }
                    Column { id: col; width: parent.width - 50; spacing: 3
                        Row { width: parent.width
                            Text { width: parent.width - tm.implicitWidth; text: dl.app; color: "#b3ffffff"; font.pixelSize: 12; font.family: Theme.font; elide: Text.ElideRight }
                            Text { id: tm; text: dl.time; color: "#99ffffff"; font.pixelSize: 12; font.family: Theme.font } }
                        Text { width: parent.width; text: dl.title; color: "white"; font.pixelSize: 15; font.family: Theme.font; font.weight: Font.DemiBold; elide: Text.ElideRight }
                        Text { visible: dl.body !== ""; width: parent.width; text: dl.body; color: "#ddffffff"; font.pixelSize: 13; font.family: Theme.font; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight }
                    }
                }
                DragHandler { id: dh; target: card; yAxis.enabled: false
                    onActiveChanged: if (!active) { if (Math.abs(card.x) > dl.width * 0.35) away.start(); else back.start() } }
                NumberAnimation { id: back; target: card; property: "x"; to: 0; duration: Theme.reduceMotion ? 0 : 160 }
                SequentialAnimation { id: away
                    NumberAnimation { target: card; property: "x"; to: card.x > 0 ? dl.width : -dl.width; duration: Theme.reduceMotion ? 0 : 160 }
                    ScriptAction { script: Services.notifications.dismiss(dl.index) } }
            }
        }
    }
    Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 } width: 44; height: 5; radius: 3; color: "white"; opacity: 0.6 }
}
