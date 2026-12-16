## 1. Baseline and feasibility

- [x] 1.1 Capture the current play and PCG controls at fixed resolution and wave phases. Record the existing missing transmission, overlap and deep boiling behaviour.
- [ ] 1.2 Extend the GPU fixture with window masks, feature tracks and heat controls. Demonstrate that the old path fails the new transmission and deep heat cases. Preserve existing thresholds.
- [x] 1.3 Prototype two overlapping refractive bodies, heat and a moving interface in Forward+. Measure capture access, ordering, duplicate draws, GPU cost and memory. Record the chosen backend, layer capacity, fallback and rationale before migration.

## 2. Implementation

- [x] 2.1 Define the shared material and geometry inputs, validate form resources and connect spawn, resize, switch, destruction and camera changes.
- [x] 2.2 Gather current geometry and depth, implement bounded composition, occlusion checks, overflow diagnostics and per-view resource cleanup.
- [x] 2.3 Integrate Crest's displaced boundary, bidirectional transmission, total internal reflection, segment attenuation and meniscus. Prevent duplicate fog and caustics.
- [x] 2.4 Migrate water gel, fire, space lens, stone gel, faces, cargo and attached effects. Preserve opaque forms. Remove form-specific ordering and opposite-side suppression.
- [x] 2.5 Separate deep bubbles, local heating and rising distortion from surface foam and steam. Preserve existing burn and physics behaviour.
- [x] 2.6 Document how to add a form and how to diagnose missing optical inputs in the forms and water module guides.

## 3. Verification

- [x] 3.1 Exercise a previously unseen material, invalid inputs, two identical forms and reversed creation order. Fail on missing data, stale resources or per-form ordering dependencies.
- [ ] 3.2 Run the extended form-water probe and island water immersion checks on the hidden desktop. Assert transmission inside the window and occlusion outside it, crossing continuity, overlap and foreground safety.
- [ ] 3.3 Compare low and high burn at depth and during surfacing. Measure local displacement, bubble travel, light and the cool control. Check cleanup after switching forms.
- [ ] 3.4 Measure dry, normal and overflow cases at matched resolution. Attach timing, memory, overflow counts and replays. Run focused form checks and full verification, reporting unrelated failures separately.

## 4. Acceptance

- [ ] 4.1 Review matched crossings, lens overlap and deep fire footage at normal gameplay speed. Confirm the distortion is readable and the dry view unchanged.
- [ ] 4.2 Record acceptance of image quality, performance and fallback limits. Remove temporary comparison paths, validate the change strictly and archive after acceptance.
