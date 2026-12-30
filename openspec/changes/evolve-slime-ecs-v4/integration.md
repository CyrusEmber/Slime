# 2.0 分族验证

范围以本轮实际执行路径为准。行为测试通过只表示对应场景成立，迁移与性能结论另列。这里的测试名可传给 `./verify.ps1`。独立测试的耗时包含引擎启动与生成世界，不能视作逐帧成本。

## 游戏逻辑和提交

| 路径 | 数据与提交所有者 | 删除或保留的工作 | 覆盖和限制 |
| --- | --- | --- | --- |
| 草甸动物 | [step_group](../../../scripts/ai/meadow_animal.gd) 和单只动物 | 原生落点实验可跳过脚本遍历与命中字典，默认仍走脚本，保留逐只紧急判定和占位更新 | [真实小群与同步回放](animal-measurements.md)，近距候选慢，已撤回。兔穴只有[补充期](burrow-measurements.md)能释放宿主 |
| 森林、湿地 | [森林](../../../scripts/biomes/forest/region.gd)每只读取当前坚果状态，[湿地](../../../scripts/biomes/wetland/region.gd)逐处取温度，角色可影响玩家 | 继续使用区域距离门控、打断及现有事件顺序 | biome_forest、biome_wetland、biome_entry。没有证据支持预先缓存整群资源或温度 |
| 湖区 | [区域](../../../scripts/biomes/lake/region.gd)管成员与物理提交，[个体](../../../scripts/biomes/lake/actor.gd)管动作和乘客 | 按群选食物，接触改读快照，保留个体受惊、事件与模型 | [回调与整帧](family-measurements.md#湖区整帧与预算)覆盖六尾鱼的混合区域。没有离树模拟 |
| 同伴、居民、守卫 | 各自持有跟随、岗位与接触，居民共享世界姿态池 | 沿用原有 AI、接触和工作顺序 | companion_outing、settlement_life、guard_contact 检查离返、岗位和首击。[居民回调](worker-measurements.md)仅省去稳定时的身体与姿态提交 |
| 生产、作物、树木 | 区域任务持有离线进度，作物持有到期队列，草甸树木用[区域查询](../../../scripts/biomes/meadow/runtime.gd)写 regrow 和 tree_shake | 继续复用休眠查询、唤醒索引和树木处理，不另建到期表 | region_jobs、activity_journey、growth_dispatch、biome_meadow 检查重新进入、结算和重复产出 |
| 地下敌人和龙 | 遭遇所有者负责伤害和取消，龙保留飞行轨迹与表现 | 保留实时攻击和专用运动 | depths_encounters 验证重复物理步保护和行动中换形打断，mainland_dragon 检查航线净空和表现。详见下方逐族复核 |
| 拾取、水面、天气 | 空间索引维护位置，物理回调提交拾取与浮力，天气表面管理暴露与积累 | 沿用 [physics_batch](../../../scripts/activity/physics_batch.gd)、[浮力探测](../../../scripts/environment/crest_floating.gd) 与 [天气批次](../../../scripts/environment/weather_surfaces.gd) | dense_activity、activity_services、floater_batch、floater_sleep、weather_timeline、weather_wind。天气材质另有[已有失败](../introduce-native-ecs/verification.md) |
| 雪地、火山 | 主世界地形提供剖面，区域所有者按种子和通道冲突决定是否挂载 | 不改地形规则，不将普通山坡标成雪地 | [highland_entry](../../../tests/test_highland_entry.gd) 的 2485 和 76 覆盖缺失、过期、禁放、重叠、预览及火山采集存档。隔离剖面由测试提供，实际主地图进出仍待验证 |

## 恢复与资源分配

- [原生存储](../../../tests/test_native_ecs.gd)无视图角色在第 13 次抽样后保存，恢复后 64 个随机值逐个一致。旧句柄失效，瞬态列恢复布局与默认值。引用缺失、重复键、版本不兼容时原存储不变。此试验不改变兔子存档规则。
- [生产](../../../tests/test_region_jobs.gd)覆盖卸载期间保存、重建与只结算一次。[旅程](../../../tests/test_activity_journey.gd)与[生存存档](../../../tests/test_survival_journal.gd)覆盖跨世界恢复、旧资源缺省、旧版槽位与货物键冲突。
- [批次对照](evidence/review-world.json)使用 4,096 个装饰与 128 个可交互蘑菇，预热一对后交替五对。两侧均为 4 个装饰批次、901 个节点、7 次绘制，释放后对象净增为零。给 128 个蘑菇绑定后对象中位数 1,033 → 1,161，分配中位数 4,086,860 → 4,351,200 字节，建立耗时 4,023 → 4,563 µs。交互绑定有成本，继续按需创建。
- [原生测试](evidence/review-native.json)覆盖一千、一万、十万行、三种块容量、迁移及一万行存读档。[稀疏测试](evidence/review-sparse.json)中，1,024 行分 32 种布局，容量从 64 提到 1,024 会使列分配从 65,536 增至 1,048,576 字节。保持当前容量策略。微基准不用于预测 NPC 帧率。

## 回归结果

上一轮以下 44 项不同的 Godot 用例通过，重复运行不重复计数。首批启用原生落点。改为默认关闭后，补测默认移动、地面运动、捕猎、野生动物、共享感知和物理批次。meadow_motion 在默认、显式启用、显式启用但关闭原生模拟三种配置都通过。原生对照时设置 `SLIME_REQUIRE_ACTIVITY_NATIVE=1`。

```powershell
./verify.ps1 meadow_motion native_ecs activity_runtime actor_lod ground_motion wildlife meadow_animals wildlife_encounters meadow_hunt foraging action_motion depths_encounters activity_services activity_sharing activity_backends dense_activity growth_dispatch region_jobs activity_journey survival_journal
./verify.ps1 biome_lake biome_forest biome_wetland biome_meadow biome_snow biome_volcano highland_entry biome_entry companion_outing settlement_life guard_contact mainland_dragon floater_batch floater_sleep world_object activity_stream weather_timeline weather_wind
./verify.ps1 world_object resident_poses world_activity background_simulation water_surface biome_lake
./verify.ps1 meadow_motion ground_motion meadow_hunt wildlife shared_perception physics_batch
```

- [world_object](../../../tests/test_world_object.gd) 实际挂载 4,096 个装饰实例，要求只新增一个批次节点、实体数不变、无调度项，卸载后无法再查旧绑定。[居民姿态](../../../tests/test_resident_poses.gd)检查抢占、归还、再绑定、睡眠和池清空。[流送](../../../tests/test_activity_stream.gd)检查多次跨区后的残留与释放。
- `./verify.ps1 weather_surfaces` 另行失败。[第 196 行](../../../tests/test_weather_surfaces.gd#L196)缺失清单包含 Campfire、FirstFire、Valley/Biomes 的 Wood 与 Crown。[第 291 行](../../../tests/test_weather_surfaces.gd#L291)的生存覆盖还报告 Campfire。1.0 已记录 Campfire，本轮未改材质与门槛，其他路径的引入时间未知。
- `./verify.ps1` 在进入整套 Godot 前因 Python 失败退出。本地化、资源、文档和两个生成场景一致性检查通过。224 项 Python 测试报告 26 次失败、1 个错误、4 个跳过，涉及 [模型评审](../../../tests/test_model_review.py#L185)与[证据](../../../tests/test_model_evidence.py#L168)，与[旧记录](../introduce-native-ecs/verification.md)的数量和模块一致。未豁免断言，未修改模型证据。G2 保持开放。

## 居民和攻击时序复测

本轮两个定向批次共 13 个不同用例通过。首次为 3/3，补充蜘蛛命中时点断言后为 11/11，depths_encounters 在两批中重复执行。此前的天气材质及 Python 模型验证失败未在本轮修复，不能据此关闭 G2。

```powershell
./verify.ps1 meadow_hunt settlement_life depths_encounters
./verify.ps1 actor_lod action_motion resident_poses activity_runtime foraging meadow_animals guard_contact outpost depths_encounters water_combat poi_regions
```

| 场景 | 关键断言 |
| --- | --- |
| 觅食兔 | [三路对照](burrow-measurements.md)在洞口保护期内不抢食，探头时感知已恢复，玩家留在近处会受惊，提前离开可以觅食 |
| 居民 | [日程与提交](worker-measurements.md)覆盖床位姿态恢复、外部位移、即时调查、攻击报告、回岗。poi_regions 另测快递员让路后恢复工作并保持实体碰撞 |
| 地下遭遇 | 改前在蜘蛛蓄力途中重复调用更新，测试以非零退出。改后时钟、蓄力和决策数保持一致。行为树 updated 回调中换形取消原攻击，后续守卫不再使用旧位置。再次接近时达到 0.24 秒才命中，45 步内一次伤害，冷却为 1.4 秒 |

## 区域重建与回归修复

此前的天气和模型失败已在本轮复测。首次修复后，按下列命令运行正式验证器，9/9 通过。单测和全套按各自启动时的工作区记录，不把修复后单测改写成原来全套的结果。

```powershell
./verify.ps1 weather_surfaces biome_entry highland_entry biome_lake biome_wetland biome_forest biome_meadow bridge_camera presets
```

| 入口 | 问题与验证 |
| --- | --- |
| [区域生成](../../../scripts/pcg/valley_biomes.gd)及[草甸重建](../../../scripts/biomes/meadow/runtime.gd) | 装载后按区域绑定。草甸重建时旧视图失效，原生实体、剩余生长时间和树冠共享材质保持。[两种子用例](../../../tests/test_biome_entry.gd)同时核对当前积累值 |
| [天气](../../../scripts/environment/weather_surfaces.gd) | 在固定批次中发布共享材质参数。初版逐网格实例参数在 4K 触发渲染实例缓冲不足，已移除。[固定表面着色器](../../../assets/shaders/environment/biome_solid.gdshaderinc)不使用实例槽。保留植被双面背光、顶点颜色空间和原树冠顶点摆动。固定位置取当前遮蔽，移动后无逐个体的历史积雪 |
| [覆盖检查](../../../tests/test_weather_surfaces.gd) | 正式世界仍遍历所有网格并注入漏接物。火塘、柴火受检，体积火焰需匹配具体程序和空气层登记。测试冷启动、手动重置、晚加入、遮挡、恢复和相同材质复用 |
| [相机](../../../tests/test_bridge_camera.gd) | 2485 实测 31 个世界碰撞体漏设相机阻挡层，包括湿地树与河狸堆、森林树与动物和龟背。创建与支撑恢复都用 SOLID_WORLD，打断后龟背层为零。[龟背争用](../../../tests/test_biome_lake.gd)补查承载状态 |
| [预设](../../../data/presets/tunable_slime.json) | 通过已有 variant 形式声明 StringName，音效仍走 Action 总线。保留[严格类型检查](../../../tests/test_presets.gd) |
| [模型证据](../../../tests/test_model_evidence.py)和[评审](../../../tests/test_model_review.py) | 注册缓存按 ID 寻址。核对固定设计、部件、视图、主图摘要与注册缓存，保留旧版直接引用失效测试。迁移的手臂裁剪对照试装 V3，独立拍摄继续核对完整画幅 |

临时看板 weather · biome-surfaces 使用 2485、4K、湿度 0.8，火塘、湖岸与森林各 16 帧，前后均为 3 秒。camera · biome-orbit 使用 640×360、60 Hz 和相同的绕树输入。两版第 64 步玩家中心均为 (-217.9815, 2.1023, 236.7373)，修复前树干挡住角色，修复后镜头向内收回。看板识别两版，已检查配对画面和视频定位。此处没有作用户验收决定。

## 全套验证与剩余问题

- `./verify.ps1` 依次通过本地化、资源、文档、两张生成场景与 Python，224 项中通过 220 项、跳过 4 项。Godot 启动 107 次，2,870.44 秒，205/210，命令返回 1。这轮运行中有修复落地，不能当成冻结工作区的一次全绿。最终 `./verify.ps1 -Quick` 再次通过。
- 全量首遍五项失败为 presets、bridge_camera、abbey、kingdom_depths、settlement_routes。前两项及相关路径随后通过九项定向复测。其余三项在[旧脚本对照](../introduce-native-ecs/verification.md)也失败，保留原时限和转镜门槛。
- 并行修复已用 `./verify.ps1 mainland_editor house_parts hero1_sunset` 复测，3/3。编辑器检查同一地形的新修订，房屋清单双向核对室内床位，挥剑输入补齐物理键码。改动只触及对应测试，正式全量执行到这三项时也通过。
- [修道院返程](../../../tests/test_abbey.gd#L21)和[地下市场](../../../tests/test_kingdom_depths.gd#L83)仍在坡上前进，到 1,100 步还差约 2.49、3.58 米。未改步行速度，未在步行测试中代按奔跑。[聚落路线](../../../tests/test_settlement_routes.gd#L119)在多处室内转镜超过单步 0.3 米或 5°。独立复现的一段最大 0.592 米、19.84°。这三项继续阻塞全绿验收。
- 动态泥浆测试首次挂上及清洗后再次挂上均先失败。改为[构造完成后绑定](../../../scripts/biomes/wetland/region.gd)，11 个零件共享材质。临时看板 weather · wetland-coat 前后均为 4K、32 帧、2 秒。用同一个角色姿态直接调用附着接口，触发命中和冲洗的行为由 biome_wetland 另测。
- 最后两批分别为 `./verify.ps1 highland_entry biome_entry weather_surfaces biome_wetland` 和设置 `SLIME_REQUIRE_ACTIVITY_NATIVE=1` 后运行 `./verify.ps1 meadow_motion meadow_animals shared_perception meadow_hunt`，各 4/4。当时高地测试中的可走路线来自隔离输入，实际 2485 和 76 主世界均返回 no_matching_profile。后续结果见 [E3](#e3-主世界高地)。

生产与 AI 的七段回调、个体状态对照和近邻压力测试见[分族计时](family-measurements.md)。

## 对象族的覆盖边界

| 对象族 | 统一访问 | 已有批次或本轮删除的重复工作 | 无节点模拟 |
| --- | --- | --- | --- |
| 草甸 | 生成树木保留原生身份，动物沿用当步成员与逻辑标识 | 共享观察者、同伴近邻、树木生长与摇摆。候选分级未替换 | 觅食兔补充期，其余动物保留宿主 |
| 森林与湿地 | 区域用 WorldObject 挂载树木、角色与遭遇 | 森林保留逐只目标判断，湿地保留现有区域步进并只给冷热消费者取温度 | 远处打断和隐藏仍有节点 |
| 湖区 | 通过 WorldObject 挂载树木与模型，Actor 持有行为状态 | 按鱼群选择食物，移除龟背深拷贝。支撑和冲量仍按行动顺序处理 | 未验证脱离模型的持续运行 |
| 同伴与居民 | 家园与聚落保留原有人员关系和岗位 | 同伴共享本步观察者和视图，居民省去稳定时的重复提交 | 持续运行仍需宿主 |
| 生产与守卫 | 使用生产站点键、哨站身份和本地人员表 | 三处同时生产有收益。守卫保留原时序和首击判定 | 生产可卸载后恢复，守卫未脱离宿主 |
| 地下与龙 | 继续由关卡与专用飞行控制器管理 | 地下去重同一步重入，不提前结算伤害，龙按原轨迹飞行 | 未验证离树 |

[测量明细](family-measurements.md)覆盖现有入口。没有将身份登记、整个区域的一次回调或隐藏模型计作 ECS 加速。

## 湖区锦鲤

[逐步对照](../../../tests/test_biome_lake.gd)在 2485、76 两个种子各检查 900 步，比较每个成员的精确位置、动作、时钟、动作时间、朝向、相位、事件及区域事件顺序。覆盖多个威胁、零号目标、受惊冷却、进食、跃起、单体打断、另一湖区卸载后行交换、区域重新挂载、重建和释放。另测等距食物与过期、无写权限、错误成员顺序、无效输入和其他区域不推进。[区域入口](../../../tests/test_biome_entry.gd)核对游玩与世界共用存储、预览无新增实体及整岛释放。

定向验证通过 native_ecs、biome_lake、biome_entry。另用 --headless --fixed-fps 60 --script res://tests/test_biome_lake.gd -- --lake-play 通过搭乘、释放、水母打断和卸载，搭乘与释放各一次。[成对计时](family-measurements.md#湖区提交与完整回调)只支持启用锦鲤路径。整帧未证实提速，G2 全套回归仍独立保留。

## 逐族复核和保留路径

[正式构建的定向结果](evidence/query-policy-tests.txt)为 19/19。另一次覆盖 growth_dispatch 和 survival_journal 的定向运行通过 8/8，若干用例重合。与[前期七个入口](family-measurements.md#七个物理入口)和[覆盖边界](#对象族的覆盖边界)一同阅读。以下不将保持原实现的族标为已迁入 Chunk。

| 族与回归 | 本步数据流与结论 |
| --- | --- |
| 草甸 · meadow_motion、meadow_animals、meadow_hunt、actor_lod | 原生成员查询保留近邻和单跳警报。距离与紧急性在原行动点确认，先行者立即发布新占位。放弃[近距候选](animal-measurements.md#草甸按组近距复核)，移除实验方法。作物继续按原队列，树木注册时只编译一次区域查询 |
| 森林、湿地 · biome_forest、biome_wetland、biome_entry | 区域持有对象和范围，每只在行动点读取当前食物、占用及冷热，保留远距打断和接触。上一只可改动下一只的输入，不提前冻结全群目标。沿用[湿地回放与完整计时](family-measurements.md) |
| 湖区 · biome_lake、native_ecs、biome_entry | 鱼群保留一份运动列和区域句柄，整群校验后按区间推进，脚本仅交付逻辑结果和表现。龟背、天鹅、水母仍走实时物理或事件。保留无原生行的预览和建群失败回退，移除暂停重复提交。见[湖区对照](family-measurements.md#湖区提交与完整回调) |
| 同伴、居民 · companion_outing、settlement_life | 同伴共享视图，感知后再行动，交接和物品归属仍由家园处理。居民沿用[稳定姿态复用](worker-measurements.md)，不冻结受击、换岗和返回刷新 |
| 生产、守卫 · region_jobs、guard_contact | 站点单独持有进度，返回后不重算已推进时段。守卫的距离可共享，接触与动画命中须读取行动时的当前身体。沿用[生产计量](family-measurements.md#生产与作物) |
| 地下敌人和龙 · depths_encounters、mainland_dragon | [攻击窗口](../../../tests/test_depths_encounters.gd)对六个生成成员各自覆盖普通 0.48 秒、优势 0.24 秒、最后一步换形取消、首次命中、0.04 / 0.08 伤害和 1.4 秒共享冷却。计时断言直接调用实际 hunt，测试接收器隔离伤害，另有真实蜘蛛接触与换形。龙独立验证航线、隐藏后恢复、休息和唤醒。本项覆盖现有地下敌人和龙 |
| 高地 · highland_entry、biome_entry | 2485、76 主世界发布两类剖面，严格入口、预览、实走和火山采集存档见 [E3](#e3-主世界高地)。旧存档不兼容，不做迁移 |

复核期间发现的角色退出信号问题已有[永久回归](../../../tests/test_activity_runtime.gd)。原生处理器的行与列指针只保留在调用内。已经删除的草甸候选保存在证据中，正式引擎未注册该方法。锦鲤的动作快照用于表现和唤醒，速度、冷却和逃逸方向没有逐步写回。性能验收另见[出生点与路线](family-measurements.md#查询策略定稿后的路线)。

最后补查了重复登记和带有其他实体的视图。世界的调度查询不可用时不发布服务，已有鱼群不重新分配，视图冲突时不覆盖绑定。此项只改装载路径，在 4K 录制后追加。activity_runtime、biome_lake、biome_entry 复测 3/3，见[末次运行](evidence/query-policy-tests.txt)。

## E3 主世界高地

两区沿大陆中轴分居两侧。下表为默认 Inspector 配置，坐标为世界 XZ，单位为米。原有中央通路与首都城台未改。初次实跑在跨过 Z = 1024 后触发旧岛屿越界重生，现已按生成的大陆延伸区范围放行。

| 地形种子 | 雪山中心 | 火山中心 | 雪地上行采样点 | 火山单程采样点 |
| --- | --- | --- | --- | --- |
| 2485 | (-448, 1112) | (48, 1112) | 51 | 19 |
| 76 | (-544, 1112) | (-48, 1112) | 51 | 20 |

定向运行使用项目 Godot、无窗口和固定 60 Hz。下列结果只覆盖功能。

- [highland_entry](../../../tests/test_highland_entry.gd) 通过。分别关闭雪地、火山后恢复原坡，复核四边拼接。隔离用例覆盖旧剖面、通道冲突、登记回滚、原世界重挂和换世界。biome_snow 与 biome_volcano 的独立行为测试通过。
- [biome_entry](../../../tests/test_biome_entry.gd) 加 `-- --require-highlands` 通过。两个种子都从主世界生成两区，检查预览、游玩和跨区往返时玩家与携带物身份。另以 2485 独立加载非游玩世界，检查两块地形存在，区域不推进，地形与区域均无碰撞体。
- [mainland_landmarks](../../../tests/test_mainland_landmarks.gd) 加 `-- --highlands` 和 `-- --highlands --shoal` 通过。对雪地上行、绕行、滑道和火山通路逐点检查真实地面，向上检查蝙蝠支撑。每区在山脚生成一次原始形态，用移动输入走入并返回，区域之间分开起步。未从出生点步行贯穿整个大陆。
- [survival_journal](../../../tests/test_survival_journal.gd) 通过。当前存档采集后重载，确认只记录一个本站点，不能再次采集，拒绝格式错误及外区键。
- 临时看板「地形 · 大陆雪山与火山」对应 `20261229-211101-大陆雪山与火山`。2485 同机位四组 3840×2160 截图，配套 4 秒镜头推进短片。已核对两版本、帧数和各四个跳转位置。玩家美术验收另计。

## 候选路径定向验证

用 `./engine/build.ps1 -Jobs 2` 增量重编正式引擎，设置 `SLIME_REQUIRE_ACTIVITY_STEPS=1`。以下均为行为验证。所有性能候选保持原有默认开关，旧读数的有效范围不变。没有运行预算、整帧采样或全量回归。

默认配置通过 21 项不同用例。每次只设置表中一个环境变量，使用 `./verify.ps1` 运行右栏用例，共通过 24 组开关与用例组合。相同用例在不同配置下会重复出现。另用 `--check-only` 检查 lake-frames、phase-live、family-cost、regional-live 和 regional-register 五个脚本的语法，未执行采样。

| 单独开启的候选 | 通过的定向用例 | 核对内容 |
| --- | --- | --- |
| `SLIME_ECS_ACTOR_CLOCKS=1` | meadow_motion、meadow_animals | 位移、决策与近身行动。actor_lod 内部另做 360 步同输入对照，检查未真实决策时不写入、权限拒绝和重挂 |
| `SLIME_ECS_ANIMAL_RANGES=1` | native_ecs、actor_lod、activity_runtime、world_object、biome_forest、biome_wetland、biome_lake、meadow_motion、meadow_animals、biome_entry | 首次隐藏、全远跳过、成员顺序、边界唤醒、湿地清洗、重挂、旧绑定释放及跨区视图 |
| `SLIME_ECS_LAKE_VIEWS=1` | biome_lake | 原生视图归属检查，逻辑正常推进，替换后旧节点不接收姿态 |
| `SLIME_ECS_LAKE_SENSOR` 分别取 `swan`、`pond_turtle`、`crystal_jellyfish` | biome_lake 各一次 | 同距顺序、多目标回退、乘客交接、电击中止与恢复 |
| `SLIME_ECS_ACTOR_PHASE=companion` | companion_outing | 随行、货物交接和返回 |
| `SLIME_ECS_ACTOR_PHASE=resident` | settlement_life、mill_neighbors | 聚落和农庄岗位、受击唤醒 |
| `SLIME_ECS_ACTOR_PHASE=guard` | guard_contact、settlement_life | 警戒、首次命中和恢复巡逻 |
| `SLIME_ECS_ORDERS=1` | region_jobs | 本地与移交、仅完成一次、存档和回交 |
| `SLIME_ECS_ACTOR_PHASE=depths` | depths_encounters | 六名敌人、打断和换形 |
| `SLIME_ECS_FLIGHT=1` | mainland_dragon | 航线、显隐、着陆、重挂、拒绝写入后的当步交接 |

默认路径另验 growth_dispatch 的作物更新、world_object 的静态批次空闲，以及 highland_entry、biome_volcano、survival_journal 的地貌、采集和存档行为。下列脚本可在不计时的情况下重复使用。

- [时钟](evidence/clock-pair.ps1.txt)复制到 `tools/with-temp.ps1` 提供的目录并改为 .ps1，用临时目录和 evidence 绝对路径作参数。分别传 `-CheckOnly` 和 `-CheckOnly -Native`。实际交付、姿态累计、原生时钟各通过登记和原序、反序回放，共九项。覆盖空组、2 只、7 只、56 只、远距和混合，不写历史数据。
- 将下列 .gd.txt 逐个复制到上述临时目录并改为 .gd。项目控制台引擎使用 `--headless --path . --fixed-fps 60 --script <临时脚本> -- --check`，要求退出码为零，无脚本错误并出现完成标记。湖区回调以 PASS_LAKE_CALLBACK=true 结束，另两项以 REG_DONE 结束。
  - [湖区回调](evidence/lake-callback.gd.txt)分别按默认和 `--views-only` 运行。四组各 240 步，逐步核对位置、动作、时钟、事件和视图变换，检查绑定保留及清理后的实体数。
  - [湖区登记及筛选](evidence/lake-distance.gd.txt)一次加 `--integration`，另三次不加该标志，分别设置上述单一物种。每次均有空组、天鹅 2、龟 2、水母 1、锦鲤 3 和混合 11，验证登记、退出、近远状态与交付结果。
  - [分区](evidence/regional-pair.gd.txt)对 2485 跑旧循环和 `--ranges-only` 两组，后者另加 `--seed-76` 复跑。两个种子湿地分别 29 和 27 个成员，四种均有样本。森林分别 4 个和 1 个成员，仅有野猪和棕熊。用 `--ranges-only --terrain-seed=77` 单独覆盖两只树精。用 `--terrain-seed=4 --empty-forest` 核对原循环与候选，湿地 27 个成员，森林 0 只，场景与两侧均未建立森林名册。省略空组标志时仍要求两区均有成员。
  - `--ranges-only --terrain-seed=5` 的森林有松鼠和野猪各一只，湿地 25 个成员。改为 `--terrain-seed=6` 后森林仅一只松鼠，湿地 29 个成员。按物种分别移动观察者，比较同一组成员的两条路径。[森林测试](../../../tests/test_biome_forest.gd)的独立调查覆盖四种动物从休眠到边界唤醒的顺序。它与主世界使用的占地条件不同，不能据此报告主世界成本。
- [订单和作物](../../../tests/test_region_jobs.gd)设 `SLIME_ECS_ORDERS=1`，使用同一控制台命令，将脚本换为 `res://tests/test_region_jobs.gd`，用户参数只传 `--check-cycles`。八种开工组合各四次，每次 180 步，32 次订单核对与 4 次作物整周期核对通过。验证成熟步、产量、交付和休眠清理，未验渲染耗时。
