import QtQuick
import FlowShell

// TextInput-shaped adapter that lets TilesKeyboard type into a focused Wayland client field (text-input-v3).
// Reads surrounding text / caret from ImBridge; insert() and remove() go back to the client as commit /
// delete-surrounding, the caret setter as Left/Right key events. Local state is updated optimistically because the
// client round trip takes a few frames.
Item {
    id: t
    property string text: ""
    property int cursorPosition: 0
    property int selectionStart: 0
    property int selectionEnd: 0
    readonly property string selectedText: text.substring(selectionStart, selectionEnd)
    readonly property int length: text.length
    property int inputMethodHints: ImBridge.hints
    readonly property bool readOnly: false
    signal accepted()
    property bool active: false          // set by CompositorLayer while a client field wants input

    property bool _internal: false
    property int _lastCursor: 0
    property real _holdUntil: 0
    function _hold() { _holdUntil = Date.now() + 350 }
    function _set(txt, cur) { _internal = true; text = txt; cursorPosition = cur; _lastCursor = cur; selectionStart = cur; selectionEnd = cur; _internal = false }

    Connections {
        target: ImBridge
        function onChanged() {
            if (Date.now() < t._holdUntil) return       // local edits in flight win over stale client state
            t._internal = true
            t.text = ImBridge.text
            t.cursorPosition = ImBridge.cursor
            t._lastCursor = ImBridge.cursor
            t.selectionStart = Math.min(ImBridge.cursor, ImBridge.anchor)
            t.selectionEnd = Math.max(ImBridge.cursor, ImBridge.anchor)
            t._internal = false
        }
    }
    function insert(pos, s) {
        _hold()
        if (selectionEnd > selectionStart) { remove(selectionStart, selectionEnd); pos = cursorPosition }
        ImBridge.commit(s, 0, 0)
        _set(text.slice(0, pos) + s + text.slice(pos), pos + s.length)
    }
    function remove(a, b) {
        if (b <= a) return
        _hold()
        // replacement start is relative to the caret
        ImBridge.commit("", a - cursorPosition, b - a)
        _set(text.slice(0, a) + text.slice(b), a)
    }
    onCursorPositionChanged: {
        if (_internal) return
        // external caret move (keyboard arrows): replay as key events against the client's real caret
        const d = cursorPosition - _lastCursor
        _lastCursor = cursorPosition
        const n = Math.min(Math.abs(d), 40)
        for (let i = 0; i < n; ++i) ImBridge.key(d < 0 ? Qt.Key_Left : Qt.Key_Right, d < 0 ? 105 : 106)
        _hold()
    }
    onAccepted: ImBridge.key(Qt.Key_Return, 28, "\r")
}
