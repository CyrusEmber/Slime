## Design

The generator opts in laboratory lamps through the full 20-layer scene mask. The culler supplies caster identities, revisions and deformation flags. Forward+ keeps bounded depth per light and face. Match the static set and light projection before restoring depth, then depth-test live gel against it before the existing atlas conversion. A changed set or projection rebuilds the affected face. Other lights retain native rendering. Compare with the default 32-bit mask at the same pose. No scene, physics or sun changes.
