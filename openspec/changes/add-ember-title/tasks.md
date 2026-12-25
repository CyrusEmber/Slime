## 1. Implementation
- [x] 1.1 Record the current title and submenu interactions.
- [x] 1.2 Generate the island and light the animated colony.
- [x] 1.3 Restyle the bilingual title and save flow.

## 2. Verification
- [x] 2.1 Check rendering, motion, menu disposal and gameplay persistence.
- [x] 2.2 Validate language, spec and comparison media.
- [ ] 2.3 Player acceptance.

Recorded in the review board under `20261225-002643-ember-isle`. Both isolated title runs use empty slots, a 3840×2160 viewport, 96 output frames at 20 fps and identical navigation. Frame 40 of the new menu reported 99 visible draw calls and 180,340 primitives in the title viewport. Fixed-rate capture does not measure live frame time. Full gameplay entry and return were checked separately by the journal regression.
