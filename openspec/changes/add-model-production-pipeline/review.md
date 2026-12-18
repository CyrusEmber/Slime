# Review on 2026-12-17

## Project comparisons

Run `model-board.cmd` and select a category in the header. The board reads local captures in `screenshots/`. It skips comparisons with fewer than two available versions. Saved visual rounds use the baseline and shot names from `screenshots/islet/<label>/meta.json`. The board does not publish rounds or infer acceptance.

For new comparisons, place identically named images in `screenshots/review/<subject>/v1/` and `v2/`. Supported extensions are PNG, JPG and WebP. Add `motion.mp4` to each version for paired playback. The A player controls both videos. Playback aligns elapsed seconds from the beginning of each clip. Reviewers should check action timing and camera alignment before drawing conclusions.

## Design provenance

The original sample board mislabeled artwork as V2 and a V4 render as V9. Discard those sample screenshots. The fixture now uses synthetic colors. The real board checks use the staged Ashen Dawn revisions and Hero1 cloth clip.

- [V2 front](../../../assets/models/production/ashen_dawn/exports/reference-v2.png) shows source GLB, Silver-HD and the original V2 assembly crop.
- [V4 front](../../../assets/models/production/ashen_dawn/exports/7b7fd0261e773943dcb0.png) and [V4 left](../../../assets/models/production/ashen_dawn/exports/f990af7152ceb4800975.png) show the original GLB, Ashen Dawn Silver-HD and V4. Silver-HD left mirrors the right view. There is no independent right view of the left greave. Hero1 Tripo V5 contours remain part of the historical V4 build record only.
- [Hero1 whole](../../../assets/models/production/hero1/exports/whole-glb.png), [arm artwork](../../../assets/models/production/hero1/exports/arms-ref.png) and [arm GLB](../../../assets/models/production/hero1/exports/arms-glb.png) show the revised board. Regenerate the four orthographic source views with `python tools/model.py analyze hero1 --review`. Legacy crops support visual inspection only. Knee and boot detail cameras have no matching source view.
- [Desktop](../../../assets/models/production/ashen_dawn/exports/corrected-board-1440.png) and [narrow](../../../assets/models/production/ashen_dawn/exports/corrected-board-390.png) compare V2 and V4 in the same studio. The 03 images are inherited V2 plates in the V3 leg scene, captured beside 04 by ashen_dawn_shin.py. Cross-design comparisons withhold geometric error claims.
- [Whole view](../../../assets/models/production/ashen_dawn/exports/fcfad719a9c04f4edf29.png) shows Silver-HD and trial assemblies 7e16db4a21c95e4e5e18 and 460ee78841049be03d17. Both pin whole V1 and leg V3. Only the left greave changes.
- [Hero1 cloth V3](../../../assets/models/production/hero1/work/hero1_cloth_v3/motion.mp4) exercised seeking, speed, loop, fullscreen and switching. Ashen Dawn has still images only.

## Retrieval and fit

The offline V4 front and left query returned eight images and flagged the mirrored left view as partial. The V4 front has a deeper central V and a longer ankle flare than V2. At the estimated ankle height of 195 mm, the selected source section spans 62.98 × 73.66 mm. These dimensions describe the source leg. Knee and ankle centers remain estimates.

Cached assembly checks cover 0–90° in 15° steps. V2 has a 6.34 mm sampled boot gap and no detected intersections. V4 fails at 0° with 614 boot/shin triangle pairs and 90° with 982 thigh/shin pairs. Independent ankle motion, soft inserts and trim curves remain untested. The confirmed composition test used temporary review records. No owner decision was written.

## Verification

Focused model tests, both browser runs, project quick checks (50 tests, two scenes, no doc drift) and strict OpenSpec validation passed.

## Initial rehearsal failure (superseded)

The isolated rehearsal restored 2,263 owned files by hash and reopened 26 Blender files. It correctly exited with failure. All three Hero1 cloth files refer outside the restored tree. V1 points to a missing build/hero1_helmet_v1/Hero1-Helmet.blend. V2 and V3 still depend on the original output/hero1_helmet_v1/Hero1-Helmet.blend. Seven further missing builder inputs cover knee loft, lower knee, greave, boot V5, cuisse V2, fauld and cuirass V3. No archive was present. Archive and restore conflicts were tested with fixtures. The unrelated oil verification log was skipped.

## Migration verification

The seven Hero1 dependencies from the lofted knee through the cuirass now use the assembled Hero1-Armor.blend. The ten affected builders ran independently in background Blender. The reconstructed V3 cuirass assembly contained 300 meshes. The component names, vertex coordinates, face topology, material assignments and transforms checked against the source matched. The original GLB comparison pass loads the manifest-pinned GLB separately. No source geometry changed.

The initial cloth finding was a false positive. Blender reported weak origin paths for appended local IDs. The three cloth files have no linked libraries. The inventory preserves these origins separately and still reports external dependencies. An absent historical origin does not establish that an old helmet and a current helmet are identical.

The initial migration command is `python tools/model.py stage-work --blender <executable>`. The script preserves the old tree, records the source hashes and revision ownership in `assets/models/production/work-migration.json` and refuses conflicting copies. Each model has mutable builder directories under `work/` and an `archive/work/` area. Registered part revisions retain their original records. The board prefers working copies over the legacy tree and suppresses archived duplicates. Use the active tools in `tools/`, including `probe_hero1_run.gd` and `hero1_shoulder_sheet.py`. The latter uses the recovered V11 reference verified against all three historical review sheets.

The isolated `python tools/model.py rehearse --blender <executable>` check restored 2,263 files from the migrated working copies and reopened 26 Blender files. There were zero unresolved external links or missing required inputs. The check uses the initial hashes, so subsequent edits will cause a conflict. Real archive entries were absent. Fixture tests cover archive shadowing, dependency protection and refusal to overwrite. The optional earlier cuisse and cuirass views were absent in the legacy tree. This first rehearsal left the original files intact.

Both Godot probes passed headless script checks. The real board passed desktop, narrow and playback checks after migration. No new GPU cloth simulation or owner acceptance was performed.

## Authorized cleanup on 2026-12-17

After checkpoint 945856d, the owner authorized migration and cleanup. We removed 2,263 legacy model files (2,356,198,057 bytes) from output after matching both copies against the SHA-256 manifest. We preserved the four unrelated oil logs, the import boundary and unrelated directories. Keep the local work directories backed up separately because Git excludes some media and raw frames.

After cleanup, the isolated rehearsal restored all 2,263 files from work and reopened 26 Blender files with no unresolved links or missing inputs. All 253 registered board media paths resolved. The 30 model tests passed. Visual acceptance remains pending.

### Hero1 iteration cleanup

The owner then approved retiring arms V1–V2, cape V1, helmet V2, shoulders V3–V6 and V8–V9, cloth V1 and intermediate animation frames. This removed 1,895 files (1,738,389,306 bytes). Cloth frames 004, 092 and 416 remain for each fitting. V1's three frames and video are stored separately in `assets/models/production/hero1/archive/evidence/hero1_cloth/`. All seven MP4 files decoded to their expected frame counts. Back up these local videos separately. Encoding new comparisons requires recapturing complete sequences.

The working manifest now covers the 364 surviving files. The isolated rehearsal restored all 364 and reopened 16 Blender files without missing inputs or unresolved links. All 334 remaining board media paths resolved, including every previously registered path outside the retired versions.
