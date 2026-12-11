# Improve islet water motion

## Why

The 400 ms forward-push capture has a leading sheet and detached drops. The bright front lip reads as a smooth strip. The vacated path and the outer ridges are difficult to pick out. In the reference the near lip rises out of a broad disturbed surface, the high shoulder breaks into beads, and short folds behind the body give way to longer curved crests. [Current capture](../../../../docs/diorama-reviews/2026-12-11-crest17_c/push_0400ms.png) · [Visual reference](../../../../ref/directional%20splash.png)

The current bow follows body position and steers toward measured horizontal velocity. Older wake samples already occupy world positions. The straight-push capture provides no evidence of how a particular crest behaves through a stop or turn. [Bow update](../../../../scripts/environment/water_spray.gd) · [Wake sampling](../../../../scripts/environment/ripple_wake.gd)

Calm water already uses three ambient waves with configured amplitudes of 3.0, 1.6 and 0.8 cm and a global scale of 1.0. The values describe individual components before depth damping. The splash probe holds ambient phase fixed, so the baseline for perceived calm-water motion still needs an animated capture. [Water configuration](../../../../data/environment.json) · [Probe](../../../../tools/probe_wake.gd)

## What Changes

- Increase the visible rise and fall of undisturbed islet water. Review a rain-free, empty patch through advancing wave phases and preserve shoreline damping.
- Match the forward sheet, local churn and departing wave ridges to `ref/directional splash.png`. Use straight, stop and turn clips to judge propagation over time.

## Scope and dependencies

This follow-up adds requirements to the water-surface and water-ripples capabilities introduced by the open water-body change. Adopt water-body first when archiving. Its vertical impact reference remains `ref/water splash.png`. The user provisionally accepted the implementation on 2026-12-11. The review records the remaining differences from the references.
