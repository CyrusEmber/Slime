# 配置资源与检查器

在 Godot 的「文件系统」面板双击资源，在「检查器」里调整字段，保存资源后重新运行。无需打开场景或选择实例。资源定义共享的初始规则，实例保留自己的位置、当前体积、背包和冷却时间。

## 现在可以直接编辑什么

| 想调整的内容 | 打开的资源 |
| --- | --- |
| 大陆地形与区域 | [mainland.tres](../../data/world/mainland.tres) 的 Hinterland 组可分别设置 Snow Rise M 和 Volcanic Rise M。默认抬升 18 米和 17 米，填 0 可单独关闭，重新生成后生效 |
| 物种集合与单个动物 | [catalog.tres](../../data/world/catalog.tres) 或 [梅花鹿](../../data/species/animals/sika_deer.tres) |
| 群系物种与环境 | [森林](../../data/biomes/forest/biome.tres)、[雪地](../../data/biomes/snow/biome.tres)、[火山](../../data/biomes/volcano/biome.tres) 等群系资源 |
| 形态定义、移动、镜头 | [形态总表](../../data/SlimeFormTable.tres)、[移动](../../data/SlimeMotion.tres)、[镜头](../../data/SlimeCamera.tres) |

## 按玩法查找参数

| 想调整的内容 | 资源 |
| --- | --- |
| 训练关出生点、地面、墙体、湖泊、窄缝、路线资源和训练规则 | [训练路线](../../data/world/training_course.tres) |
| 巢穴出生点、黏土、窑炉、食盆、换形台与配方 | [巢穴](../../data/gameplay/den.tres) |
| 身体刚度、初始体积、复活、成长上限、分裂、水形态演化 | [成长](../../data/gameplay/growth.tres) |
| 觅食、跟随、共鸣 | [同伴](../../data/gameplay/companions.tres) |
| 哨站、练习目标、水形态技能 | [战斗](../../data/gameplay/combat.tres) |
| 背包、携带容量、交互、跌落伤害 | [携带](../../data/gameplay/carry.tres) |
| 油果反应、油膜和燃烧 | [油液](../../data/oil_settings.tres) |
| 天气、光照、镜头预设 | [渲染](../../data/environment/render.tres) |
| 水体、沙滩、训练场、携带物 | [环境](../../data/environment/environment.tres) |
| 着色器与表面响应 | [材质](../../data/environment/materials.tres) |
| 物件形状和用料 | [通用物件](../../data/props/props.tres)、[海滩](../../data/props/beach_props.tres)、[树木](../../data/props/mainland_trees.tres)、[家具](../../data/props/furniture.tres) |
| 采集与建造 | [植物](../../data/tables/plants.tres)、[采收](../../data/tables/harvests.tres)、[栖息地](../../data/tables/habitats.tres)、[配方](../../data/tables/recipes.tres)、[建筑](../../data/tables/structures.tres) |

例如双击巢穴资源，展开「窑炉」，调整 Firing Seconds 后保存。训练关和巢穴分别保存各自的出生点。修改训练规则中的携带格数不会改变生存模式的背包容量。

旧阶段配置已经按上表拆分。开发阶段编号仅用于路线图和验收记录。生存表中的 Entries 可以展开单行编辑，物品引用仍使用稳定 ID。

## 如何决定资源粒度

- 按编辑任务归类。一起使用的参数在同一资源内分组。需要独立替换或被多处引用的定义才另存文件，例如物种。
- 固定字段使用明确类型、中文说明和适用的单位。位置用向量，颜色用颜色选择器，重复的配方用有类型的条目。可变键集合可以保留字典。
- 区域、动物步态与狩猎、群系环境在对应资源内展开。形态物理参数见 [水](../../data/slime_forms/water.tres)、[石](../../data/slime_forms/stone.tres)和[岩](../../data/slime_forms/rock.tres)。
- 物种运行参数以物种资源为准。旧版 meadow_animals.json 仍供烘焙工具使用。场景生成描述、网格、专用水体快照、存档与验收指标保留各自格式。
- 场景树保留实例。配置编辑无需附加节点、统一配置面板或 JSON 同步。算法常量和测试阈值留在原处。
