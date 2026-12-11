## 1. 共享接口

- [x] 1.1 在 [设计](design.md) 固化配置字段、身体与相机接口、公共事件和载荷边界。第 2 至 6 组可以并行开工。
- [x] 1.2 实现公共数据读取器、校验与切换协调。负责玩家状态、空间检查、线速度交接和共享动作，写入 `scripts/slime_forms/player.gd`、`scripts/slime_forms/profile.gd` 与 `project.godot`。使用实际水石身体验证切换。

## 2. 水形态与纯物理窄缝

- [x] 2.1 用现有软体在 JSON 灰盒内跑通实体 40 cm × 3 m 窄缝。独立基线命令为 `python tests/run.py phase_one_slot`。
- [x] 2.2 接入水配置和身体接口，负责 `scripts/slime_forms/water.gd`、`data/slime_forms/water.json` 及现有软体控制器中的配置接点。用独立槽道测试初始体积的通行、退出恢复和实体占据范围。

## 3. 石刚体与石质材质

- [x] 3.1 接入石配置及身体接口。负责 `scripts/slime_forms/stone.gd`、`data/slime_forms/stone.json` 和 `assets/shaders/slime_stone.gdshader`。用平地夹具独立验证滚动、石纹随转、不响应挤压、即按即跳及接触报告。

## 4. 共用相机

- [x] 4.1 负责 `scripts/camera_follow.gd` 和独立相机测试，使用模拟目标与两份本地配置验证朝向、跟随中心、参数插值及旧调用兼容。形态 JSON 由水、石分支填写各自的相机段。

## 5. 场景门槛

- [x] 5.1 负责 `scripts/gen/phase_one.gd`、启动脚本、`data/phase_one.json` 与关卡测试。实测石停在缝外、水在缝内拒绝切石、撞墙破坏、水石浮沉差异和完整串行路线。

## 6. 背包和体积

- [x] 6.1 负责 `data/slime_resources.json` 和 `scripts/slime_forms/resources.gd`，复用现有货物运动。将库存、释放、进食、损伤和死亡掉落接入形态框架。
- [x] 6.2 接上两形态和关卡后，验证满载移动、可见性、切换保留、形体尺寸响应和检查点恢复。

## 7. 集成与验收

- [x] 7.1 合入 1.2、2.2、3.1、4.1、5.1 和 6.1 后，通过发布入口接线并完成 6.2。验证同场移动差异、配置应用、物理门槛以及资源闭环，同步 3C 与模块文档。完整 Godot 测试 29/29，`DOC_DRIFT none`。
- [x] 7.2 录制完整灰盒路线。脚本输入跑通四次换形、破墙、实体窄缝、湖底、湖面与终点。
- [ ] 7.3 记录三名新玩家的盲测。
- [x] 7.4 接入水形态的 Ctrl 下潜并移除湖泊目标的顺序限制。用 `phase_one_lake` 验证下潜约 3 秒触底并松键上浮，用 `phase_one_rock` 验证先到湖面、提前抵达终点时提示缺少湖底目标，再以纯岩石完成路线。

## 8. 岩甲与软芯表现

- [x] 8.1 固化 [岩甲与软芯接口](design.md#岩甲与软芯)，统一球面坐标、本地数据校验与接触接口。8.2 与 8.3 可以并行。
- [x] 8.2 岩甲分支负责 `scripts/slime_forms/stone_armor.gd`、岩甲生成逻辑及 `assets/shaders/slime_stone.gdshader`，提供 `visual.armor` 默认数据和独立检查，验证甲片轮廓、球形包络和脸窗。
- [x] 8.3 软芯分支负责 `scripts/slime_forms/stone_core.gd`、其专属材质及 `visual.core`、`visual.blink`、`visual.impact` 默认数据，独立验证眨眼、低速滤除、有界回弹、冷却和动画状态交接。
- [x] 8.4 集成负责 `stone.gd`、`player.gd`、`profile.gd` 和 `data/slime_forms/stone.json`。合入 8.2 与 8.3 后，接线并通过岩甲、动画、体积重建、移动物体撞击和既有路线的实际入口验证。
- [x] 8.5 对比同镜头画面与回放，复核静止、滚动、眨眼、撞墙、侧面受击与重落地。按回看结果调整岩板与凝胶，完整 Godot 测试 31/31，严格 OpenSpec 校验通过，`DOC_DRIFT none`。量测见[迭代记录](../../../docs/design/iterations/2026-12-11-phase-one-forms.md#岩甲与软芯)。

## 9. 纯岩石史莱姆

- [x] 9.1 固化 [纯岩石接口与视觉指标](design.md#纯岩石形态)。明确局部坐标、尺寸、材质路径和共用刚体接口。
- [x] 9.2 负责 Blender 模型、嵌入材质贴图、`rock_surface.gd` 与 `rock.json`。先与参考图对照 Blender 正、侧、背三视图，复核岩面、眼窝、平底和苔层后导出。
- [x] 9.3 负责形态读取、石刚体、关卡及货物接线。依 9.1 用实际关卡验证切换、无主动跳跃、坡面滚动、破墙、沉底和成长；接入 9.2 后检查视觉节点随转。
- [x] 9.4 记录 Blender 参考图对照、Godot 同机位截图和坡面回放。最终 Godot 测试 33/33，严格规格校验通过，`DOC_DRIFT none`。证据见[重做记录](../../../docs/design/iterations/2026-12-11-pure-rock-slime.md#blender-重做)。
