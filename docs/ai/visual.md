## Non-model visual comparisons

- For PCG, LOD, slime forms, gameplay tuning and other non-model visual changes, capture **both screenshots and a short video before editing and again afterward**.
- Capture the actual starting workspace, including relevant uncommitted edits. Use the [background capture workflow](windows.md) or the model's existing render tools. Repeat the same scene, seed, camera, crop, lighting, resolution, input sequence, timing and playback speed. Frame the affected part closely. Use a turntable for static assets, a distance sweep for LOD and the same gameplay action for features. For a new feature, record the same scenario before it exists.
- Create a fresh `screenshots/review/<YYYYMMDD-HHMMSS-subject-change>/` per iteration. Put the baseline in `v1/` and the result in `v2/` so the board opens that exact pair. Save identically named PNGs for matching views and a browser-playable `motion.mp4` in each folder. Reuse matching visual-round captures when available. Preserve older comparisons.
- Verify that the project board discovers both versions under **自定义对比** and include the entry name and evidence links in the reply. Inspect the paired images and check synchronized playback and seeking where applicable. Retry failed captures. Report any missing evidence or alignment limits explicitly. Never substitute the result for a missing baseline. Keep gameplay checks and owner acceptance separate.

## Visual design and verification

- Prototype new effects first. Keep evidence and document the design after acceptance.

- When explicitly requested, show Hero1 comparisons from matching cameras alongside the design reference where available.
- Before adding or substantially changing an effect, inspect it in game, research proven approaches and favor reuse. For small adjustments, inspect the affected view.
- Consider **physical realism → optical realism → stylization** in that order. Choose the simplest approach that meets the goal in normal play.
- For significant visual work follow [Visual rounds](../playbook.md#visual-rounds). Limit a controlled round to two parameter groups. Record measurements and review matched views or replays before handoff. Publish only after acceptance and authorization.
- For water and ripples use visible behavior, focused gameplay checks and round metrics. Skip CPU/GPU parity tests and byte-identical capture comparisons.
