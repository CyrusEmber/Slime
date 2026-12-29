# Slime 文档

读设计从[六份核心设计](design/README.md#六份核心设计)开始。找代码查[模块对应表](ai/modules.md)。新增或修改文档先看下表。

## 文档归属

**同一条规则只在一处完整定义。** 先把要写的内容说成一个问题，找出以后答案变动时应该改的那一页。其他页面只写本页的结论、影响或例子，用相对链接指向原文的具体章节。

| 要回答的问题 | 唯一维护位置 |
|---|---|
| 希望玩家经历什么，机制为何这样设计？ | [设计文档](design/README.md#写作规则)按主题维护基础能力、玩法规则、设计取舍和验证问题。 |
| 同一种能力能带来哪些玩法和生活片段？ | [Slime 故事](design/slime/stories.md)按情境合篇，保留各个创意和完整故事。主题页链接到对应篇目。 |
| 哪些方案还在考虑，为什么暂缓？ | [点子库](ideas/README.md)记录备选方案、代价和重新考虑的条件。 |
| Demo 验证什么，哪些能玩，哪些还没验收？ | [路线图](design/roadmap.md)。只维护范围、状态和证据入口，具体规则回链专题。 |
| 这次改动如何分工，什么行为必须通过？ | [OpenSpec 变更](../openspec/changes/)记录本次差异、任务和场景。验收归档后，[正式规格](../openspec/specs/)维护已采纳的行为契约。 |
| 当前实现从哪里改，如何验证？ | 从[模块对应表](ai/modules.md)找到对应指南。数值和默认键位留在配置或实现，指南指向字段、接口和检查命令。 |
| 为什么长期采用这项技术方案？ | [技术决策](decisions/0000-template.md)记录背景、替代方案和后果。 |
| 这次实际测到了什么？ | 有对应评审就引用原记录，否则按[迭代模板](design/iterations/0000-template.md)记录版本、条件、观察和结论。性能专项按[性能索引](performance/README.md)归档。 |
| 所有任务都要遵守什么，某类操作怎么跑？ | [仓库规则](../AGENTS.md)只放通用约束和入口。开发流程见[手册](playbook.md)，专项操作见 [AI 指南](ai/)，视觉验收见[视觉契约](contract.md)。 |

### 新增和迁移

1. **先查后写。** 在上表对应的索引里查主题，再搜相关术语或旧称。有合适章节就修改原文。新问题能独立演进、现有页放不下时，再按主题建页，在最近的索引登记一次。
2. **变更状态时搬正文。** 点子进入正式讨论后，把内容移到相应设计页，标明待验证的部分。采纳后原地更新，旧位置只留必要的指路链接。功能进度只改路线图。OpenSpec 按[验收与归档流程](playbook.md#maintaining-project-docs)办理。
3. **合并时分清版本。** 先核对适用场景，把独有的例子、小故事、边界条件和验证依据并回归属页。无法兼容的取舍标明待决。旧方案完全被替代后再归档，保留历史测量当时的条件。
4. **最后查引用。** 搜旧路径、标题和章节锚点，修正现行入口。试问“下次修改这条规则，需要同步改几份正文？”如果答案超过一份，把重复定义换成链接。独立的测试断言与历史记录仍保留。

## 设计与制作

[玩法与世界](design/README.md#按问题查阅) · [美术与声音](design/README.md#美术与声音) · [角色与动画](design/README.md#角色与动画) · [加载、界面与验收](design/README.md#加载界面与验收)

## 开发与验证

先查[模块对应表](ai/modules.md)定位代码。运行和验收可查[开发手册](playbook.md)、[Windows 环境](ai/windows.md)、[画面对比](ai/visual.md)、[视觉契约](contract.md)和[音频指南](ai/audio.md)。

## 决策与迭代

- 设计归档保留[早期软体原型 v0.5](archive/soft-body-v0.5.md)的物理手感目标、求解器取舍，以及[岛屿七项试验](archive/island-experiments-2026-12-29.md)的旧排序和复测建议。技术决策包括[移动冲量](decisions/0001-velocity-impulse.md)、[从草地到沙洲](decisions/0002-meadow-to-islet.md)和[礁石泡沫采样](decisions/0003-reef-foam-transect.md)。
- 玩法试验包括[双形态灰盒](design/iterations/2026-12-11-phase-one-forms.md)、[纯岩石形态](design/iterations/2026-12-11-pure-rock-slime.md)、[第一只后代](design/iterations/2026-12-12-phase-three-colony.md)和[水形态练习](design/iterations/2026-12-12-water-attacks.md)。
- 场景检查包括[岛屿模型精度](design/iterations/2026-12-12-pcg-lod.md)、[采集物与道具](design/iterations/2026-12-13-prop-lod.md)和[旧河谷南门路面](design/iterations/2026-12-26-pcg-gate.md)。

新增记录时按[文档归属](#文档归属)选择对应模板。
