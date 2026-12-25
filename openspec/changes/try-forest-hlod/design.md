ValleyCover supplies the original poses and owns the lifetime of each cell. The forest controller chooses a representation using distance to the closest point of the tree bounds, vertical projection and hysteresis. Source batches use existing recipe levels. Distant batches share a representative per species and crown size, preserving local shader coordinates. Use the engine meshoptimizer binding on the last recipe level, cache results by mesh and retain leaf detail if simplification is too aggressive. Only one representation draws. Physics remains on the original nodes.

Compare identical 1080p bridge views and an approach to the trees. Record GPU time, complete-frame primitives, calls and physics steps separately. Check canopy coverage, transitions, original poses and collision ownership. Revert the trial by disconnecting the controller at the cover builder.

## Trial observations

Raise the minimum crown index fraction from 14% to 35% of the last recipe level because distant pines thinned out. Keep the trunk minimum at 5%. The current 64 m cells switch as a unit with 9% hysteresis. Far variants share a representative, so silhouettes can change at the transition.

On the RTX 3060 Ti, face the mainland from the causeway start at 20:00, 1920 × 1080. Alternate automatic and forced original detail over five three-second samples after eight warm-up frames each. Original detail measured 39.73M primitives, 1370 calls, 59.97–59.99 ms GPU, 66–68 ms per frame and 3.96–4.07 physics steps per frame. Automatic detail measured 14.80–14.88M primitives, 1190–1194 calls, 16.13–16.54 ms GPU, 26–54 ms per frame and 1.56–3.29 steps per frame. The separate fixed-step approach clips are for visual review only.

## Screen-space trial

Replace the cell-wide switch with projected crown height in viewport pixels. Keep cells as culling and allocation units. Pack rigid transforms into shared mesh batches only when a tree crosses a cut. Keep the 9% margin. Compare two opaque crown budgets to a temporary octahedral atlas at the smallest sizes. The main camera determines detail for both the primary view and the mirror. The original tree nodes retain ownership of contacts.

### Screen-space measurements

At 1920 × 1080 on the causeway at 20:00, the previous cell-wide switch gave 10.00–10.10 ms GPU. The final per-tree trial gave 8.05–8.09 ms. Draws increased from 1100–1105 to 1172 as some cells now have multiple active batches. These are stationary render measurements. A separate 200-frame turn measured the forest update alone. P95 fell from 6.90 ms for per-cell repacking to 4.94 ms with slot swaps and 1.37 ms after limiting off-screen magnification and skipping unchanged levels. The final approach and return P95 values were 1.24 and 1.36 ms. Off-screen trees use the viewport corner to bound projected scale during rotation. The mirror reuses the main camera selection.

Keep the three recipe levels above 42 px. Some adult oak recipe levels alias the same source. At the two far levels the crown budgets are 200 and 50 triangles for oak, 112 and 40 for pine. Both use closed lobes with a shared weather material. Screen height is estimated with a camera-facing ruler at the crown center. The local physics tree remains intact.

The temporary octahedral prototype baked three crown atlases with 6 × 6 views each at 64 px per view. Replacing only the smallest crowns gave 7.94–7.99 ms vs 8.00–8.01 ms for the initial volume prototype in the same process. The cards did not reproduce weather, reflection clipping or per-pixel depth. Keep volumes for now. Review the middle-distance silhouette and the extra draw batches before accepting. The temporary board contains v1 original, v2 experimental cards and v3 final volumes.

### Related generators

[Cosmo Tree Gen](https://github.com/FrogCosmonaut/cosmo_tree_gen/blob/main/docs/exporting.md) exports static and octahedral cards. Its [tree LOD strategy](https://github.com/FrogCosmonaut/cosmo_tree_gen) reduces card count and enlarges survivors. [MTree](https://github.com/GoodPie/modular_tree/blob/main/docs/leaf_generation.md) describes cards, intersecting billboard clouds and hemisphere views at leaf level. A candidate for the 42 px transition is a closed core plus a few enlarged silhouette sprays, if the exposed crowns look too solid. Verify coverage from the coast, above the slope and in reflections before increasing the budget.

## Hybrid silhouette trial

Use the same medium mesh and material batch for the solid core and sparse outline sprays. Oak spends 160 triangles on ten lobes and at most 40 on atlas cards. Pine keeps its 112 core triangles and adds at most 80 tapered fan triangles. The 18 px cut returns to pure solid volumes. No collision or placement changes.

On the three stationary views along the approach, interleave 75-frame samples with 24 warm-up frames. Relative to adjacent control windows the hybrid changes GPU time by +0.01, +0.11 and +0.09 ms without increasing draw calls. The temporary board holds v1 solid and v2 hybrid. Review the central treeline for density and transition changes.

Main viewport occlusion was off and no OccluderInstance3D was present. A separate temporary test used 167 conservative terrain occluders with 21,376 triangles in total. The corresponding draw reductions were 48, 114 and 136. GPU savings relative to adjacent hybrid controls averaged 0.01, 0.06 and 0.27 ms. The middle view varied in sign. The test does not establish a net frame-time gain or validate all camera positions. Leave project settings unchanged.
