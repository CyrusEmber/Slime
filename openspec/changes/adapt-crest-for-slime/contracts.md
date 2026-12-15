# Shared water contracts

These conventions govern the proposed gameplay water configuration. Observable obligations and acceptance scenarios live in the six capability deltas. The reference port retains its native channels. Convert at the provider boundary. Preserve existing OpenSpec fixture thresholds, resolution and units.

## Crest source comparison for every step

Before changing a water algorithm, setting or rendering pass, identify the matching source in the supplied Crest package and record its version, file, relevant function or lines, units and active preset. Trace the corresponding Slime path, including callers and consumers. If Crest has no equivalent, record the gap and the specific Slime requirement. Keep shallow 1.4.7 evidence separate from core 5.10.

Check the source behavior first. Isolate any required engine or gameplay adaptation and explain its effect before changing it. Discuss consequential departures with the player first. Compare each change against the same fixture and unchanged thresholds, recording both failures and improvements. A better measurement alone does not establish a correct port or player acceptance.

Keep the supplied Crest algorithms, pass order, sampling and blend operations intact, including operations that appear redundant. Put Slime ownership, terrain conversion, wet history and gameplay policy in adapters. If a result appears incorrect, compare the native inputs and outputs and discuss the discrepancy before changing the algorithm.

## 1. Space and coverage

Use world metres, Y up and horizontal XZ. The Godot scene supplies the sea level. The camera drives all nine Crest slices. The renderer uses one water body with an independent River inlet and no wetness history. Beach contributes displacement in metres, flow in m/s and foam to the existing fields.

## 2. Time and queries

Follow Crest 5.10 Query.cs. Use the centre displacement and two additional samples for normals. Subtract consecutive displacement results for a query segment, divide by elapsed seconds and include horizontal flow once. Keep registrations for ten render frames. Retain up to seven pending readbacks. Discard stale callbacks when the Godot owner is released. Do not add a separate force recovery curve.

## 3. Velocity and contact ownership

**Body to solver.** Track one sphere at the player centre. Use the default SphereWaterInteraction settings. Calculate world velocity from successive positions. Keep world velocity for substep travel and subtract the queried flow once from clamped velocity before dispatch. Apply wave compensation once. The sphere supplies the whole player interaction.

## 4. Immersion and load

Use the default FloatingObject simple model. Query AfterAnimatedWaves at 3 m width. Use bottom depth in metres, the preset lift strength and cap, and axis drag against filtered surface velocity. The Godot adapter distributes the resulting acceleration across the soft body using its solver mass. Cargo has no extra buoyancy model. Keep dive controls separate.

## 5. Verification

Compare the effective renderer with Crest component defaults, including resolved settings, enabled layers, spectrum, material, damping and camera threshold. Check live input settings, steering, entry, the waterline and the two-contact replay separately. Keep the existing numeric thresholds. Player acceptance is independent of automated checks.
