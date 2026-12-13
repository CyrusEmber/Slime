# Art handoff

## Approval boundary

Review the [concept sheets](../../../ref/art-direction/survival-models/README.md) against the [art direction](../../../docs/design/art-direction.md). Use the creek daylight reference for warm edges, cool shadows and believable gel thickness. Use the beach prop sheet for isolated silhouettes. A plate shows representative appearances at independent scales. It does not set object dimensions, yields, prices or capacity.

An approved subject authorizes its modeling only. Keep pending subjects as existing placeholders. If two appearances share a model, agree on the shared form before building that form. A revised sheet is a replacement proposal for review. It does not add a production variant.

## Model inventory

Keys refer to positions in reading order on the review sheets. The [gameplay content list](../define-survival-data-tables/content.md) defines the uses. The following bindings define the art workload.

| Review | Binding | Construction and state |
|---|---|---|
| A1 | `plant_berry_bush` | Open branches with fruit sockets for B1. Visibility follows ripe count. |
| A2 | `plant_wheat` | One stalk clump. Bend and show heads according to growth. |
| A3 | `plant_chia` | Broad paired leaves and upright distinct flowering spikes. Show the seed heads when ready. |
| A4 | `plant_fungi` | Ground and attachment layout using B4 caps. Use the same cluster on D4. |
| B1 | `item_berry` | One orange Sunberry used on every branch, after picking, in transit and at home. |
| B2, B3 | `item_seed` | One kernel form repeated in a pile. Use scale, amount and tint for grain and chia. |
| B4 | `item_mushroom` | A single cap and stem, instanced in a patch or carried whole. |
| B5, C5 | `item_mycelium` | A fibrous clod. Hydration, fill and surface response distinguish the substrate. |
| B6, B7, B8 | Existing stone, clay and fired shell respectively | Reuse the existing bindings. Check silhouette and material against the board before any proposed refinement. |
| C1, C3, C4 | `material_blob` | One deformable volume. Vary pulp flecks, color, opacity, thickness and motion. |
| C2 | `item_flour` | A soft powder mound with a matte, irregular edge. |
| D1 | `home_gel_nest` | Low open cradle. Keep the approach and the resting hollow clear. |
| D2 | `home_nutrient_pool` | Reuse B8 as the ceramic insert. Drive one fill surface from nutrition. |
| D3 | `home_storage_sac` | One soft membrane, changing fullness with visible instances of stored items. |
| D4 | `home_mycelium_bed` | One low bed with a visible fungal network. Attach A4 without duplicating its meshes. |

## Runtime handoff

The [gameplay catalog](../define-survival-data-tables/design.md) reserves each ID using a temporary primitive or shared pickup reference. These entries carry no production approval. Replace each entry in place only after its subject is approved. Keep the ID and check that the loader supports the approved representation before registration.

The same pickup object moves between the bush, carrier, leaf and sac. The shell and pod reuse the pickup mesh. Water projects the item color and motion through `carried_spheres` and `carried_colors`. The last component of each color is the breakdown fraction from 0 to 1. A completed batch has one blob entry, with a separate stone entry after grinding. Read crop maturity from live plot timers, sac contents from storage, and pool fill from nutrition divided by capacity.

## Production after review

Use the existing [procedural model workflow](../../../docs/design/world/procedural-models.md) where useful. Model in Godot metres and keep a single silhouette per type. Use a ground-contact pivot for rooted props and facilities and a consistent local center for carried items. Keep harvesting anchors independent from collision and the visible count. Bind the art under the agreed IDs. The catalog remains authoritative for physical size and ownership.

Verify the approved look at normal follow distance with UI hidden. Compare single-object and shared-context views in the same light. Inspect gel thickness against grass, wet ground and the blue body. Check the orange pulp remains distinguishable from the life core. Record the matched views and any deviations before asking for in-game acceptance.
