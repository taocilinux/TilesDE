import QtQuick

// Android-style physical spring (mass 1): stiffness k, damping ratio z. value chases target; retargeting mid-flight keeps
// the current velocity, so open/close can be spammed and reversed without a jump. While `rigid` (finger down) value
// follows target exactly and the finger velocity is measured, so lifting hands that velocity to the spring.
// Typical (Android SystemUI app-launch): stiffness 400-500, dampingRatio 0.95-0.99 (no visible overshoot, ~0.3 s).
Item {
    id: s
    property real target: 0
    property real value: 0
    property real velocity: 0
    property real stiffness: 450
    property real dampingRatio: 0.96
    property real restDelta: 0.0004
    property real restSpeed: 0.004
    property bool rigid: false            // finger drives target directly
    property bool instant: false          // reduce motion: no animation
    readonly property bool running: fa.running
    property real _lastT: 0

    function snap(v) { target = v; value = v; velocity = 0; fa.running = false }

    onTargetChanged: {
        if (instant) { value = target; velocity = 0; fa.running = false; return }
        if (rigid) {
            const now = Date.now(), dt = Math.max(0.004, Math.min(0.1, (now - _lastT) / 1000))
            const nv = (target - value) / dt
            velocity = _lastT > 0 ? 0.6 * velocity + 0.4 * nv : 0       // light low-pass on the finger velocity
            value = target; _lastT = now
        } else fa.running = true
    }
    onRigidChanged: { if (rigid) _lastT = 0; else { _lastT = 0; if (value !== target || Math.abs(velocity) > restSpeed) fa.running = true } }

    FrameAnimation {
        id: fa
        onTriggered: {
            let dt = Math.min(frameTime, 0.05)
            const w2 = s.stiffness, c = 2 * s.dampingRatio * Math.sqrt(s.stiffness)
            // semi-implicit Euler, fixed substeps (stable for any frame time)
            let v = s.velocity, x = s.value
            const n = Math.max(1, Math.ceil(dt / 0.004)), h = dt / n
            for (let i = 0; i < n; i++) { v += (-w2 * (x - s.target) - c * v) * h; x += v * h }
            if (Math.abs(x - s.target) < s.restDelta && Math.abs(v) < s.restSpeed) { x = s.target; v = 0; fa.running = false }
            s.velocity = v; s.value = x
        }
    }
}
