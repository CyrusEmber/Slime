# Directional water movement

> Archived on 2026-12-16 when the previous water renderer was retired. The proposal was never accepted. Its tasks and spec changes remain historical records only.

## Why

The centre of a released bow travelled forward while the visible tip slid back. The foreground sheet rose across the face and the wake lost its short folds. The target is the leading splash, lower lateral fold and broken trail in `ref/directional splash.png`.

## What Changes

- Separate the horizontal motion of the released lip from its falling height. Pass the pressure at its foot to the outgoing wave.
- Drive a persistent shallow-water field from the moving waterline. Couple the crest to a connected rim and return the momentum of landing water to the field.
- Let each developed crest keep its heading through a turn. Accumulate load during fast runs and grow a new sheet when the old one loses support.
- Carry broken foam along the curling wake. Spread ambient wave directions and filter the reflected sky at low angles.
- Round the crest with extra samples at tight bends. Give each stretched jet a separate supply and match the rendered end bead to the next airborne droplet.
- Let the two flank currents curl back toward the trail. Carry the foam pattern with those currents across shifts of the simulation window. Match the small rise at the base of the film to the shape of the draining sheet.
- Extend the outgoing wave after braking. Widen the moving sheet at speed and let the falling tips throw small fans of spray as they hit the water.
- Measure rotation at the waterline. Keep the leading wave during a rotating swim and let the sides throw additional spray. Carry the current through reversals of spin.
- During pitch and roll, push a crest and low spray out of the descending side. Let the opposite side stretch a film that breaks up and falls back.

## Impact

The changes affect the bow mesh, droplets, ambient water shading and surface response to a partial immersion. Buoyancy, steering, island lighting and the vertical entry profile stay unchanged.
