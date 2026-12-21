## Why

Island propagates wakes across every cascade even when most samples are still. Distance alone cannot tell whether a boat, current or departing wave needs those samples.

## What Changes

- Track nonzero wake height and velocity in GPU tiles on each existing cascade.
- Skip propagation and displacement sampling only for empty source footprints. Keep input injection and coarse contributions.
- Check a matched camera sweep, interaction queries and measured solver cost.

## Impact

- Affected specs: water-ripples
- Affected code: crest_simulation.gd, crest_fields.glsl, test_crest_data.gd
