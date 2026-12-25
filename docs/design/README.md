# Slime Survival · 设计总览

从荒野里一只普通的史莱姆开始，靠换形觅食，分出自己的身体养育后代。在人类主动讨伐下守住巢穴，夺取技术，创造自然界没有的史莱姆。

**最小的一次取舍**　自己还没长满，包里只剩一颗浆果。现在吃掉，还是带回巢给幼体？[生存主循环](main-loop.md)把这个选择延伸到族群与人类文明。

**从哪里开始**　[路线图](roadmap.md)列出已接入的玩法和待验事项。[阶段 3](phase3/validation.md)看返巢选择，[阶段 4](phase4/bg.md)看成年同伴与兔子怎样影响下一趟出门。

**美术方向**　[风格化半写实](art-direction.md)。史莱姆保留柔软轮廓和表情，自然环境白天明亮、夜晚清冷，人类聚落在日光下也显得阴暗。

**战斗特效**　[原始史莱姆的受力与回弹（讨论稿）](visual-effects.md)用身体凹陷、高光移动和胶滴去向区分扑击、格挡、弹反与受击。

**音效方向**　[史莱姆的身体与接触表面](sound-effects.md)讲怎样从起跳、落地和撞击听出形态、材质与力度，以及怎样选用实录、生成音效和程序合成。

**配乐方向**　[从独奏到合奏](bgm.md)贯穿八个成长阶段。创作时查[叙事与动机](music/story.md)、[原声规划与编曲](music/score.md)、[音乐技法](music/techniques.md)和[乐器音色](music/instruments.md)。

**原声与制作**　[《星火追风》18](../../output/bgm/dawdreamer/fire-18/fire-18.mp3) · [水、石、火的主题对照](music/element-themes.md) · [音源、乐谱与重建](music.md)

## 按问题查阅

[家园里的 Slime · 相处与玩耍](nursery.md)讲幼体怎样邀请同伴、回应玩家，以及怎样安心地睡一觉。

| 设计问题 | 文档 |
|---|---|
| 从启动到可操作要等哪些内容？哪些世界数据可以缓存或按需加载？ | [游戏底层加载设计](world/loading.md) |
| 新界面怎样支持中英文切换并检查漏翻？ | [多语言系统设计](localization.md) |
| 什么会着火？同伴怎样把火带回巢边？ | [火与受热](world/fire.md) |
| 史莱姆钻出地底时看见什么？换形后，眼前的世界怎样打开？ | [初见残日 · 地下开局与大陆探索](world/opening.md) |
| 为什么走过草丛就会起火？怎样提前留一条隔火带？ | [草木遇到水和火](world/pcg.md#草木遇到水和火) |
| 人类为何供奉一轮破碎的太阳？ | [残日余烬 · 人类信仰与圣骑士（讨论稿）](world/last-ember.md) |
| 怎样从一柄剑和几个动作看出骑士走过的岁月？ | [Hero1 · 灰烬朝圣者与双手大剑（讨论稿）](world/hero1.md) |
| 怎样设计角色、选择做法、复用制作成果？ | [角色制作卡](character-production.md) · [方法备查](character-methods.md) · [自动化生产线](character-pipeline.md) |
| 怎样让动作读得清、有重量，动捕交付前检查什么？ | [角色动画制作指南](animation.md) |
| 怎样让动物自然转身、起步、停下和结伴？ | [生物制作指南](creature-production.md) |
| 怎样观察同伴采果与兔子争食？ | [B + G 岛屿试玩](phase4/bg.md) |
| 同伴和木寨居民每一步如何选择动作？ | [LimboAI 行为树设计](phase4/behavior-trees.md) |
| 这款游戏最值得保留什么，首发做到哪里？ | [产品愿景与设计原则](vision.md) |
| 玩家在十分钟、两小时、二十小时后为何还想出门？ | [一局游戏的成长节奏](progression.md) |
| 七个方向各有什么取舍，什么情况下改变顺序？ | [未来方向与建议试验](directions.md) · [原型路线图](roadmap.md) |
| 原始史莱姆怎样吃下奇亚籽凝胶，第一次掌握储水和穿缝？ | [水史莱姆的第一次演化](slime/forms/water.md) |
| 玩家怎样从自己或同伴身上的油光发现着火风险？ | [火堆旁的晚餐与第一次演化发现](slime/campfire.md) |
| 如何从其他生物身上发现新能力，亲自变形并培育同伴？ | [史莱姆如何活着、演化与培育（讨论稿）](slime/evolution.md) |
| 玩家操控谁，为什么换形？ | [形态与切换规则](slime/README.md) · [操控与相机](slime/3c.md) · [移动](slime/movement.md) · [物理](slime/physics.md) |
| 哪些路能走？ | [地形门槛](world/gates.md) · [水形态](slime/forms/water.md) · [石质形态](slime/forms/stone.md) |
| 同一片海岸如何生成，又会留下哪些变化？ | [PCG 与环境交互](world/pcg.md) |
| 橡树与松树从树下到远景应该保留哪些特征？ | [主岛植被美术设计（讨论稿）](world/vegetation.md) |
| 入夜后怎样沿溪岸找到回家的路？ | [昼夜循环与动态光影](art-direction.md#昼夜循环与动态光影) |
| 能否在下雨前看出天要变了，来得及找屋檐？ | [自动天气演变](world/weather.md#自动天气演变) |
| 怎样从草浪看出风向，从湿石和积雪看出刚才的天气？ | [岛屿天气与材质反应](world/weather.md) |
| 湖、海和溪流怎样回应史莱姆的动作？ | [水体模拟需求（讨论稿）](world/water.md) |
| 吞下、消化和分裂各改变什么？ | [体内背包](inventory/void-inventory.md) · [生命核心与体积](slime/volume.md) · [族群分工](main-loop.md#第一次分裂与同伴分工) |
| 怎样让同伴把火种和木材一起带回家？ | [空间史莱姆与相邻反应（讨论稿）](inventory/space-slime.md) |
| 怎样区分原型、验收和设想？ | [阶段 1 范围](phase1/scope.md) · [阶段 1 验收](phase1/acceptance.md) · [各轮记录](iterations/) · [点子库](../ideas/) |
| 如何核对实现和画面？ | [模块指南](../modules/) · [视觉契约](../contract.md) · [视觉轮次](../playbook.md#visual-rounds) |

## 写作规则

- 玩法和取舍写在主题页。跨形态比较集中在[形态总览](slime/README.md)，各形态只写独有机制。
- [点子库](../ideas/)收集未定想法。进入设计讨论的方案标明“讨论稿”或“备选”，注明要验证的问题。开发顺序和进度只在[路线图](roadmap.md)维护。
- 试玩判据放在对应阶段，结果引用[迭代记录](iterations/)或已有评审。实现接口、技术决策和规格归档见[维护约定](../playbook.md#maintaining-project-docs)。
