# Local bending response

Use the existing welded mesh adjacency and sampled point positions. Apply bounded impulses around shared edges. This allows the whole shell to flatten without a spherical target. Keep input forces and the legacy fixture path intact.

Calibrate the response against an identical replay with the correction disabled. Start with the existing pressure. If support is insufficient, test moderate pressure separately. Avoid additional solver iterations and mesh readback. Check cost in the running game.

Count triangle normals facing the center as a warning in the unobstructed flat-floor replay. This proxy can flag legitimate concavity in a slot. Use passage, overlap and recovery there. Review matched images and leave subjective acceptance to the player.

## First iteration

The playable profile uses pressure 7.5 and the same five Jolt iterations. A point can deviate from its neighbor mean by 12% of the estimated resting edge length before the local spring engages. The spring acts on both sharp dents and sharp ridges. The impulse uses relative speed, a bounded acceleration and a balanced reaction on welded neighbors. The ordinary Ctrl smoothing coefficient falls from 650 to 325 while this response is fully active.

During a grounded squeeze, project the body width perpendicular to travel. Between 100% and 75% of resting diameter, smoothly yield to the previous squeeze response. At the narrow end, restore the original smoothing and cap pressure at 4. Restore the configured pressure at the existing rate on release. The player can still choose a lower pressure.

The lake replay exposed a false velocity spike from measuring the difference between the initial local mesh sample and the first world-space sample. Use the supplied launch velocity for this interval. Subsequent samples use normal center differences.

## Verification on 2026-12-13

| Fixed 60 Hz replay | Original | Candidate |
|---|---:|---:|
| Idle inward faces, peak | 72 | 0 |
| Landing inward faces, peak | 130 | 0 |
| Moving squeeze inward faces, peak | 205 | 0 |
| Recovery inward faces, final 30 ticks, peak | 107 | 0 |
| Slot time, seconds | 9.85 | 10.18 |

The first four rows use the matched Forward+ replay. In headless checks, a 5 cm synthetic dent produced an outward impulse with residual net magnitude below 0.000001. The slot reported zero wall overlap and width recovered from 0.366 m to 1.021 m. In the playable scene the correction took 0.158 ms median at rest and 0.180 ms while squeezing, with P95 below 0.22 ms on this machine.

The pressure and crawl tuning alone also cleared the flat replay. A separate sustained point load showed a small reduction in accumulated bend above tolerance at all four tested strengths. A single impact showed mixed results. A 4 m drop still produced five transient inward faces with correction and four without. Both recovered. These observations do not establish a general self-intersection guarantee.

## Glass tunnel revision

Pair the two clockwise faces across each welded edge at startup. Skip outward bends, degenerate triangles and inward angles up to 20 degrees. The signed bend rate uses relative motion of the four points. Apply a capped angular correction using the dihedral gradients, with both endpoints sharing the reaction. This is a soft impulse once per physics tick. It cannot enforce a hard angle limit inside Jolt.

The previous response faded completely in a narrow slot. The new hinge stays active. To retain the existing clay collection time budget, the lateral squeeze pressure cap changes from 4 to 3.25 at full confinement. The normal water pressure stays at 7.5. The slot replay took 10.20 s with 0.002 m wall overlap. Width increased from 0.376 m to 1.076 m after release.

### Matched Forward+ replay at 60 Hz

Measure sharp edges above 90 degrees while the center is within 1.85 m of the roof midpoint. Count residual edges over the last 30 ticks of a two-second recovery. Both runs used the same spawn, heading and Ctrl input.

| Measurement | First iteration | Hinge |
|---|---:|---:|
| Median sharp edges | 19 | 1 |
| Peak sharp edges | 47 | 5 |
| Largest inward angle | 180° | 127.7° |
| Peak residual sharp edges | 9 | 0 |
| Exit tick, zero-based | 618 | 570 |
| Median response time | 0.236 ms | 0.218 ms |

The top surface still dents under the ceiling. The headless replay measured a 116.2° peak with six sharp edges at worst. Compare matched rendered views as well as running the regression tests.

## Sideways movement under a low roof

In the lateral replay the shell lost volume even at pressure 7.5. Steering kept loading the wall while Ctrl continued pressing the shell against the floor. Under a static ceiling within one resting radius of the center, keep the Ctrl speed and ease out the extra squeeze load. Limit the component of target velocity toward a nearby static wall. Retain movement along the wall and away from it.

In Forward+ the minimum volume during a left and right reversal increased from 0.221 of 0.345 m³ to 0.383 of 0.396 m³. The longer headless replay in `test_tunnel_side.gd` retained 0.369 of 0.388 m³ and advanced 0.609 m along the wall. Straight traversal had a 94.6° peak inward angle and zero residual sharp edges. Open slots still use lateral pressure relief.

The subsequent silhouette pass allows the center to approach to 41% of resting diameter. Tangential impulses spread the wall-facing surface, with a central impulse cancelling net thrust. In matched headless views the near-wall span grew from 0.64 to 0.89 m. Width and depth changed from 1.35 × 0.93 m while pressing to 1.22 × 1.02 m two seconds after release. The reversal replay retained 0.340 of 0.388 m³ and advanced 0.654 m along the wall.
