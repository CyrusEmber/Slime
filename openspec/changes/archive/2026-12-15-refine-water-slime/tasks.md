## Ground contact revision

Both materials use `support_plane`, `contact_compression` and the current surface normal. Gloss fades near the support plane. As the surface tilts toward the ground, the gel shifts toward a lighter blue. The refractive material also samples the ground through the gel. The earlier Blender bake is retained as source material only.

- [x] Replace the baked lines with contact shading and review both materials at rest, in the air, on landing and while rolling.
- [x] After acceptance, promote the review in `docs/diorama-reviews/index.md` and archive this change.

Compare `screenshots/water_slime/contact_before/` with `contact_02/` at 1280 × 720, 28° vertical FOV and 60 fixed frames per second. At the lower edge, compare median sRGB luma (0–255) across 36 pixels centered at x with the same sample 10 pixels higher. The rise fell from 40.1 to 3.6 in island000 (560, 536), from 22.6 to −0.7 in course000 (620, 581) and from 28.0 to −0.1 during the roll in course095 (640, 595). Contact compression was zero in both airborne views (022). The first pass lost the transparent outline against the floor. The second keeps a blue tint at the edge.

## Earlier baked material trial

`gel_caustics` is a linear RGB texture on the original SlimeBall UVs. Red carries threads, green density and blue the wider glow.

The Blender file contains a packed copy and two node frames. To rebake in Cycles, connect **Bake RGB** to the material surface output and select **Godot | linear masks** as the image target. Bake Emit with a 12 px adjacent-faces margin. Save the image to `assets/textures/slime_caustics.png`, refresh the packed copy and reconnect the Principled BSDF for preview. The mesh uses local Y for height. Godot adds the expression, internal bubbles and cargo.

## Integration order

- [x] 1. Author `assets/models/source/water_slime.blend` and export `assets/textures/slime_caustics.png` with its Godot import settings. Inspect the rendered material and the UV bake.
- [x] 2. Implement depth and sheen in `assets/shaders/slime_jelly.gdshaderinc` against the interface above. Check both shader paths in Forward+.
- [x] 3. After 1 and 2, bind the texture in `scripts/slime_appearance.gd`. Review the same close, play, jump, float and cargo views. Record the measurements in this change.

## Review

Under `screenshots/islet/`, compare `gel_base_bf8887b` and `water_gel_03`. Both use 1280 × 720, 28° vertical FOV and 60 fixed frames per second. The face camera looks at the body centre from an offset of (0, 0.46, 2.85) m. The paired jump uses every second frame for one second.

Grass hides part of the low landing. The second pair, `gel_high_base` and `gel_high_final`, uses the same scene with the bf8887b and revised shaders at an offset of (0.32, 2.14, 2.75) m. In `water_gel_review/landing.gif` the threads flatten with the body at frame 56 and stretch on rebound without a visible seam.

In the face view, the lower body rectangle (423, 300) to (610, 454) exclusive goes from 0.4594 to 0.5107 median luma. Luma standard deviation rises from 0.0109 to 0.0641. Neither patch clips. The first sky streak crossed the cheek. Narrowing it and fading it near the face kept the cheeks clear. The pools follow the lower skin during the jump and remain visible through the waterline. The stone silhouette is visible in `water_gel_loaded/stone.png`.

`water_gel_review/` contains the pairs, jump replay and island measurements. The hero and beach presets omit the player. Both still miss the baseline saturation, shadow hue, edge density, grass share and sand share targets.

Rechecking the saved metrics with reference targets enabled also flags hue histogram distance and saturation delta. Hero measured 0.590 and 0.106, beach 0.426 and 0.124. The limits are 0.35 and 0.08 respectively. The owner accepted the material on 2026-12-15. The recorded metric misses remain.

## 2026-12-15

Accepted by the project owner for archival based on existing work.
