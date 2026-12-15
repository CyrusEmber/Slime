# Can carrying an object change how it feels to be the slime?

## Why

Slime is a small 3D physics playground for free experimentation. The working idea is that the player's body can serve as a tool. Swallowing an object is one way to test that idea. A player might discover how to dive with a stone, release it underwater, then invent a reason to fetch it again. Whether anyone wants to repeat that sequence is an open question.

## Changes

- **P0 — playable experiment.** Use an existing playable shoreline and its water. Give the player wood, stone and elastic balls to swallow, carry and spit out using the familiar movement controls. Start with one ball at a time so each comparison has an identifiable cause.
- **P0 — physical feedback.** Compare empty and loaded movement, inertia and flotation. Use the elastic ball to investigate landing response. Keep the ball's location and release legible at gameplay camera distance on land and in water.
- **P1 — follow-up.** If carrying is worth exploring further, try a gap the slime fits through but its cargo does not. Review the scenery and material readability alongside play.
- **P2 — further experiments.** Long objects that change the body silhouette or turning behaviour, and combinations of objects, depend on what players discover in the first trial.

Use the current Godot SoftBody3D and Jolt rigid bodies. A swallowed sphere needs no visible inner cavity. Body perforation, splitting, fusion, multi-body control and a custom soft-body solver are deferred. Revisit simulation technology when a reproducible limitation blocks a behaviour that playtesting supports.

## Capabilities

### New Capabilities

- `slime-cargo` — voluntary swallowing and release, reversible changes in movement and flotation, and comparable landing trials.

## Playtest and decision

Introduce movement, swallow and spit. Let the player choose the object and destination. Observe whether they can release an object where intended, which effects they notice without explanation, and what they try with a familiar ball after the first surprise. Record moments of control friction as well as spontaneous repeats and variations. Ask which action they would choose to do again and why.

Passing the behavioural scenarios establishes that the experiment works. Use the observations to decide whether to deepen carrying, revise a specific interaction and retry, or set it aside in favour of the movement or water interactions players returned to.

The existing [slime movement and buoyancy notes](../../../../docs/modules/slime.md) provide the empty-body baseline.
