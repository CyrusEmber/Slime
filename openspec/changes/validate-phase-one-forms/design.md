## 形态框架

玩家节点是形态、体积、货物和最近检查点的唯一所有者。每种形态有自己的身体实现，提供中心、线速度、支撑点、碰撞 RID、目标占据形状和载荷更新接口。水以 `SoftBody3D` 顶点取中心，沿用通用软体蠕动、挤压和蓄力弹跳。石以 `RigidBody3D` 球体取中心，用冲量和地面摩擦滚动、按下即跳，石质表面随身体转动。石形态不响应蠕动或挤压输入。

切换请求在物理步内检查目标占据空间。站地时对齐支撑点高度，空中保留质心位置。成功后交接线速度、体积和载荷，仅让当前身体参与模拟。相机保留玩家的朝向和跟随状态，从原形态的相机参数平滑过渡到目标参数。在已有原型之外新增 Phase 1 的玩家入口。

## 数据契约

`data/slime_forms/water.json`、`data/slime_forms/stone.json` 和 `data/slime_forms/rock.json` 独立存放。公共读取器在创建角色前验证必填字段、类型和合法范围。以米、秒、度和 SI 物理单位存储数值。报错包含形态 ID 与字段路径。编辑数据后重启本关即可重新加载。

| 字段 | 配置内容 |
|---|---|
| `id`、`body_type` | 形态标识和已有身体实现 `soft` 或 `rigid` |
| `body` | 初始半径、空载质量、物理材质、按身体类型区分的求解、浮力与阻尼参数 |
| `control` | 移动速度、加速、制动和转向，跳跃方式与力度，水的挤压和下潜参数 |
| `camera` | 距离、俯角、视野、跟随阻尼、切换插值时间 |
| `material` | 水的着色器资源、颜色与表面参数 |
| `visual` | 岩甲石的装甲与凝胶动画，或纯岩石的 `solid` 材质参数 |
| `food_kind` | 成长资源，需要区分形态 ID 与资源 ID 时声明 |

共享的 Godot Input Map 定义按键。形态数据定义动作响应，合法字段随 `body_type` 校验。关卡几何、破墙阈值、湖泊水位、检查点与资源分布来自关卡 JSON。背包容量和体积规则来自独立数据，由玩家状态应用。物理、相机、材质及操控各自读取自己的配置段。

## 并行接口

框架负责读取数据、创建当前形态、查询目标占据空间、提交切换和发出形态变更。身体实现接收各自的形态数据和当前体积，提供只读运动状态，接收汇总载荷，每次物理步内按共享动作计算自身响应。刚体提供接触对象、法线与撞击前速度，关卡据此决定破墙和产物。相机接收跟随中心和新相机配置。背包接收当前身体的中心、包络与运动状态，向玩家提交质量和占用体积。关卡和验收脚本可以使用静态碰撞体与最小模拟接口先行测试。

| 提供方 | 接口 |
|---|---|
| 水、石适配器 | `setup(profile, center, velocity, volume_ratio, water)` 在加入场景树前接收世界坐标、初始线速度和本关水配置。静态 `occupancy_shape(profile, volume_ratio) -> Shape3D` 用于提交前检查目标静止包络 |
| 水、石适配器 | `body_center() -> Vector3`、`body_velocity() -> Vector3`、`body_extent(direction) -> float`、`body_is_grounded() -> bool`、`body_rid() -> RID` 暴露当前身体状态。包络从质心计算，方向用世界坐标 |
| 水、石适配器 | `set_cargo_load(mass_kg, displaced_volume_m3)` 应用当前总载荷。水通过 `body_surface_points(previous)` 提供体内碰撞所需的两帧世界顶点 |
| 石适配器、身体适配器 | 石发出 `contacted(collider, normal, incoming_velocity)`，法线从接触面指向身体。水和石均发出 `landed(impact_speed_mps)` 供体积系统处理 |
| 相机 | `follow_form(body, camera_profile)` 接收可调用 `body_center()` 的目标和新配置，负责插值 |
| 玩家协调器 | `form_changed(form_id, body)` 在成功提交并启用新身体后发出。资源和关卡通过事件更新，状态仍由玩家保存 |

## 岩甲与软芯

角色以 [岩石史莱姆示意图](../../../ref/models/rock_slime/artwork/Stone%20Slime.png) 为美术目标。厚实岩板覆盖大部分球面，眉板和下颌之间留出脸窗，窄缝里露出较暗的蓝色凝胶。视觉节点以刚体质心为原点，静止时本地 `+Z` 朝向脸窗，`+Y` 向上。传入实际 `radius_m`，所有尺寸与点位以碰撞半径为单位，视觉外缘贴近球形包络。

| 提供方 | 接口 | 数据段 |
|---|---|---|
| 岩甲 | `stone_armor.gd::build(config: Dictionary, radius_m: float) -> Node3D`，返回局部原点的甲片根节点。`invalid_field(config: Dictionary) -> String` 在无效时返回相对字段路径 | `visual.armor` 拥有甲片布局、模型或程序生成参数、厚度与独立石材参数 |
| 软芯 | `stone_core.gd::setup(core: Dictionary, blink: Dictionary, impact: Dictionary, radius_m: float)`，生成凝胶和眼睛。`rebound(local_axis: Vector3, speed_mps: float)` 接收最强接触。`capture_state() -> Dictionary` 和 `restore_state(state: Dictionary)` 交接动画进度。静态 `invalid_field(core: Dictionary, blink: Dictionary, impact: Dictionary) -> String` 返回相对 `visual` 的无效路径 | `visual.core` 拥有内核、眼睛和凝胶材质，`visual.blink` 拥有间隔与开合时间，`visual.impact` 拥有触发速度、幅度、时间和冷却 |
| 石适配器与玩家协调器 | 分别挂接两个视觉节点、转交接触和尺寸交接。公共形态校验调用两段校验器，将形态 ID 和完整字段路径写入错误。原有 `material` 段提供石材参数，归入 `visual.armor.material`，水形态沿用自己的 `material` | 汇总 `data/slime_forms/stone.json`，各分支以本地数据独立验证 |

刚体在每个物理步按接触双方的法向相对速度选出最强接触，将该轴转到刚体本地坐标后交给软芯。同一击的回弹在提交 `landed` 之前排入队列。玩家因体积变化重建石体时，将旋转姿态和软芯的动画进度交接给新石体，再提交现有的体积和载荷。新的换形实例按配置初始化动画。软芯用时间曲线驱动有上限的局部凝胶形变和眨眼；岩甲、求解器、判定与货物读取不到动画数据。

第一轮记录与旧球面同角度的静止和滚动对比，观察甲片轮廓、脸窗和贴地；第二轮验收眨眼、轻触、撞墙、重落地和体积交接。并行分支完成后，先集成共同配置和视觉，再接入接触与重建交接，最后运行第三人称回看与完整测试。

## 纯岩石形态

`rock` 与 `stone` 共用石刚体适配器。`data/slime_forms/rock.json` 的 `control.jump_speed_mps = 0` 关闭主动跳跃。玩家按 F 依次切换水、岩甲石、纯岩石，再回到水。二种刚体使用相同的破墙、湖底、占据检查和石块成长规则。

`visual.solid.model` 指向 Blender 导出的 glTF 模型，模型包含 `StoneBody` 网格、眼窝、眼睛、苔团和花。局部 `+Z` 是正面，`+Y` 是顶部，一单位等于碰撞半径。`rock_surface.gd::build(config: Dictionary, radius_m: float) -> Surface` 实例化模型，读取 `StoneBody` 的顶点作支撑面对齐，并复制石材实例以应用配置。`rock_surface.gd::invalid_field(config: Dictionary) -> String` 报告相对 `visual.solid` 的配置路径。体积重建保留姿态并沿用纹理分布。

以[纯岩石三视图](../../../ref/models/rock_slime/artwork/PureStoneSlime.png)作参考。审阅固定正面、斜侧和背面机位，并回放固定坡面的真实滚动。正面岩体宽高比目标为 1.20–1.35，轮廓最低点以上 5% 处的宽度达到最大宽度的 65–85%，苔顶投影约占岩体轮廓的 8–25%。两眼有清楚的暗部与高光，斜侧与背面仍能辨认风化面与浅细矿脉。滚动由刚体带动所有表面特征，外观按当前朝向把最低点对齐球形刚体的支撑面。参数只分岩石表面与角色外形及附着装饰两组。本轮只采用参考图主角暖灰配色。

## 关卡

场景由脚本读取 JSON 构造。窄缝的实际净宽 0.40 m，平行壁段长 3.00 m，入口过渡也由静态碰撞几何表达。水的挤压控制在任意地面仅使用玩家输入、身体状态和地面接触。窄缝没有检测区、方向修正、专属力、碰撞例外或位移指令。

岩壁按撞击前朝墙的速度判断破坏，湖泊用本关水面参数和浮力配置。检查点和目标点由关卡负责。

水形态在湖泊范围内且质心低于水面时，Ctrl 施加均匀的向下力。松开后由浮力和水阻决定上浮。干地仍使用 Ctrl 挤压。关卡分别记录水到达湖面和石到达湖底，任意顺序均可。玩家到达终点时，界面列出尚未完成的目标。

## 背包和体积

体积倍率是生命值的权威数据。新形状按倍率的立方根调整静止尺寸。吞入、吐出与吃掉分别更新同一份物品数据，形态变化只更新表现与承重。水呈现体内货物，石隐藏货物。体积降低造成的过载保留已有物品，允许吐出至容量内。死亡掉落货物并恢复默认体积。

## 验证

纯物理窄缝已有水形态基线。各实现分支先独立验证，集成时再用发布入口复跑窄缝与完整关卡。另做配置加载验证，分别调整石的响应、相机、材质参数，重启后读回配置并确认用在实际对象上。自动检查输出通过时间、速度和体积等判据。最终流程使用独立的新玩家盲测。

## 技术风险

| 风险 | 缓解 |
|---|---|
| 软体控制不稳 | 保留现有冲量控制，不动 `slime_controller.gd` 核心 |
| 切换帧物理抖动 | 切换帧禁用相机更新与重力一帧 |
| 背包物品穿模 | 体内碰撞用简化体，不用精确网格 |
| 水形态无法挤过 40 cm × 3 m 通道 | 先用挤压输入和实体碰撞实测，记录身体宽度与通过时间 |
| 湖泊浮力不准 | 手动调浮力系数，不依赖自动密度推导 |
| 石形态入水卡死 | 湖底强制保留可滚出斜坡，验收时专测 |

## 完成标志

- [`../../../docs/archive/island-trials/forms-acceptance.md`](../../../docs/archive/island-trials/forms-acceptance.md) 全部通过
- 3 名测试员无提示盲测通过
- `python tests/run.py` 新增形态测试全绿
- `python tools/doc_drift.py` 输出 `none`
- 录屏：一次完整流程，无卡关，切换流畅
