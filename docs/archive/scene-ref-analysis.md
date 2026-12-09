# Scene Reference Analysis — ref.png

## Camera
- Perspective (not orthographic)
- Pitch approx 45–50° downward, slight tilt right
- Focal point: grass/sand boundary, center-left, where the main flower clump sits
- Depth of field: foreground sand and far background both soft; midground (grass/flowers) sharp
  — produces a miniature-diorama read

## Light
- Low-angle warm white, entering upper-left
- Estimated elevation 15–20°, azimuth ~40° from viewer's left
- Volumetric shafts: sparse, low density, soft edges with internal noise — not straight cylinders
- Palm shadow on sand: clearly diffused, no hard edge
- Grass-terrace underside: deep contact shadow, L est. 0.08–0.12 (not dead black)

## Color samples (visual estimate, not pixel-exact)

| Role             | Approx hex  | H (HSV) | S    | V    |
|------------------|-------------|---------|------|------|
| Grass shadow     | #1f4a22     | 123°    | 0.56 | 0.29 |
| Grass mid        | #2f6a1c     | 110°    | 0.73 | 0.42 |
| Grass highlight  | #86c93a     | 92°     | 0.72 | 0.79 |
| Flower blue-purple | #8a7fd8   | 248°    | 0.42 | 0.85 |
| Flower pink      | #f0c8d8     | 340°    | 0.17 | 0.94 |
| Flower white     | #f6f0d8     | 46°     | 0.12 | 0.96 |
| Sand bright      | #f2e2b4     | 43°     | 0.26 | 0.95 |
| Sand dark/wet    | #d8c48f     | 41°     | 0.34 | 0.85 |

Hue groups confirmed: 3 — green (90–125°), purple-pink (240–345°), warm sand (40–50°).
Extra hues present (rock grey, water blue-green, needle-tree dark green) are props/environment only.

## Distribution
- Grass: single species, long blades, dense on terrace top; 8–10 small isolated clumps scattered on sand
- Flowers: one main clump (~35% of frame width), center-left; edge fades from dense to sparse over ~30–40 px.
  Scattered white tall stems and 3–4 single purple stems outside the clump.
- Main clump composition: blue-purple majority, pink accent, white sprinkled
- Stone retaining wall: continuous row along terrace cross-section, irregular stone sizes, 2 visible courses
- Rocks on sand: 1 large mossy rock bottom-left, cluster of 3–4 on right shoreline
- Palms: 2 trees, both right side, crown overhangs sand, fronds clearly drooped
- Needle trees: 3–4 on terrace top and left edge (not in spec; skip for now)
- Player character (slime) is in the flower clump center — small, do not model in this pass

## Boundary (grass → sand)
- Transition band: approx 25–45 px at 856 px wide ≈ 3–5% of frame width
- Falls within 18–60 px target
- Grass overhangs slightly; underside has a dark contact band
- Sand has ~8 isolated stray grass tufts; they are smaller and lighter than terrace grass

## Detail tiers
- Foreground (bottom 20%): sand texture, blurred; small rock and stray grass softened
- Midground (20–70%): grass blades, flower petals, terrace wall — visual center, sharpest
- Background (70–100%): grass slope, stone wall top, trees, water — color masses, no fine detail

## Parameters confirmed vs. JSON defaults

| Parameter            | JSON default | Reference read        | Action                        |
|----------------------|--------------|-----------------------|-------------------------------|
| terrace.edge_slope_deg | 9°         | Near-vertical (wall covers) | **Change to 36°** (step-2 rule: 32–42°) |
| light.azimuth_deg    | 42°          | ~40° ✓                | Keep                          |
| light.elevation_deg  | 18°          | 15–20° ✓              | Keep                          |
| flower.cluster_count | 3            | 1 main + scatter      | Tune in Round 2               |
| terrace_wall.rows    | 2            | 2 courses visible ✓   | Keep                          |
| grass.scatter_in_sand| 40           | ~8–10 clumps          | May lower to 20 in Round 2    |
