# Shared water state and reuse boundaries

## Scope and prior work

The [archived source port](../archive/2026-12-15-add-parametric-water/proposal.md) documents explicit reference runs, imported settings, source timing, eleven fields and examples. The default island uses game-owned resources and verified Crest passes with specialized field storage. Compare earlier renderers using saved screenshots only. Headless physics fixtures calculate buoyancy on a flat surface without starting a renderer. A missing input must never launch another provider. Preserve the two generated entries and their existing purposes.

Crest Shallow Water 1.4.7 declares Crest 5.11.0 in its package manifest. The available core is 5.10.0. Use the existing Godot compute port with the 5.10 fields. Beach uses the island bed in metres and the incident displacement before Dynamic Waves. The solver runs at 0.01 s per step. The field shader applies the 1.4.7 ShallowWaterSimulation.compute lines 881-1069 for waves, flow and foam. River uses prescribed levels on a generated split channel east of the island. Neither path loads Unity packages.

Use [spectral trials](../archive/2026-12-15-evaluate-spectral-water/proposal.md) as historical evidence. The [optics](../archive/2026-12-16-refine-water-optics/proposal.md) and [directional wake](../archive/2026-12-16-refine-directional-wake/proposal.md) investigations describe retired code. Use existing screenshots for visual reference. Their pending tasks do not apply to Crest.

## Reuse decisions

Use one camera with Dynamic Waves enabled and default settings for Dynamic Waves, Animated Waves and Foam. Their camera-centred cascades serve rendering and physical queries together. The far field can have lower resolution than a nearby contact. Keep the existing near/far test and report that difference.

The Godot renderer translates the source compute passes, surface mesh, textures and readback into RenderingDevice operations. Island terrain and collisions stay in Godot. One shared ocean covers the main island, translated package meshes and a generated River reach. Travel changes the player position. Global preset changes rebuild GPU fields while retaining the scene, camera, terrain and boat instances. The water surface follows the Crest surface defaults without added wind interpolation, highlight variance or weather caustic attenuation.

Use the [shared contracts](contracts.md) for FloatingObject and SphereWaterInteraction. Preserve the entry limits and report the results even if the sample exceeds them. The [contact review](contact-review.md) describes the soft body mapping and observed differences.
