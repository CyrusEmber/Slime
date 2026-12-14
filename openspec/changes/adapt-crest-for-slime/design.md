# Shared water state and reuse boundaries

## Scope and prior work

The [source port](../add-parametric-water/proposal.md) owns explicit reference runs, imported settings, source timing, eleven fields and examples. Its shallow deferral applies to that reference only. The default island uses game-owned resources and verified Crest passes with specialized field storage. Keep legacy comparison isolated. A missing input must never launch another provider. Preserve the two generated entries and their existing purposes.

Crest Shallow Water 1.4.7 declares Crest 5.11.0 in its package manifest. The available core is 5.10.0. Treat the extension as a behavior reference until its data and timing assumptions are checked. Direct package compatibility is unverified.

Keep [spectral trials](../evaluate-spectral-water/proposal.md), [optics](../refine-water-optics/proposal.md) and [directional wake](../refine-directional-wake/proposal.md) as separate investigations. Use their matched views and motion cases. Do not treat their pending work as accepted behavior.

The [cargo proposal](../prototype-slime-cargo/specs/slime-cargo/spec.md) owns item transfer and inventory. Water owns the resulting load and release response. Verify the common wood, stone and release cases with controlled loads before live integration. The existing still-water wet-sand and displacement checks stay in their original fixtures. Evaluate new transient run-up in separate forced cases without relaxing those checks.

## Reuse decisions

Prefer an existing pass, then an input adapter, then a change to the solver only when a matched case exposes a gap.

| Need | Crest behavior to retain | Slime responsibility |
|---|---|---|
| Multiple waters | WaterBody inclusion, level, clip and local wave inputs | Generate boundaries, resolve connectivity and prevent transport across divides |
| PCG terrain | DepthProbe, depth sampling and signed shore distance | Supply bed heights and blocking geometry from the same seed as collision |
| Immersion | Inverse displacement, filtered queries and FloatingObject probes | Derive moving weights, displaced volume, centre of buoyancy and local forces from deformed skin |
| Two-way contact | SphereWaterInteraction, relative flow, displacement compensation and Dynamic Waves | Convert the wetted contour to weighted inputs and normalize overlap. Test shape changes at fixed centre |
| Crown and spray | Surface motion, foam and contact data | Adapt the existing crown and lip geometry to the published surface. Keep one wave source per impact |
| Bubbles and drops | Flow, surface intersection, foam and wave inputs | Use particle motion and feed qualifying returns back once |
| Wetness | Depth, shoreline distance and shallow coverage | Keep world-anchored exposure and drying after a cell drains |
| Gameplay queries | Collision, flow, depth and QueryEvents semantics | Expose validity, domain, sample age and transitions to Godot consumers |

Retain FFT spectrum evolution, long swell, displacement composition, wave compression foam, advection, Fresnel, absorption, scattering and caustics as the starting point. Extract only the island's settings and textures. Profile field storage and update coverage separately. Uniform water properties can be constants when local variation is absent. A missing field still needs a defined value for every reader. Preserve measurements before changing allocation.

## Data exchange

Use the [shared contracts](contracts.md) for world levels, sample validity, velocity conversion, loads and boundary accounting. The body adapter supplies absolute point motion. The Crest sphere kernel performs its own current subtraction. Validate the adapter with a drifting body and a moving probe over a fixed slope before adding deformable inputs.

## Simulation boundaries

Frequency bands describe wavelength. Spatial cascades describe coverage and spacing. Preserve world history when grids move. Keep terrain fixed, contact detail near active bodies and view detail where visible. Avoid tying a floating object's response to camera altitude.

The current scope stops at the native Beach output and the read-only Slime adapter. The player deferred a separate outgoing Dynamic Waves source and partitioning displaced volume between solvers. Keep the following design for that future extension. Its acceptance scenarios remain open.

Use the deep-water solution as incident forcing for shallow areas. In the transition, partition each disturbance across the active solvers so their shares sum to one. A shallow result that already includes the incident wave replaces that contribution in the blend. Contact, rendering and buoyancy must consume the same composition. Maintain separate accounting for open-boundary flow, explicit sources, drainage and body displacement. Test closed basins with these inputs disabled.

Compare the extension's bed friction, wet front, overshoot control and depth blending against the existing finite-volume trial using identical beds and incident waves. Decide from still-water drift, run-up, reflected waves, stability and measured cost. Select the shallow solver only after that comparison. Set cascade coverage, budgets and limits for forced run-up from approved baseline measurements. Preserve the current still-water wet-sand test while measuring transient inundation separately.

## Review and rollback

Use the two generated entries and the [visual rounds](../../../docs/playbook.md#visual-rounds) workflow. Keep the same seed, input, weather and initial phase for comparisons. Freeze phase for stills, advance it for motion. Review at normal speed before slow playback. Record frame times, memory and query latency on the same device. Headless checks alone cannot establish graphical behavior. Keep implementation evidence separate from player sign-off. If a slice fails, retain the last accepted configuration and isolate the failing case before changing another parameter group.
