# Visual review

## Non-model visual comparisons

- For PCG, LOD, slime forms, gameplay tuning and other non-model visual changes, capture **both screenshots and a short video before editing and again afterward**.
- Capture the actual starting workspace, including relevant uncommitted edits. Use the [background capture workflow](windows.md) or the model's existing render tools. Repeat the same scene, seed, camera, crop, lighting, resolution, input sequence, timing and playback speed. Frame the affected part closely. Use a turntable for static assets, a distance sweep for LOD and the same gameplay action for features. For a new feature, record the same scenario before it exists.
- Use the existing project board. Keep permanent comparisons in their assigned categories. For disposable comparisons use **临时看板** with `screenshots/temporary/<分类>/<YYYYMMDD-HHMMSS-项目名>/`. Never create standalone HTML boards or uncategorized galleries.
- Put the baseline in `v1/` and the result in `v2/`. Optional version names such as `v1-修改前/` appear as labels. The latest two versions open together by default. Save identically named PNGs for matching views and a browser-playable `motion.mp4` in each folder. Keep unrelated files and permanent evidence outside disposable entries. After review, **看完删除** removes every version of the selected temporary entry on confirmation.
- Verify that the board discovers both versions and include the entry name and evidence links in the reply. Inspect paired images and check synchronized playback and seeking where applicable. Retry failed captures. Report missing evidence or alignment limits explicitly. Never substitute the result for a missing baseline. Keep gameplay checks and owner acceptance separate.

## Visual design and verification

- Prototype new effects first. Keep evidence and document the design after acceptance.

- When explicitly requested, show Hero1 comparisons from matching cameras alongside the design reference where available.
- Before adding or substantially changing an effect, inspect it in game, research proven approaches and favor reuse. For small adjustments, inspect the affected view.
- Consider **physical realism → optical realism → stylization** in that order. Choose the simplest approach that meets the goal in normal play.
- For significant visual work follow [Visual rounds](../playbook.md#visual-rounds). Limit a controlled round to two parameter groups. Record measurements and review matched views or replays before handoff. Publish only after acceptance and authorization.
- For water and ripples use visible behavior, focused gameplay checks and round metrics. Skip CPU/GPU parity tests and byte-identical capture comparisons.
