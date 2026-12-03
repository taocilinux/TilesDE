import QtQuick
import FlowShell

// HydrogenDE app icon: squircle plate in a hue derived from the app name, line glyph on top, label below.
Item {
    id: root
    property string label: ""
    property real size: 56
    property bool showLabel: true
    property color labelColor: "white"
    signal clicked
    signal pressAndHold
    width: size + 14; height: size + (showLabel ? 24 : 0)

    readonly property real hue: {
        let h = 7; const s = label.toLowerCase()
        for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) % 360
        return h / 360
    }
    readonly property string glyph: {
        const s = label.toLowerCase()
        const map = [[/messag|chat|sms/, "message"], [/phone|dial/, "phone"], [/camera/, "camera"], [/photo|gallery/, "photos"],
                     [/calendar/, "calendar"], [/clock|alarm|timer|stopwatch/, "clock"], [/music|podcast|radio|audio/, "music"],
                     [/map/, "maps"], [/note|reminder/, "notes"], [/weather/, "weather"], [/wallet/, "wallet"],
                     [/files|folder/, "files"], [/setting/, "settings"], [/terminal|foot|konsole/, "terminal"],
                     [/browser|firefox|chrom|web/, "browser"], [/noxal/, "noxal"], [/mail/, "mail"], [/store/, "store"],
                     [/people|contact/, "people"], [/video/, "video"], [/search/, "search"], [/calc|game/, "grid"]]
        for (const m of map) if (m[0].test(s)) return m[1]
        return ""
    }

    Item {
        id: plate
        width: root.size; height: root.size
        x: (root.width - root.size) / 2
        scale: ma.pressed ? 0.88 : 1
        Behavior on scale { enabled: !Theme.reduceMotion; SpringAnimation { spring: 5; damping: 0.45; epsilon: 0.002 } }
        Rectangle {
            anchors.fill: parent; radius: root.size * 0.30
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.hsla(root.hue, 0.55, 0.60, 1) }
                GradientStop { position: 1; color: Qt.hsla(root.hue, 0.62, 0.42, 1) }
            }
        }
        TileGlyph {
            anchors.centerIn: parent; visible: root.glyph !== ""
            name: root.glyph; size: root.size * 0.56; color: "white"; stroke: 2
        }
        Text {
            anchors.centerIn: parent; visible: root.glyph === ""
            text: root.label.charAt(0).toUpperCase(); color: "white"
            font.pixelSize: root.size * 0.46; font.family: Theme.font; font.weight: Font.DemiBold
        }
    }
    Text {
        visible: root.showLabel
        anchors { top: plate.bottom; topMargin: 6; horizontalCenter: parent.horizontalCenter }
        width: root.width + 6; horizontalAlignment: Text.AlignHCenter
        text: root.label; elide: Text.ElideRight
        color: root.labelColor; font.pixelSize: 12; font.family: Theme.font
        style: Text.Outline; styleColor: "#55000000"
    }
    MouseArea { id: ma; anchors.fill: parent; onClicked: root.clicked(); onPressAndHold: root.pressAndHold() }
}
