---
name: slime-model
description: SlimeGame model editing, asset management and review. Exclude ordinary gameplay, PCG and UI.
---

Use only the requested unit, view and version. Skip confirmed defective originals, duplicates and derived measurements. Use the working mesh and relevant design. Never open 自定义对比 for models.

- Status or source path → `python -B tools/ai_context.py model <model> <part>`. Stop when sufficient.
- Edit → [modeling](references/modeling.md), first section. For geometry measurements only → [inspect](references/inspect.md).
- Compare → `python tools/model.py compare <model> <part> --a ref --b current --view front --brief`. Substitute requested revisions and view. For two existing images use `python tools/model.py pair A.png B.png output.png`. Inspect result and limits. [Review](references/review.md) for advanced options.
- Storage or version operation → [catalog](references/catalog.md). Drafts stay local. Only on request, run `python tools/model.py sync <model> <part>` for the selected unit. Check matching design crops, requested cameras and GLBs. Flag missing, mirrored or occluded views. Post evidence only when requested. [Publication](references/capture.md) only on explicit release. Adoption and owner acceptance remain manual.
