## 1. Implementation

- [x] 1.1 Inspect the existing play view and capture baseline grass, shore and underwater shots.
- [x] 1.2 Add the play-only follower, velocity lerp, pause handling and recovery.
- [x] 1.3 Add the procedural lens, breathing, motion response, rainbow arc and blinking glance.

## 2. Verification

- [x] 2.1 Replay a straight start and stop at two tick rates. Check intermediate speeds, braking, settling and pause continuity with idle bob excluded.
- [x] 2.2 Check jump, dive, excessive separation and respawn. Assert one follower, zero residual recovery speed and unchanged colony slots. Check PCG review stays clear.
- [x] 2.3 Record two idle cycles at fixed camera distance. Measure diameter extrema and period. Capture a rainbow pulse and a clear interval.
- [x] 2.4 Compare matched grass, shore, underwater, rock and player overlap views. Record artifacts and frame time.

See the [local playback measurements](design.md#playback-measurements).

## 3. Acceptance

- [x] 3.1 Review pursuit and optical readability with the player before tuning or archiving. Player accepted the revised flight and optics on 2026-12-15.
