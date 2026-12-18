---
name: slime-model
description: Create, edit, register or review SlimeGame models, Blender parts, model references and versioned board previews. Use for model-specific missing previews and fit checks. Ordinary PCG, gameplay tuning and general UI work use project rules.
---

Work from the Slime root. Use background checks and the project scratch helper. Never open 自定义对比 for models.

Read only the requested part, version, region and view. Reuse unchanged results. Skip unrelated guides, scripts, history and full reports. Never open or analyze originals with confirmed defects, including duplicates or derived measurements. Respect user reports immediately. Use the working mesh and relevant design instead.

- Raw GLB analysis → `python tools/model.py inspect-glb "<file.glb>"`. Add `--parts` for per-primitive measurements or `--topology` for exact-position edge checks. For shape use `--sections 25 50 75 --normal 0 1 0 --thickness --curvature` (percent along native XYZ normal). Optional `--svg <new.svg>` and `--details <new.json>` keep full samples out of chat. Normal chords estimate local thickness on closed primitives. Use `--components` or `--symmetry z` only when relevant. Skip when context suffices.
- Geometry or new shots → [modeling](references/modeling.md). Capture only on request.
- Existing images → `python tools/model.py pair A.png B.png output.png` for matching shots, A left. Inspect the result locally.
- Registered versions → `python tools/model.py compare <model> <part> --a vN --b vM --view front --brief`. Use ref/current for design vs selected model. For details append `--crop X Y W H` to either command (pixels from top left per panel). Inspect the PNG and limits.
- [Review](references/review.md) only for comparison options or an explicitly requested model board.
- [Catalog](references/catalog.md) for storage or history. [Publication](references/capture.md) only for an explicit release.

Post evidence only on request. Technical checks and owner acceptance are separate.
