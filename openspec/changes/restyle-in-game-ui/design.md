## Decisions
The shared runtime theme owns control states, title typography and frames. Gameplay scripts own their content, visibility and input. The bag keeps its two transparent grids and the view of the player between them. The colony HUD keeps its settlement suppression. The GM overlay owns access to performance information. Use native-size text and wrap dense option rows before reducing font size. Preserve the generated scene paths and the live language singleton.

## Verification
Compare the same route at 3840×2160 and 1280×720 in Chinese and English. Check placement hit testing, inventory dragging, station choices, journal actions, water, weather and language state.
