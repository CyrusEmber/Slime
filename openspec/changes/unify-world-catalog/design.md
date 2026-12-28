# 世界定义与迁移

## 四个变更的交接顺序

1. 本变更负责定义、引用、迁移和只读查询。
2. [世界尺度](../unify-world-scale/design.md) 负责 4 × 4 km 预设、地貌、采样与实测坡度。
3. [空间规则](../world-spatial-rules/design.md) 负责宏观选址、间距和布局可行性。
4. [群系接口](../unify-biome-contracts/design.md) 负责环境匹配、过渡、内容放置和当前大陆集成。

## 唯一数据来源

在 data/ 下按类型组织 .tres，通过 Inspector 拖入类型化引用。蓝图不增加场景。每个字段只允许一个可编辑来源。

| 类型 | 负责数据 |
|---|---|
| SpeciesDef | 每种树、动物、怪物、玩家形态独立 ID、名称键、尺寸、层、行为与放置限制。变体拥有局部 ID、模型或配方引用、倍率和动作差异 |
| BiomeDef | 环境需求、区域宽度范围、地表覆盖、物种引用与各自分布权重。反向归属由查询生成 |
| PoiDef | 类型、配置、占地、预留地块、入口、允许群系、优先级和本地化键 |
| LandmarkDef | 地形级地标范围与影响区。capital 半径 580 m，corona_radius 引用现有计算。另登记 ember_sun、harbour_bay |
| WorldCatalog | data/world/catalog.tres 只存类型化引用。按类型和 ID 查询，物种跨类别唯一 |
| WorldDef | 当前大陆唯一的生成配置，定义范围、启用区域、地形、群系和规则集。沿用入口提供的世界与地形种子，不重复存储 |
| WorldPlan | 单次生成的实际范围、位置与实例 ID。生命值、警戒等动态状态归实例 |

## 迁移边界

逐类从 data/biomes/*/roster.json、meadow_animals.json、slime_forms 和代码导入。先对比旧加载结果，切换后旧消费者读适配视图，禁止双写。已有模型、配方和生成资产保持引用，生成尺寸从对应生成器计算。显式标记不适用字段，放置必需的尺寸缺失时报错。无变体可用基础定义。valley_wildlife.json 管分组，kingdom_world.json 管布局，均只引用 ID。现有 seed 和 valley.terrain_seed 保留独立语义。

当前挂载 lake、wetland、forest、meadow。snow 和 volcano 登记缺失的雪线、火山热源等条件。hedgehog、hen、tortoise、raccoon 从草地配方登记，不推定群系。命名键支持中英切换，显示文案独立于 ID。

聚落只有 village、city、walled_town。其他 POI 包括 chapel、cathedral、cave、mill、timber、pottery、mine、harbour、ruins。村庄基础占地约 17.9 × 14.3 m（容差 0.1 m），建议地块 27 × 24 m。完整城池基础占地 49 × 42.25 m，建议 70 × 64 m。启用 courtyard 时按生成器合并西侧扩展，建议 156 × 76 m。建议尺寸和实际布局分别读取。

## 验证边界

tools/check_world_catalog.py 纳入静态检查，只查文件存在性、旧 ID 和迁移残留，不解析 .tres。无窗口 Godot ResourceLoader 独立负责类型、ID、可解析引用和派生值。两者都接入验证入口，失败返回非零。

## 物种字段契约

| SpeciesDef 字段 | 来源与完整性 |
|---|---|
| id、kind、name_key、模型或生成配方引用 | 稳定唯一 ID，类别与资源子类一致，名称键中英可解析。Inspector 直接展示可加载的资源，隐藏共用表路径 |
| variants | 可空。SpeciesVariantDef 的 ID 在本物种内唯一。省略的字段继承基础值，显式覆盖按字段替换，禁止覆盖物种身份 |
| height_m、radius_m、layer | 参与放置时必须解析出有限正高度、有限正占地半径和有效放置层。非放置形态可标不适用 |
| clearance_m、placement | 可选非负额外净空与坡度、水深等限制。保持现有放置阈值 |
| actions、tags | 动作按行为依赖校验，标签可空 |

TreeDef 扩展树干、树冠、支撑和枝叶。AnimalDef 扩展模型、速度和步幅。梅花鹿蓝图直接引用烘焙模型，共享幼鹿、成年鹿的基础动作，按组编辑程序步态、吃草与受惊动作参数。模型制作参数保留在离线配方中。MonsterDef 扩展移动、攻击与战斗属性。FormDef 扩展形态参数和能力。子类只校验对应能力需要的字段。

视觉包围盒、碰撞形状、放置占地独立。规划只读蓝图显式尺寸、离线元数据或轻量确定性计算结果。每个字段选一个来源，禁止循环依赖、实例化完整场景或构建视觉网格。推导结果只读，变体解析后逐项检查。迁移报告记录字段、旧来源路径或符号、新权威来源、单位和未解决原因。缺失必需值或多个可写来源时阻止切换，禁止占位补值。

## 地形蓝图

data/terrain/ 下每个 TerrainDef 独立注册，持有 ID、名称键、生成器、基础覆盖或局部叠加模式，以及内嵌 TerrainProfile，每种地形只维护一份 .tres。剖面拥有尺寸范围、默认目标、起伏、粗糙度、频率、坡度和曲线。热源等专属输出由对应地貌定义。TerrainRegionDef 只描述空间范围和采样。WorldDef 引用蓝图并保存预设请求，WorldPlan 只读记录实测结果。
