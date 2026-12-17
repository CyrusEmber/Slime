# Review on 2026-12-17

## Design provenance

The original sample board mislabeled artwork as V2 and a V4 render as V9. Discard those sample screenshots. The fixture now uses synthetic colors. The real board checks use the staged Ashen Dawn revisions and Hero1 cloth clip.

- [V2 front](../../../assets/models/production/ashen_dawn/exports/reference-v2.png) shows source GLB, Silver-HD and the original V2 assembly crop.
- [V4 front](../../../assets/models/production/ashen_dawn/exports/reference-v4.png) and [V4 left](../../../assets/models/production/ashen_dawn/exports/fbd2f6e57d6436486400.png) show source GLB, Tripo V5 contour reference and V4 silver/gold plates. The builder reads Tripo V5 silhouettes into Registration.csv and reuses the silver and gold materials. The art is an estimated registration. Silver-HD left mirrors the right view. Tripo V5 right is occluded.
- [Desktop](../../../assets/models/production/ashen_dawn/exports/real-board-1440.png) and [narrow](../../../assets/models/production/ashen_dawn/exports/real-board-390.png) compare V2 and V4 in the same studio. The 03 images are inherited V2 plates in the V3 leg scene, captured beside 04 by ashen_dawn_shin.py. Cross-design comparisons withhold geometric error claims.
- [Whole view](../../../assets/models/production/ashen_dawn/exports/fcfad719a9c04f4edf29.png) shows Silver-HD and trial assemblies 7e16db4a21c95e4e5e18 and 460ee78841049be03d17. Both pin whole V1 and leg V3. Only the left greave changes.
- [Hero1 cloth V3](../../../output/hero1_cloth_v3/motion.mp4) exercised seeking, speed, loop, fullscreen and switching. Ashen Dawn has still images only.

## Retrieval and fit

The offline V4 front and left query returned eight images with no missing views. The V4 front has a deeper central V and a longer ankle flare than V2. At the estimated ankle height of 195 mm, the selected source section spans 62.98 × 73.66 mm. These dimensions describe the source leg. Knee and ankle centers remain estimates.

Cached assembly checks cover 0–90° in 15° steps. V2 has a 6.34 mm sampled boot gap and no detected intersections. V4 fails at 0° with 614 boot/shin triangle pairs and 90° with 982 thigh/shin pairs. Independent ankle motion, soft inserts and trim curves remain untested. The confirmed composition test used temporary review records. No owner decision was written.

## Verification

Focused model tests, both browser runs, project quick checks (50 tests, two scenes, no doc drift) and strict OpenSpec validation passed.

## Initial rehearsal failure (superseded)

The isolated rehearsal restored 2,263 owned files by hash and reopened 26 Blender files. It correctly exited with failure. All three Hero1 cloth files refer outside the restored tree. V1 points to a missing build/hero1_helmet_v1/Hero1-Helmet.blend. V2 and V3 still depend on the original output/hero1_helmet_v1/Hero1-Helmet.blend. Seven further missing builder inputs cover knee loft, lower knee, greave, boot V5, cuisse V2, fauld and cuirass V3. No archive was present. Archive and restore conflicts were tested with fixtures. The unrelated oil verification log was skipped.

## Migration verification

The seven Hero1 dependencies from the lofted knee through the cuirass now use the assembled Hero1-Armor.blend. The ten affected builders ran independently in background Blender. The reconstructed V3 cuirass assembly contained 300 meshes. The component names, vertex coordinates, face topology, material assignments and transforms checked against the source matched. The original GLB comparison pass loads the manifest-pinned GLB separately. No source geometry changed.

The initial cloth finding was a false positive. Blender reported weak origin paths for appended local IDs. The three cloth files have no linked libraries. The inventory preserves these origins separately and still reports external dependencies. An absent historical origin does not establish that an old helmet and a current helmet are identical.

The initial migration command is `python tools/model.py stage-work --blender <executable>`. The script preserves the old tree, records the source hashes and revision ownership in `assets/models/production/work-migration.json` and refuses conflicting copies. Each model has mutable builder directories under `work/` and an `archive/work/` area. Registered part revisions retain their original records. The board prefers working copies over the legacy tree and suppresses archived duplicates. Use the active tools in `tools/`, including `probe_hero1_run.gd` and `hero1_shoulder_sheet.py`. The latter uses the recovered V11 reference verified against all three historical review sheets.

The isolated `python tools/model.py rehearse --blender <executable>` check restored 2,263 files from the migrated working copies and reopened 26 Blender files. There were zero unresolved external links or missing required inputs. The check uses the initial hashes, so subsequent edits will cause a conflict. Real archive entries were absent. Fixture tests cover archive shadowing, dependency protection and refusal to overwrite. The optional earlier cuisse and cuirass views were absent in the legacy tree. Unrelated output logs and all legacy originals remain in place.

Both Godot probes passed headless script checks. The real board passed desktop, narrow and playback checks after migration. No new GPU cloth simulation or owner acceptance was performed.
