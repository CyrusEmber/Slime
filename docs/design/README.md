# Slime Survival · 设计总览

从荒野里一只普通的史莱姆开始，靠换形觅食，分出自己的身体养育后代。在人类主动讨伐下守住巢穴，夺取技术，创造自然界没有的史莱姆。

**最小的一次取舍**　自己还没长满，包里只剩一颗浆果。现在吃掉，还是带回巢给幼体？[生存主循环](main-loop.md)把这个选择延伸到族群与人类文明。

**从哪里开始**　[路线图](roadmap.md)列出已接入的玩法和待验事项。[阶段 3](phase3/validation.md)看返巢选择，[阶段 4](phase4/bg.md)看成年同伴与兔子怎样影响下一趟出门。

**美术方向**　[风格化半写实](art-direction.md)。史莱姆保留柔软轮廓和表情，自然环境白天明亮、夜晚清冷，人类聚落在日光下也显得阴暗。

**配乐方向**　[从独奏到合奏](bgm.md)。八阶段的生命成长贯穿[十首原声规划（讨论稿）](music/score.md#十首原声规划)，每首聚焦一次经历。保留 [3152 的 O、K、I 三版编曲](music/score.md#已选的-3152-编曲)，用 [D · 153256](music/score.md#远行主题与调式) 探索第一次离巢的感受。见[《远行》配器草案](music/score.md#远行的配器与试听)与[大提琴新旧音色对比](music.md#大提琴音色对比)。

[配乐制作准则](bgm.md#制作准则) · [编曲的主次](bgm.md#编曲的主次) · [后摇与配器](music/score.md#配器与展开) · [新旋律与复调](music/score.md#从四个音写出新旋律) · [世界与叙事的八条准则](music/story.md#世界与叙事的八条准则) · [音乐的遗传与进化](music/story.md#音乐的遗传与进化) · [制作工具与音源](music.md)

**原声专辑**　[《星火追风》18 · 火史莱姆正式 BGM](../../output/bgm/dawdreamer/fire-18/fire-18.mp3) · [乐谱与重建方法](music.md#专辑曲归档) · [水、石、火的主题设计与版本对照](music/element-themes.md)

**配乐参考**　想让同一句旋律从安宁转向紧张，查[音乐制作技法](music/techniques.md)。想给风、冰晶或史莱姆的回弹选声音，查[乐器音色与风格联想](music/instruments.md)。

## 按问题查阅

[火与受热](world/fire.md)解释什么会被火灼伤、什么会着火，以及着火的同伴怎样把火带回巢边。

| 设计问题 | 文档 |
|---|---|
| 为什么走过草丛就会起火？怎样提前留一条隔火带？ | [草木遇到水和火](world/pcg.md#草木遇到水和火) |
| 人类为何供奉一轮破碎的太阳？ | [残日余烬 · 人类信仰与圣骑士（讨论稿）](world/last-ember.md) |
| 怎样从一柄剑和几个动作看出骑士走过的岁月？ | [Hero1 · 灰烬朝圣者与双手大剑（讨论稿）](world/hero1.md) |
| 怎样设计角色、选择做法、复用制作成果？ | [角色制作卡](character-production.md) · [方法备查](character-methods.md) · [自动化生产线](character-pipeline.md) |
| 怎样让动作读得清、有重量，动捕交付前检查什么？ | [角色动画制作指南](animation.md) |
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
