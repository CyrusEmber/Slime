# Slime 文档

从[设计总览](design/README.md)了解玩法和取舍，查当前进度看[路线图](design/roadmap.md)。尚未定案的想法收在[点子库](ideas/README.md)。

## 设计与制作

| 想了解什么 | 从这里开始 |
|---|---|
| 一局怎么玩 | [生存循环](design/main-loop.md) · [成长节奏](design/progression.md) · [形态与切换](design/slime/README.md) · [家园](design/nursery.md) |
| 岛屿怎样生成 | [地形与交互](design/world/pcg.md) · [世界加载](design/world/loading.md) · [室内可见性](design/world/indoor-visibility.md) |
| 场景怎样制作 | [美术方向](design/art-direction.md) · [程序化模型](design/world/procedural-models.md) · [植被造型](design/world/vegetation.md) · [树冠渲染](design/world/canopy-rendering.md) |
| 角色怎样制作 | [角色制作卡](design/character-production.md) · [盔甲精修](design/hero1-armor-finishing.md) · [动画](design/animation.md) · [生物](design/creature-production.md) |
| 声音怎样制作 | [音效](design/sound-effects.md) · [配乐方向](design/bgm.md) · [原声规划](design/music/score.md) · [制作工具](design/music.md) |

## 开发与验证

先查[模块对应表](ai/modules.md)定位代码。运行和验收可查[开发手册](playbook.md)、[Windows 环境](ai/windows.md)、[画面对比](ai/visual.md)、[视觉契约](contract.md)和[音频指南](ai/audio.md)。

| 模块 | 接口、参数与检查方法 |
|---|---|
| 玩家与生存 | [软体](modules/slime.md) · [形态与关卡](modules/forms.md) · [背包与生存](modules/inventory.md) · [岛屿 AI](modules/island-ai.md) |
| 世界生成 | [场景入口](modules/scenes.md) · [岛屿环境](modules/islet-environment.md) · [程序化道具与植被](modules/procedural-props.md) |
| 画面与性能 | [渲染](modules/render-rig.md) · [材质](modules/materials.md) · [水体](modules/water.md) · [性能检测](performance/README.md) |

## 决策与迭代

- [早期设计](../DESIGN.md)记录 M1–M3 的背景。技术决策包括[移动冲量](decisions/0001-velocity-impulse.md)、[从草地到沙洲](decisions/0002-meadow-to-islet.md)和[礁石泡沫采样](decisions/0003-reef-foam-transect.md)。
- 玩法试验包括[双形态灰盒](design/iterations/2026-12-11-phase-one-forms.md)、[纯岩石形态](design/iterations/2026-12-11-pure-rock-slime.md)、[第一只后代](design/iterations/2026-12-12-phase-three-colony.md)和[水形态练习](design/iterations/2026-12-12-water-attacks.md)。
- 场景检查包括[岛屿模型精度](design/iterations/2026-12-12-pcg-lod.md)、[采集物与道具](design/iterations/2026-12-13-prop-lod.md)和[旧河谷南门路面](design/iterations/2026-12-26-pcg-gate.md)。

新增记录时，按[维护约定](playbook.md#maintaining-project-docs)选用[决策模板](decisions/0000-template.md)或[迭代模板](design/iterations/0000-template.md)。
