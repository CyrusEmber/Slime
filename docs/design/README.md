# Slime Survival · 设计总览

找设计先选[核心问题](#六份核心设计)，改具体机制查[专题](#按问题查阅)。准备新增内容时先看[写作规则](#写作规则)。

读[《Slime 故事》](slime/stories.md)，从一盏跑去吃饭的灯、一次意外的翻滚或第一次出洞开始。

## 六份核心设计

| 想确认什么 | 从这里开始 |
|---|---|
| 玩家为什么一次次出发？ | [产品愿景](vision.md) |
| 史莱姆怎样活着、长大并传递能力？ | [生命原理与演化](slime/evolution.md) |
| 玩家如何亲手创造一种生命？ | [生命创造与 DNA 编辑器](slime/life-design.md) |
| 远处有什么值得冒险？ | [世界与冒险](world.md) |
| 谁在等我回家，谁能和我一起远行？ | [家园与文明](civilization.md) |
| Demo 验证什么，今天能玩到哪里？ | [路线图](roadmap.md) |

**调整游戏参数**　[配置资源与检查器](configuration.md)

## 美术与声音

**美术方向**　[风格化半写实](art-direction.md) · [溪畔昼夜](art-direction.md#主参考--溪畔昼夜) · [凝胶材质](art-direction.md#史莱姆材质) · [实机评审](art-direction.md#实机取舍与评审)

**战斗特效**　[原始史莱姆的受力与回弹（讨论稿）](visual-effects.md)

**镜头方向**　[三层镜头方案（讨论稿）](slime/camera.md) · [实现与回归](../modules/camera.md)

**音效方向**　[史莱姆的身体与接触表面](sound-effects.md)

**配乐方向**　[从独奏到合奏](bgm.md) · [叙事与动机](music/story.md) · [原声规划与编曲](music/score.md) · [音乐技法](music/techniques.md) · [乐器音色](music/instruments.md)

**原声与制作**　[游戏配乐流程](music/adaptive.md) · [水、石、火的主题对照](music/element-themes.md) · [音源、乐谱与重建](music.md) · [野外与返巢配乐分析](music/zelda.md)

**曲目**　[《跳过溪石》](music/water.md) · [《星火追风》](music/fire.md)（[第 18 版试听](../../output/bgm/dawdreamer/fire-18/fire-18.mp3)） · [《群星苏醒》](music/ensemble.md)

## 按问题查阅

### 游戏目标与成长

| 设计问题 | 文档 |
|---|---|
| 玩家在十分钟、两小时、二十小时后为何还想出门？ | [一局游戏的成长节奏](vision.md#成长节奏) |
| 两次走进磨坊村，玩家会改变进入时机和退路吗？ | [一栋住宅，两次来访](world/mill-village.md) |
| 史莱姆钻出地底时看见什么？换形后，眼前的世界怎样打开？ | [初见残日 · 地下开局与大陆探索](world/opening.md) |
| 人类为何供奉一轮破碎的太阳？ | [残日余烬 · 人类信仰与圣骑士（讨论稿）](world/last-ember.md) |

### 换形、背包与家园

[家园里的 Slime · 相处与玩耍](nursery.md)

| 设计问题 | 文档 |
|---|---|
| 玩家操控谁，为什么换形？ | [形态与切换规则](slime/README.md) · [操控与相机](slime/3c.md) · [移动](slime/movement.md) · [物理](slime/physics.md) |
| 身体怎样主动形变，求解器如何处理约束？ | [现行物理规则](slime/physics.md) · [FEM XPBD 实现](../modules/slime.md#body-geometry-pressure-and-contact) · [水形态早期对照方案](slime/xpbd.md) |
| 组织怎样发力，器官怎样带动身体？ | [凝胶组织与器官的形变](slime/evolution.md#凝胶组织与器官的形变) · [培养舱试点](slime/life-design.md#培养舱里的三种凝胶器官) |
| 原始史莱姆怎样吃下奇亚籽凝胶，第一次掌握储水和穿缝？ | [水史莱姆的第一次演化](slime/forms/water.md) |
| 玩家怎样从自己或同伴身上的油光发现着火风险？ | [火堆旁的晚餐与第一次演化发现](slime/campfire.md) |
| 吞入、消化、解析和分裂分别改变什么？ | [生命过程](slime/evolution.md#吞入消化解析同化与重构) · [生命核心与体积](slime/volume.md) · [族群分工](civilization.md#第一次分裂与同伴分工) |
| 怎么安排两只背包、转交货物和加工食物？ | [体内背包](inventory/void-inventory.md) · [转交](inventory/void-inventory.md#空间史莱姆的背包) · [体内加工](inventory/void-inventory.md#体内加工) |
| 怎样让同伴把火种和木材一起带回家？ | [空间史莱姆与相邻反应（讨论稿）](inventory/space-slime.md) |
| 怎样观察同伴采果与兔子争食？ | [兔子争食](world/creature-ai.md#兔子争食) · [试玩判据](roadmap.md#族群与食物竞争) |
| 不同物种怎样感知彼此，同伴和居民怎样选择动作？ | [生物 AI](world/creature-ai.md) · [同伴和居民的行为评分](world/behavior-trees.md) |

### 岛屿、植被与天气

| 设计问题 | 文档 |
|---|---|
| 哪些路能走？ | [地形门槛](world/gates.md) · [水形态](slime/forms/water.md) · [石质形态](slime/forms/stone.md) |
| 同一片海岸如何生成，又会留下哪些变化？ | [PCG 与环境交互](world/pcg.md) |
| 程序化道具和树冠怎样制作？ | [程序化模型](world/procedural-models.md) · [树冠渲染](world/canopy-rendering.md) |
| 橡树与松树从树下到远景应该保留哪些特征？ | [主岛植被美术设计（样树试验）](world/vegetation.md) |
| 从伐木场走到港口，怎样凭植被找到不同资源？ | [主岛五区植被与采集（讨论稿）](world/island-ecology.md) |
| 六个群系怎样选择地形、树木、动物和唯一魔物？ | [六区生物设计与并行分工](world/biome-roster.md) |
| 什么会着火？同伴怎样把火带回巢边？ | [火与受热](world/fire.md) |
| 为什么走过草丛就会起火？怎样提前留一条隔火带？ | [草木遇到水和火](world/pcg.md#草木遇到水和火) |
| 入夜后怎样沿溪岸找到回家的路？ | [昼夜循环与动态光影](art-direction.md#昼夜循环与动态光影) |
| 能否在下雨前看出天要变了，来得及找屋檐？ | [自动天气演变](world/weather.md#自动天气演变) |
| 怎样从草浪看出风向，从湿石和积雪看出刚才的天气？ | [岛屿天气与材质反应](world/weather.md) |
| 湖、海和溪流怎样回应史莱姆的动作？ | [水体模拟需求（讨论稿）](world/water.md) |

### 角色与动画

| 设计问题 | 文档 |
|---|---|
| 怎样从一柄剑和几个动作看出骑士走过的岁月？ | [Hero1 · 灰烬朝圣者与双手大剑（讨论稿）](world/hero1.md) |
| 怎样设计角色、选择做法、复用制作成果？ | [角色制作卡](character-production.md) · [方法备查](character-methods.md) · [自动化生产线](character-pipeline.md) · [盔甲精修](hero1-armor-finishing.md) |
| 怎样让动作读得清、有重量，动捕交付前检查什么？ | [角色动画制作指南](animation.md) |
| 怎样让动物自然转身、起步、停下和结伴？ | [生物制作指南](creature-production.md) |

### 加载、界面与验收

| 设计问题 | 文档 |
|---|---|
| 从启动到可操作要等哪些内容？哪些世界数据可以缓存或按需加载？ | [游戏底层加载设计](world/loading.md) · [实测](iterations/2026-12-25-loading.md) |
| 首版 33 项必做如何验收？11 项选做如何排序？ | [世界活动管理与统一五档调度](world/world-activity.md) |
| 帧率低时先查什么？怎样验证优化净收益和跨区表现？ | [游戏性能优化与验收流程](../performance/optimization.md) |
| 进入房屋后哪些室外物体可以剔除？门窗、楼梯和阴影如何处理？ | [室内遮挡与门窗可见性](world/indoor-visibility.md) |
| 新界面怎样支持中英文切换并检查漏翻？ | [多语言系统设计](localization.md) |
| 怎样区分原型、验收和设想？ | [当前可玩范围](roadmap.md#已接入的原型与待验事项) · [早期物理原型范围](../archive/island-trials/forms-scope.md) · [形态验收](../archive/island-trials/forms-acceptance.md) · [各轮记录](iterations/) · [点子库](../ideas/) |
| 如何核对实现和画面？ | [模块指南](../README.md#开发与验证) · [视觉契约](../contract.md) · [视觉轮次](../playbook.md#visual-rounds) |

## 写作规则

先按[文档归属](../README.md#文档归属)分清设计、规格、实现和记录。设计页按**被改变的规则**选位置。六份核心设计负责上层问题，能由专题独立回答的细节直接写在专题里。索引只指路。

| 要改的设计 | 正文写在哪 |
|---|---|
| 身体能力、器官与形态 | 生命过程归 `slime/evolution.md`，玩家如何编辑和复用归 `slime/life-design.md`。具体身体机制归 `slime/` 下的专题。跨形态比较归 `slime/README.md`，单一形态的独有机制归 `slime/forms/`。 |
| 物资与同伴 | 物品在体内如何存放和反应归 `inventory/`，身体如何因负载变化归 `slime/volume.md`。家园分工归 `civilization.md`，陪伴与玩耍归 `nursery.md`。 |
| 世界与居民 | 出门的理由、收获和风险归 `world.md`。地形、生态、聚落、天气与生物行为各归 `world/` 下对应专题。 |
| 画面、声音与交互 | 先查[美术与声音](#美术与声音)、[角色与动画](#角色与动画)、[加载与界面](#加载界面与验收)。新曲目归 `music/`。表现页说明怎样让玩家看见或听见变化，触发条件回链玩法页。 |

**同一规则，不同故事**　主题页用一句话说清核心规则，再列触发条件、例外和验证方法。[器官表](slime/life-design.md#a--在身体上生长器官)另列可编程的部分。[《Slime 故事》](slime/stories.md)把同类片段写在一篇里。相同情节只写一次，保留不同的选择、细节和结局。合篇时，把相关链接改到合并后的篇名。

**需要新页时**　优先在归属页加一节。能独立说明设计取舍、反复验证的专题再拆页，用稳定的英文小写主题名，单词以短横线连接。阶段号、版本号和日期留给记录。拆出后原节只留引导链接，按[新增和迁移](../README.md#新增和迁移)登记。已有明确验证范围的方案标明“讨论稿”和待验证问题。还没选定的玩法放进[点子库](../ideas/README.md)，在相关专题留链接。

[返回文档总览](../README.md)
