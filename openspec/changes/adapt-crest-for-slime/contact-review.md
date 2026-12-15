# Island contact review, stages 5 and 6

## Comparison registered before implementation

Use the current d01cda9 workspace with its local Windows runner changes. Seed 2485, play_test, default desktop and weather, D3D12 RTX 3060 Ti, fixed 60 fps, calm water after startup, ten physics ticks before the drop at (4, level + 0.75, -7). Keep measure_island_water.gd --contact-entry limits over 360 ticks including the final 120. Inspect frames 45 and 330 at 960×540. Check the first 0.2 s of contact separately for the crown. Keep --calm-entry's separate 0.1 mm limit. Replay --recovery with the original 2.0001 m/s² step limit. Baseline peak 24.048 mm, late 2.273 mm, late body range 1.524 mm, peak total water force 27.666 N, incident height and speed zero.

Use closed unit boxes in metres, cut at the centre, shifted, tilted, compressed and fully immersed. Compare volumes, force sums, moments and sector shares with analytic values to 0.0001 absolute. Repeat with twice the contour sectors. Require opposed drag, zero co-drift drag and no displacement on submerged translation. Compare wood and stone at equal volume and verify release. Run the repository density checks at both rates. Compare 64 sphere and 1024 probe budgets in both input orders with identical selections and force sums. Check the 1.35 m/s energetic splash threshold, one return per large falling bead, and rising bubble removal. Other visual and performance acceptance limits remain open.

## Source and adaptation

The local 5.10.0 Runtime/Scripts/Interaction/FloatingObject.cs 252–267, 280–294 and 381–388 supply filtered water velocity (m/s), weighted lift at probes (N) and axis drag. The Island FloatingBox layer 1 has no deforming geometry. Replace only the island player's simple cube law in slime_controller with signed clipped volumes and first moments. Use solver mass scaled by form density and account for load once. Keep dive separate. Retain the existing rigid and example paths as comparison controls.

Runtime/Scripts/Data/Input/SphereWaterInteraction.cs 135–156, 164–197, 248–267 and Shaders/Data/Input/Hidden/SphereWaterInteraction.compute 78–126 supply the velocity and displacement conventions. The island uses the Wakes profile with game weight 0.35. Send weighted absolute contour motion through crest_preview and crest_simulation to crest_fields acceleration. The kernel subtracts Flow once. A changing immersed volume supplies the vertical channel in place of centre speed. No separate crossing pulse or Beach injection.

Shaders/Data/UpdateFoam.compute 62–113 supplies advection and compression. Keep the solver and its cadence. Use additive FoamLod inputs for shear. The package has no slime skin, cargo, crown or entrained bubble implementation. Reuse WaterSpray and the shared inverse displacement lookup for those effects. Preserve the package examples and the legacy renderer.

## Additional load fixture

In the same calm reach, compare the carrier after 180 ticks empty, then 180 ticks each with 0.05 m³ at relative densities 0.4 and 5.8. Release before the next 240 ticks. Require wood above stone and recovered above loaded, zero remaining load, positive full-dive lift and no continuous contact sources while submerged. Switch to stone in water, check sinking over 60 ticks, and respawn water at depth without an extra crown. The original FloatingObject.cs 280–294 probe depth is unbounded, which can make a dense sphere float at several diameters of immersion. Use the analytic spherical cap for island spheres and bounded probe columns on other island colliders. Keep the example probes unmodified. Use rigid_water_body.gd's projected entry area for orientation.

## Additional propagation and motion fixtures

Use the quiet island GPU fixture at scale 4 over 2 m depth. Submit a 0.5 m radius, 2 m/s vertical sphere for three ticks at 60 Hz. Compare absolute peak positions outside the source radius on cascades 0 and 2 along +X out to 4 m at ticks 60 and 90. Require two nonzero amplitudes and separation exceeding the sum of grid spacings (5/24 m) by tick 90. This is a deep-water control. A sloping shelf remains a separate case.

Spawn at equilibrium in the same calm reach. Hold right then forward for 45 ticks each, release for 120 ticks. Require both headings to produce moving contacts, lower final speed, no energetic entry and a nonzero foam sample. Measure a live reach using the generated stream centreline at 1/8 intervals for 240 ticks. With measured current, compare the drag component for ±1 m/s along the flow. This isolates resistance from player input and ground friction.
