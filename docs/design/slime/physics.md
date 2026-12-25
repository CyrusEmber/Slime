# 物理特性

候选方案见[主动形变与独立 XPBD 求解器](xpbd.md)。下文仍记录当前玩法与物理规则。

## 身体与地形

水形态用软体形变挤过窄缝，依靠浮力回到水面。石质形态保持刚性，沉向湖底，靠速度撞开脆墙。[地形门槛](../world/gates.md)用相同场景比较两类身体。具体质量、密度和碰撞参数见[形态模块](../../modules/forms.md)。

软体的主动形变要能通过冲量实现，设计动作时保留碰撞和回弹过程，详见[软体约束](../../modules/slime.md)。两类身体共用[输入映射](3c.md)。

## 3D 物理层与查询掩码

物理体用 `collision_layer` 表示自己属于哪些层，查询用 `collision_mask` 选择要检测的层。物理体的接触掩码单独设置。射线或形状查询若要检测 `Area3D`，还需启用 `collide_with_areas`。渲染层和物理层独立，同一编号可以有不同用途。

[物理层常量](../../../scripts/physics_layers.gd)是代码的统一入口。Godot 编辑器从 1 开始编号，单层掩码为 `1 << (层号 - 1)`。层号 4 至 9、11、14 至 32 暂未分配。

| 层号 | 编辑器名称 | 代码常量 | 掩码值 | 用途 |
|---|---|---|---:|---|
| 1 | World | `WORLD` | 1 | 地形、结构和普通实体，供落地、通行、视线、声音与遮挡查询使用 |
| 2 | Pickup | `PICKUP` | 2 | 可拾取资源，落地时检测 World，收入背包后关闭碰撞 |
| 3 | Player | `PLAYER` | 4 | 生存玩法中各形态的玩家身体，供攻击和接触查询识别 |
| 10 | Target | `TARGET` | 512 | 居民、守卫、练习靶和临时冲洗目标的可命中区域 |
| 12 | ImpactSolid | `IMPACT_SOLID` | 2048 | 扑击对象内侧的实体碰撞体，供原始形态检测冲量接触 |
| 13 | CameraBlocker | `CAMERA_BLOCKER` | 4096 | 跟随相机的视线、扫掠与转向预判 |

`PhysicsLayers` 是用 `class_name` 注册的纯常量类。生成器直接写 `body.collision_layer = PhysicsLayers.SOLID_WORLD`，查询方直接写 `query.collision_mask = PhysicsLayers.CAMERA_BLOCKER`。重复使用的组合在同一文件里用按位或定义。项目不创建物理层管理节点，也不监听节点入树来改写碰撞层。

| 常量 | 组合与使用场景 |
|---|---|
| `WORLD_AND_PLAYER` | World 与 Player。守卫检测玩家及沿途遮挡。 |
| `WORLD_AND_TARGET` | World 与 Target。水弹或攻击射线先遇到墙时应被阻挡，先遇到目标区域时应命中目标。 |
| `SOLID_WORLD` | World 与 CameraBlocker。普通世界实体的层归属，用于关门和吐回海岸试验货球。 |
| `NONE`、`ALL` | 空掩码与全部 32 位。前者用于关闭对应的层归属或检测，后者给出合法掩码的上界。 |

新增层时同步更新常量、[项目层名](../../../project.godot)、本表和[分层测试](../../../tests/test_physics_layers.gd)。已有编号保持稳定。JSON 预设与形态配置保留引擎读取的整数，测试核对其含义。独立物理试验中的软体沿用 World，生存形态使用 Player。物理引擎的隔离试验借用两个不相交的位，互不接触。

首次运行或全局类缓存缺失时，`./verify.ps1` 通过 Godot 无窗口导入发现脚本类。验证用 `./verify.ps1 physics_layers bridge_camera phase_one_camera mill_croft tunnel_camera slime_cargo pounce water_combat outpost phase_one_resources`。

## 相机碰撞层

角色能否通过、跟随镜头是否收缩，由两项独立的物理层标记决定。世界实体使用第 1 层（World），阻挡相机的实体同时加入第 13 层（`CameraBlocker`，掩码 `1 << 12`）。跟随相机的视线射线、球形扫掠和转向预判只查第 13 层，排除跟随目标自身。换形和战斗对角色碰撞掩码的修改不影响镜头。

| 场景物体 | World | CameraBlocker |
|---|---|---|
| 地形、墙壁、桥面、桥墩、岗亭、关闭的门 | 是 | 是 |
| 开局长桥的横栏、栏杆立柱和灯柱、透明隧道顶 | 是 | 否 |
| 打开的门、已吞入的货球 | 否 | 否 |
| 吐回场景的货球 | 是 | 是 |

创建物理体的一方负责显式分配层。地形、建筑、桥面和场景箱体用 `PhysicsLayers.SOLID_WORLD`。网格自动生成碰撞体后，生成器立即设置生成的物理体。允许镜头穿过的长桥构件和透明隧道顶用 `PhysicsLayers.WORLD`。层属于整个物理体，因此同一区块的栏杆和承重结构必须分开生成碰撞体。[桥梁生成器](../../../scripts/pcg/valley_crossing.gd)将栏杆层作为参数传入，避免影响随后生成的岗亭。节点移出、重新入树或更换父节点均保留已分配的层和接触掩码。

入树后若逻辑会改写 `collision_layer`，切换状态时须同时维护两层。门和货球恢复实体碰撞时使用 `SOLID_WORLD`，关闭碰撞时清零。新增纯查询层不得加入玩家的物理接触掩码。回归见[桥上转向和分层检测](../../../tests/test_bridge_camera.gd)与[相机专用墙体](../../../tests/test_phase_one_camera.gd)。

## 摔落损伤

按[资源配置](../../../data/slime_resources.json)和[落地结算](../../../scripts/slime_forms/fall_damage.gd)，落地速度超过 8 m/s 的部分，每 1 m/s 扣 0.023 体积比。能否从受伤中恢复见[体积规则](volume.md)。普通形变、出水和水平撞墙没有额外扣血规则。

## 材质抗性（伤害类型）

**后续战斗设计。** 3B 仅验证水形态的两种攻击，3D 再观察人类来袭对生存的影响。主循环验证后，先在同一遭遇下比较水和石的受损与主动换形，再决定是否扩展伤害类型。下表表示预期受损程度，尚未实装。

| 伤害类型 | 水史莱姆 | 石质形态 |
|---|---|---|
| 钝击 | 免伤或极低 | 高 |
| 锐击 | 高 | 低 |
| 冲击波 | 低 | 高 |
| 高温 | 高 | 低 |
| 低温 | 低 | 高 |

[石体碎裂与重组](../../ideas/damage-and-death.md)另作候选，当前以体积损失表现受伤。
