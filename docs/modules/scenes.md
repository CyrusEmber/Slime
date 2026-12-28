---
owner_files:
  - data/entries.json
  - tools/generate_entries.py
  - scripts/gen/preset.gd
  - scripts/entry/playground.gd
  - scripts/entry/main.gd
  - scripts/entry/crawl_playground.gd
  - scripts/entry/alpine_lake.gd
  - scripts/gen/gen_scene.gd
  - scripts/ui/debug_hud.gd
  - scripts/core/collision_bounds.gd
  - scripts/debug/slime_physics_menu.gd
  - scripts/core/language.gd
  - scripts/ui/localized_text.gd
  - localization/zh_CN.po
  - localization/en.po
  - tools/check_localization.py
  - scripts/debug/slime_gm.gd
  - scripts/ui/gm_theme.gd
  - scripts/hero1/hero1_cloth.gd
  - scripts/hero1/hero1.gd
  - scripts/gen/pilgrim_load.gd
  - scripts/hero1/hero1_prebuilt.gd
  - tools/prebuild_hero1.gd
  - tests/test_hero1_prebuilt.gd
  - assets/shaders/hero1_halo.gdshader
  - assets/shaders/hero1_hollow.gdshader
  - assets/shaders/hero1_ember.gdshader
  - assets/shaders/hero1_flame.gdshader
  - assets/shaders/hero1_cinders.gdshader
  - scripts/hero1/hero1_cape.gdshader
  - scripts/hero1/hero1_wool.gdshader
  - scripts/hero1/hero1_cloth_motion.gdshaderinc
  - tools/probe_hero1_cloth.gd
  - tools/probe_hero1_run.gd
  - tools/probe_hero1_pilgrim.gd
  - tools/probe_hero1_rig.gd
  - scripts/hero1/hero1_vespers.gd
  - scripts/hero1/hero1_reconstruction.gd
  - assets/shaders/hero1_reconstruction.gdshader
  - scripts/hero1/hero1_sunset.gd
  - assets/shaders/hero1_sunset.gdshader
  - assets/shaders/hero1_sunset_ash.gdshader
  - assets/shaders/hero1_ash_motion.gdshader
  - assets/shaders/hero1_ash.gdshader
  - tools/probe_hero1_necklace.gd
  - scripts/hero1/hero1_assembly.gd
  - scripts/hero1/hero1_shadow.gd
  - tools/hero1_meshopt.py
  - tools/hero1_runtime.py
  - tests/test_hero1_runtime.py
  - addons/hero1_export/plugin.gd
  - addons/hero1_export/files.gd
  - scripts/hero1/hero1_assembly_cloth.gdshader
  - scripts/hero1/hero1_necklace.gd
  - scripts/hero1/hero1_twin_flame.gd
---

# Entries and presets

`data/entries.json` defines the [two generated scene roots](../../openspec/specs/scene-layout/spec.md). Regenerate with `python tools/generate_entries.py`.
Open the [custom Godot editor](../../engine/README.md#play-the-game) with `run-slime.bat` after building it with `./engine/build.ps1`. F5 runs `play_test`. New [survival](inventory.md#island-survival) games start and initially respawn in the broken laboratory vessel on the mainland. Continue restores the saved position and checkpoint.

F6 on `pcg_test` starts in the same vessel. Follow the overland roads to the valley or take the long sea bridge north to the capital island. F7 opens the editor for the whole world. Loading a valley draft here retains the mainland. Press F7 again to play the edited layout. PCG region selection affects the editor view only.

Neither entry accepts mode-selection arguments. Tests instantiate shore, crawl and [phase](forms.md) fixtures independently.

Use ordered rows in `data/presets/`. Declare a resource before its references and a parent before its children. Use one root and unique sibling names. A node uses a Godot type or a nested preset. Properties can use `asset`, `ref` or `variant` descriptors. Each build owns its resources. Script, shader and mesh properties load before dependent fields.

## Hero1 on the island and in the clothing preview

### Rig and export

The [editable animation rig](../../production/models/hero1/parts/rig/README.md) is a separate candidate under Hero1 → 人形骨架与绑定. The island and the existing run and walk previews still use their own assembly paths. The rig GLB carries the skinned body and weapon sockets. The Blender file also contains the controls and the independent Vespers prop.

Use the same scratch directory and GPU setup as the cloth probe below. Run `python tools/capture.py --fixed-fps 60 --resolution 1280x720 --script res://tools/probe_hero1_rig.gd` to check that the submitted GLB has a single skeleton, every mesh is skinned and the three garments retain skinning when bound to the GPU cloth solver. The check also measures hem travel under wind.

The survival course places Hero1 beside the kiln on the west terrace. The island and running preview use the installed Hero1 assembly and Vespers in `production/runtime/hero1/`. Only explicit adoption updates their GLBs and hash manifests. Submitting or restoring a local candidate leaves both unchanged.

The exporter batches compatible rigid parts and uses meshoptimizer to reorder opaque triangles and vertex fetches. Each attribute follows the same vertex permutation. It preserves oriented triangles, unused seam vertices, material slots with runtime bindings and all UV channels. The current board GLBs contain positions and normals. Cloth coordinates are generated at runtime. Windows exports use Visual Studio x64 C++ tools to compile the three meshoptimizer routines from the source tree prepared by `engine/build.ps1`. The DLL stays in `engine/.build` and is cached by source digest. Running the game from the shipped GLBs needs no compiler.

Only batches made entirely of closed, outward-wound opaque rigid pieces use backface culling. Keep open or mixed surfaces, named attack overlays, cloth, the visor and necklace double-sided. Keep the motion and finish tables in sync with the Godot loaders. The assembly and sword cast shadows with their visible meshes. The optional position-only mesh in `scripts/hero1_shadow.gd` (experiment 2.3) is disabled because it increased memory use without consistent GPU savings. The `hero1_sunset` regression checks both casters and rejects auxiliary shadow meshes. See Hero1 → 游戏内 → 骑士近景 for the combined 2.1, 2.2 and 2.4 result. The four individual experiments remain available for comparison.

### Runtime assembly

On startup and restart, `addons/hero1_export/files.gd` verifies the game GLB against its manifest and the adopted `part.json`. A missing or stale derivative can fall back to the checked local intermediate with a warning. The export plugin packs the selected GLB, its part profile and any runtime manifest under `res://assets/models/hero1/`. Local board history is optional. Check the shipped vertex streams with `./verify.ps1 -Quick` and check spawn, restart and grips with `./verify.ps1 island_playground hero1_sunset`.

Before editor play or export, the Hero1 plugin checks the offline fit. Missing or outdated inputs trigger a headless build through `tools/prebuild_hero1.gd`. The ignored `production/.local/hero1/prebuilt/` directory holds native mesh data, local joint transforms, fitted wool, material overrides, skinned chain strands and the resting sword grip. Export includes the native resource and its manifest alongside the source fallback. No extra scene is needed.

In scheduled survival play `WestTerrace/Hero1` is the persistent anchor. [WorldLoad](../design/world/loading.md) requests `pilgrim_load.gd` only near the player, landing or camera. It verifies the native fit on a worker and falls back to GLTF import. The gameplay thread attaches `Visual` and rebinds weather on each return. The cape solver starts on first close approach. Use `--verbose` for its diagnostics. Trials and previews retain the original import. Run `./verify.ps1 model_stream hero1_prebuilt hero1_sunset` to check streaming, the fit and the original swing. Add `-- --prebuilt` to the standalone sunset test to require the prebuilt route.

`scripts/hero1.gd` uses the assembled resting pose and applies island weather to the armor. The running preview drives the same joint groups from its gait. Both draw four tapered gold arcs behind the hood, shade the cheek plates and apply the unlit hollow to surface 0 of `Visor/Helm_Coif`. Keep the inner steel on surface 2 of `Visor/Helm_Visor` intact. The standalone clothing probe still uses the combined fitting visor with its coif on surface 3.

The texture-free preview omits procedural roughness. For those finishes the shared assembly loader uses the V11 Principled values before weather is applied. Keep explicit roughness from later exports. The warm island fill uses render layer 11 on the armor and excludes the head, cloth, sword and sky. On the visor only the outer gold gets its polished finish back.

### Vespers and ember effects

`scripts/hero1_vespers.gd` fits both hands to the island sword at 0.893 and 0.969 m from its tip along local +Y. The walk preview shares the finger pivots and arm fit but keeps its one-handed shoulder carry. The island preserves the sword's steel and emissive crack materials. Both `Vespers/Ash` and the Sunset burst `ShedAsh` alternate dark grey flakes and dark red embers in world space. Keep both counts even for a 1:1 split. Embers pulse independently. `BladeMist` follows the blade in local space and stays out of the burst. Only the point leaves a fine gold arc. Check both wrists, the guard silhouette and the legibility of the cracks from the front and side after a sword or gauntlet revision.

Vespers V18 uses 20,966 triangles in game, including 2,656 for the crossed leather wrap. The reducer works from the unbatched model to preserve the broken sun as a separate mesh. Both blade shells retain their fracture boundaries. Two embedded PNGs carry the color, heat mask, object-space normal XY, roughness and metalness for both faces. Hero1 reads the emission scale from the GLB during reconstruction and Sunset. The adopted Blender model and board mesh retain the full relief. Review the matched renders under Hero1 → 建模 → 晚祷 → 减面对比.

The mist covers the ash and silver sections only. It fades over the last 60 mm before the 0.77 m cutoff measured from the tip. Keep the guard, grip and pommel clear. The inlay and fissures glow red during Sunset and return to dark red after cooling.

Run `./verify.ps1 hero1_embers` without the model GLBs to check the particle split, mist isolation and cleanup after a failed necklace fitting.

For split Vespers models, `sword.set_reconstruction(value)` clamps progress to 0–1. The silver mesh stays visible. The independent ash mesh uses a local mask from the slanted fracture to the tip. `GatheringAsh` follows the front during reconstruction. Mist and drifting embers fade in behind the moving front. After the blade reaches full length its enamel and embers cool over 1.65 seconds. Sunset can raise both to full brightness during cooling. Both swing previews grow the sword before the cut and retract it during recovery. The empowered pass adds heat inside the same mask. The earlier one-piece asset keeps its original behavior.

In a debug build, press `O` near the kiln to preview 残阳 or `Shift + O` for the same low sweep with ordinary lighting. The island calls `hero.swing_vespers(empowered)` once and ignores overlapping requests until recovery. The pose runs before necklace simulation. The empowered pass lights the pendant, guard and fissures together, records the last 0.48 seconds of the edge path and sheds ash in world space. This is a visual preview with no hit or heat transfer. Run `./verify.ps1 hero1_sunset island_playground` for grip alignment, pose parity, cleanup, repeat casts and restart.

### Cloth, fittings and materials

`scripts/hero1_wool.gdshader` uses a Caban nap on the hood and a quieter herringbone weave on the scarf. The scans come from [Poly Haven Caban](https://polyhaven.com/a/caban) and [Poly Wool Herringbone](https://polyhaven.com/a/poly_wool_herringbone), photographed by colormass and processed by Rico Cilliers, CC0. Read diffuse as sRGB, OpenGL normals and AO/roughness as linear data. The shader uses the [Charlie distribution with Neubelt visibility](https://google.github.io/filament/main/filament.html#materialsystem/clothmodel) for the brushed fibres. Keep the dark lining separate from the exposed nap. Compare the variants under Hero1 → 游戏内 → 盔甲与兜帽. V1 and V2 are the matched pair.

`tools/probe_hero1_cloth.gd` loads the fitting assets directly, leaving both generated entries unchanged. `scripts/hero1_cloth.gd` pins a 17 × 25 GPU Cloth Sim proxy at the cape's top seam (0.952 m). `scripts/hero1_cloth_motion.gdshaderinc` interpolates the displacement on the detailed cape. The rear hood and mantle sample the same shoulder motion over their skeletal animation, with the crown and face opening excluded. Their mask uses the cylindrical wool UVs from `tools/hero1_cloth.py`. The nape spring also receives the cape's wind and inertia. Particle readback is limited to the verification tools.

The cloth probe reads the frozen fitting in `production/.local/hero1/cloth/v3/` or the portable V3 copy in `production/models/hero1/parts/cloth/latest/`. Inside `./tools/with-temp.ps1` set the child process environment variable `SLIME_CLOTH_CAPTURE` to the absolute scratch directory and set `GODOT` to the executable. Use `python tools/capture.py --fixed-fps 60 --resolution 480x800 --script res://tools/probe_hero1_cloth.gd` for walking, braking, turning and wind. Append `-- --still-air` for the control.

The assembly loader binds the submitted armor on both sides, the necklace and the three cloth meshes. Assign new components to their joints in `scripts/hero1_assembly.gd`. The island starts the cape solver directly when wind is enabled. In the running preview the hidden V3 fitting supplies the animated head pose and cloth simulation.

The guard and pendant each have a `LivingFlame` mesh with independent motion and world-space cinders. Call `Vespers.light_guard` after parenting the sword, then advance the wearable after posing the sword. Both crests follow the same skill heat. Preserve the guard's rolled gold and burnished edges. Check both crests through ordinary and repeated empowered swings with `./verify.ps1 hero1_sunset`.

The necklace binds one `hero1_ember.gdshader` material per wearer to both `H1 · Pendant | Twin flame` surfaces. Keep the fracture and bezel on their original materials. The runtime `LivingFlame` mesh carries both tapered flames above the insets. Its `hero1_flame.gdshader` shares the inset clock, fire noise and energy. It bends the tips with pendant motion and raises them during sword skills. Set the [five flame controls](../design/world/hero1.md#双瓣圣火的调节) on `runner.wearable` before its next `advance(delta)`. The short-range light follows the pendant. Run `tools/probe_hero1_necklace.gd` headless to check the controls and chain motion, or on the GPU without `--stride` for a five-second close-up.

Both views generate cylindrical wool coordinates on the assembled hood and mantle in memory. `scripts/hero1_cloth.gd` rolls the lining behind the cheek guards, opens the hem at the jaw and turns it in at the collar. It rebuilds normals and tangents. The green vertex channel shades the lining and collar tucks. UV2 stores the opening distance and fold depth in millimetres for the hood, and the original fold height and front wrap weight for the collar. Check the front and 45-degree views under Hero1 → 游戏内 → 盔甲与兜帽 after changing the unwrap or visor.

When the assembled mantle ends behind the gorget, `front_wrap()` uses just the forward triangles of the V3 fitting in `assets/models/hero1/cloth.glb`. They share the assembled mantle’s motion and wool shader. Keep its nape, lining and the current hood. The extra panel is skipped when the assembly has its own full front.

### Capture and review

Record the full-body view with `python tools/capture.py --fixed-fps 60 --resolution 1280x720 --script res://tools/probe_hero1_run.gd`. Use `--script res://tools/probe_hero1_necklace.gd -- --stride` for the front view. Both require a GPU. Encode all 450 frames at 60 fps from `run/run_%03d.png` and `run_%03d.png` respectively. Keep the verified H.264 clips as `run_0.mp4` and `run_front.mp4` in `production/.local/hero1/run/<center.glb SHA-256>/` using the digest printed by each capture. The board hides earlier clips when the mesh changes.

For the [first encounter](../design/character-methods.md#第一件样片--溪边的无名英雄), use the same scratch setup with `python tools/capture.py --fixed-fps 60 --resolution 1280x720 --script res://tools/probe_hero1_pilgrim.gd`. The preview loads the latest assembly and Vespers, with a fixed camera 0.20 m above the floor. The script drives forward motion and plants the boots in world space. It checks reach, foot and grip drift, the halt, gaze, departure and cape. Encode `run_%03d.png` from the scratch root at 60 fps for 600 frames. Review frames 180, 360, 444 and 564 for the walk, stop, upward gaze and departure. This rehearsal leaves the island at rest.

Run `python tools/hero1_cloth_review.py <baseline-frame-directory>` inside the same block with Pillow, NumPy and imageio-ffmpeg. The baseline needs the full matched sequence. Save requested review evidence before leaving the block. Historical scripts beside the original run files still assume the old directory layout.

## Language

Use F10 or 中文 / EN in Build, inventory or F3. See the [localization guide](../design/localization.md) for text binding, PO updates and checks.

## Verification

Run `./verify.ps1 presets island_playground` to check property types, preset graphs and both roots. Only the preset test enumerates Godot property lists. `python tools/generate_entries.py --check` detects extra, missing or stale scenes without writing files.

### Rebuilding Hero1 locally

Use `python tools/hero1_runtime.py --part assembly` or `--part vespers` after installing Blender and building the engine. The tool checks the adopted source, intermediate and runtime digests. An unadopted unit retains its packaged GLB. For a separate clean checkout set `SLIME_ENGINE_BUILD` to a trusted existing engine build directory containing the matching meshoptimizer source.

