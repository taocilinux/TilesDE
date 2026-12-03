import QtQuick
import FlowShell

// HydrogenDE lock screen: centred thin clock, date, notification pill, swipe-up hint bar. Same contract as LockScreen.
Item {
    id: root
    property real progress: 0
    property bool asleep: false
    property date now: new Date()
    readonly property int count: Services.notifications.count !== undefined ? Services.notifications.count : 0
    Timer { interval: 5000; running: root.visible && !root.asleep; repeat: true; onTriggered: root.now = new Date() }
    y: Math.min(0, -progress * height)
    visible: progress < 0.999
    ShaderEffectSource { anchors.fill: parent; z: -2; sourceItem: Theme.backdropItem; live: root.visible && !root.asleep; hideSource: false }
    Rectangle { anchors.fill: parent; z: -1; color: "#33000000" }

    Column {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: parent.height * 0.14 }
        spacing: 2
        opacity: 1 - root.progress * 1.5
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(root.now, "dddd, MMMM d"); color: "#e6ffffff"
            font.pixelSize: 17; font.family: Theme.font; font.weight: Font.Medium }
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(root.now, "h:mm"); color: "white"
            font.pixelSize: 120; font.family: Theme.font; font.weight: Font.Thin }
        Rectangle {
            visible: root.count > 0; anchors.horizontalCenter: parent.horizontalCenter
            height: 32; width: nt.implicitWidth + 28; radius: 16; color: "#40ffffff"
            Text { id: nt; anchors.centerIn: parent; text: root.count + (root.count === 1 ? " notification" : " notifications"); color: "white"
                font.pixelSize: 13; font.family: Theme.font }
        }
    }
    Rectangle {   // swipe-up handle
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 18 }
        width: 120; height: 5; radius: 3; color: "white"; opacity: 0.75 - root.progress
    }
    Text { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 }
        text: "Swipe up to unlock"; color: "white"; opacity: 0.6; font.pixelSize: 13; font.family: Theme.font }
}
