## Context

[Organ experiments](../../../docs/design/slime/life-design.md#培养舱里的三种凝胶器官) and [gel tissue behavior](../../../docs/design/slime/evolution.md#凝胶组织与器官的形变) define the player experience. The jump experiment remains a separate gameplay milestone.

The station currently routes `face_editor.gd` through `culture_chamber.gd` to `chamber_gel.gd` and `slime_organ_preview.gd`. The playable [FEM XPBD path](../../../docs/modules/slime.md#body-geometry-pressure-and-contact) supplies the starting point. Confirm mesh input, local material support, active rest updates and surface bindings before extending native code.

## Goals and non-goals

Prove that one soft organ can deform the body, respond to it and bend predictably from tissue placement. Keep the current station available as a comparison. The prototype covers basic gel and contractile gel only. A round tip carries no hearing or neural simulation.

## Ownership and interfaces

| Owner | Input and output |
| --- | --- |
| Station editor | Validates the existing body, entity and action epoch. Owns the temporary DNA draft and localized controls. Eye confirmation follows the existing draft path. |
| Chamber | Owns one private simulation instance. Converts the probe ray into local contact, advances physics once per fixed step and supplies inspection transforms. No preview state enters ECS, the journal or the live collider. |
| Growth builder | Converts body scale and DNA into rest positions, tetrahedra, material regions, fiber axes and surface bindings. Publishes a complete validated result or a failure. |
| FEM solver | Owns particle positions and velocities. Takes contact and activation separately. Exposes solved positions, signed volumes and tissue response for checks. |
| Gel renderer | Maps solved positions to a continuous surface. Shows selected tissue and reads probe depth from the current shape. |

## Decisions

1. Establish a body-only reference first. Use suspension and damping in chamber space. Keep camera orbit independent of physical turnover. Compare body deformation in a co-moving frame so rotation and drift cannot pass a force-transfer test.
2. Grow one tapered stalk with a broad smooth base and rounded tip. Share a conforming tetrahedral interface at the root. Check rest orientation, positive volumes, connectivity and surface attachment before swapping cages. Separate spring chains cannot demonstrate reverse loading. Keep legacy appendages in the comparison view and avoid drawing duplicates in the experiment.
3. Map DNA in material coordinates relative to body radius. Length and diameter define rest geometry. Hardness sets resistance to shape change. Tissue fraction defines the active region. Fiber direction sets the local contraction axis. Strength limits shortening. Keep bulk response separate from hardness. Use a mirrored region selector for the left/right trial. Reversing a fiber vector alone preserves its axis.
4. Activation is a transient signal. Apply local shortening along the selected fibers with compensating transverse expansion. Preserve the passive rest state for release. Render the solved tip without a prescribed trajectory. A zero fraction or zero strength gives a passive control.
5. Keep an original draft and a working copy. Regrow from rest with cleared contact, activation and velocities. Store no particle IDs in DNA. Reject invalid growth before replacing the last working preview. Dispose of both drafts and simulation on teardown.

## Risks and verification

Thin roots can invert, existing skin mappings may assume a sphere, and native defaults may leak into gameplay. Test a bounded set of valid dimensions including extremes, inspect root continuity through a full turn, and compare the unchanged playable solver on identical inputs. Record rebuild cost separately from steady physics and rendering.

Use the same initial pose, scale, input trace, timestep and sample windows for paired trials. Measure tip displacement relative to the root, root strain relative to adjacent body points, normalized volume drift and recovery. Fix tolerances from repeat passive runs before scoring active trials. Require a visible, repeatable response beyond passive noise. Preserve all existing station thresholds. Keep the old preview selectable until player acceptance and roll back by disabling the experiment.
