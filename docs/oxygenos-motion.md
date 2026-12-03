# OxygenOS / ColorOS motion model (target for the flow shell)

Research notes. Confidence: [A] AOSP/OPPO source or docs, [B] third-party report, [C] my inference.

## What makes it feel different
- [A] Android app launch/close is a synchronized transition: SystemUI/Launcher drives the window frame by frame from the
  icon rect to the screen rect, so the animation never waits for the app (starting window / snapshot stands in).
- [A] Motion is physical springs (SpringForce: stiffness + damping ratio), not timed curves. Presets: stiffness high 10000,
  medium 1500, low 200; damping ratio no-bounce 1.0, low 0.75, medium 0.5. Retargeting keeps velocity = interruptible.
- [A] SystemUI TransitionAnimator launch spring: centre x k450 z0.965, centre y k400 z0.95, scale k500 z0.99 (no visible overshoot, ~0.3 s).
- [A] OPPO claims for ColorOS 15-17: Luminous Rendering Engine (parallel/unified animation rendering), Trinity Engine
  (CPU/GPU/cache scheduling), Laminar Flow Engine (fg/bg transitions). These are renderer/scheduler work, not shell logic.
- [B] "Progressive Motion"/"Living Flow": velocity-sensitive close, softer blur, light bounce. Unverified.

## Tokens used here (SpringValue.qml, mass 1, normalised 0..1 progress)
| Motion | stiffness | damping ratio |
|---|---|---|
| App open / cancel-return (target 1) | 420 | 0.94 |
| App close / go home (target 0) | 520 | 0.98 |
| Finger down | rigid follow, velocity measured | - |
Release hands the finger velocity to the spring, retargets keep velocity, reduce-motion = instant.

## Done
- `SpringValue.qml`: real k/zeta spring, rigid drag mode, velocity hand-off. Tested headless: reverses mid-flight without a jump.
- `Main.qml`: `appP` is now the goal, `appS` (spring) is drawn; open/close/back-swipe/swipe-up all go through it.

## Next (not done)
1. lockP/shadeP/switchP onto SpringValue with the same tokens.
2. Corner radius morph icon radius -> display radius in AppWindow (AppPage already has it for in-shell apps).
3. Swipe-up: card follows finger, flies to the icon rect on release (quickstep style); recents card depth + swipe-up dismiss.
4. Home behind the app: scale 0.94 + dim, wallpaper zoom; folder open spring.
5. Real-device frame-time check on the K20 Pro (only a QEMU/llvmpipe number exists).
