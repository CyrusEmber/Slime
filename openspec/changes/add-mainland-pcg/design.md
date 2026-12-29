# AI B — Mainland and integration

## Ownership

B owns `data/kingdom_world.json`, world presets and serialization, `scripts/gen/poi_regions.gd`, `scripts/gen/islet.gd`, `scripts/gen/island_course.gd`, `scripts/poi_editor.gd`, `scripts/pcg/valley_*.gd`, new `scripts/pcg/mainland/`, non-sacred world generation, entry and editor wiring, shared test registration, `tests/test_mainland*.gd` and this change. Only touch shared entry files where needed. Preserve the two generated entries. B owns placement even for the capital and churches. A owns their contents and effects. Do not edit [A's files](../add-kingdom-ember-pcg/design.md#ownership) or duplicate its generator.

Build on the active [valley plan](../build-valley-kingdom/specs/valley-kingdom/spec.md). Distinguish mainland plans explicitly so existing drafts keep their meaning. Make mainland selectable through the existing plan workflow. Normal mainland play begins underground. Preserve legacy gate starts, explicit F7 site trials, camera inspection, unsaved edits, restart and island access. Leave the project-wide default switch for acceptance. No hard-coded mainland size, new scene or hand-placed shot fixes.

## Planning and handoff

Follow the single [v1 API](../add-kingdom-ember-pcg/design.md#shared-contract-v1). B can inject a local test double with the same signatures under `tests/` until A lands. Keep incomplete work isolated from legacy entries. Never ship stub geometry or a silent fallback. A missing provider blocks mainland activation with a diagnostic.

1. Resolve a single primary full-size capital using the existing kingdom site record. Preserve the initial island and the capital's agreed footprint and bridge approach. Read A's pure descriptor before selecting a cave exit. Keep the raw center separate from the lifted render origin.
2. Generate terrain, continuous shorelines, rivers, tributaries, cover and habitats. Use separate deterministic streams for terrain, local sites, cave candidates and scatter. Derive stable site IDs independently of array order. Plan roads, bridges and non-sacred places against the same field as physics. Respect exclusions and locked regions.
3. B chooses terrain-compatible sites for external churches including both scales in the joint fixture. Grade and reserve the rotated lot, headroom and door access before roads, props or vegetation. Route to the transformed door. Supply A with the final accepted records and rebuild its layer once per revision. Remove obsolete records and nodes when the plan changes.
4. Choose a connected underground volume and lip from the resulting landscape. Check clearance, actual walkable surfaces, roof and camera collision, sightlines and return paths. A single terrain height cannot represent both the roof and the cavern floor. Check the assembled landmarks, cover and opening weather before accepting the view. Use a deterministic candidate order and bounded retries. Report the seed, rejected constraint and site on exhaustion. Keep the last good draft intact.
5. Use the active follow camera, visible core and projected corona extent with occlusion checks. A position trigger alone fails when walking backwards. B owns the once-per-run state outside the regenerated landmark layer. On the first eligible view call A's response once with the live body. Preserve the flag through backtracking, form changes and layer rebuilds. Preview and explicit site trials never consume it.

## Exploration and homes

Use [free settlement and migration](../../../docs/design/civilization.md#自由定居与自然迁徙) as a terrain design goal. Generate alternatives whose food, water, shelter, physical access and exposure to human paths can be compared from the ground. Do not force a nest, permanent base, quest or relocation. Connect recognizable landmarks to the reachable world. Keep acquisition of the first water form possible without already having it. Treat the opening's 30 degree primitive slope as a design reference pending measurement. Preserve existing thresholds, resolution and phase-one gates.

## Integration evidence

B runs the combined checks with the real provider in both entries. Record the plan version, seeds, accepted sites, actual traversal, rejected candidates and player-camera views for reproduction. Follow [visual rules](../../../docs/ai/visual.md) and [Windows checks](../../../docs/ai/windows.md). Use test assertions for deterministic facts and separate playtest observations for what attracts players. Route landmark failures to A with the smallest reproducing input.
