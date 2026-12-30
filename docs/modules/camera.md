---
owner_files:
  - data/SlimeCamera.tres
  - scripts/camera/slime_camera.gd
  - scripts/camera/camera_action.gd
  - scripts/camera/camera_vista.gd
  - scripts/camera/camera_follow.gd
  - scripts/camera/camera_obstruction.gd
  - scripts/camera/camera_shake.gd
---

# 相机跟随与避障

[三层镜头设计](../design/slime/camera.md)规定玩家控制权和构图。[SlimeCamera.tres](../../data/SlimeCamera.tres)维护共用参数，形态配置提供距离、仰角、视野和跟随速率。运行状态属于各自的相机实例。

| 修改目标 | 入口与边界 |
|---|---|
| 跟随、构图、最终位姿 | [camera_follow.gd](../../scripts/camera/camera_follow.gd) 在物理帧跟随 `body_center()`。弹簧过滤相对地面的身体形变，碰撞仍从真实中心开始。低角度越坡前向后采样三处，抬高受限后再收近。 |
| 遮挡 | [camera_obstruction.gd](../../scripts/camera/camera_obstruction.gd) 返回机位和焦点修正。只查询 [CameraBlocker](../design/slime/physics.md#相机碰撞层)，排除跟随对象的 RID。碰撞偏移不能改变操作方向。 |
| 扑击与冲击 | [camera_action.gd](../../scripts/camera/camera_action.gd) 在碰撞前缩短请求距离，避免贴墙时重复扣减。[camera_shake.gd](../../scripts/camera/camera_shake.gd) 只偏移镜头。 |
| 开场与接管 | [camera_vista.gd](../../scripts/camera/camera_vista.gd) 负责构图、节拍和环绕。大陆入口负责单次触发，音乐播放器提供时钟。 |

## 避障顺序

1. 用中心射线与半径 0.18 米的球扫检查实际视线。遇低门楣先尝试原距离下降低仰角。抬高的宽探针只做预判，直行视线畅通时不能单独触发收镜。
2. 居中露天转向最多预判 12 个物理帧，当前视线始终限制半径。收镜时从上一安全机位扫向目标，在门框边先试停留或小步滑动。没有安全中间点时优先保证可见。
3. 转角预算同时约束俯仰和水平旋转。仅在主体投影四周仍有 0.46 米余量时平滑朝向。狭缝、水中和室内构图各自处理。持续畅通后按 `recovery_delay`、`recovery_ramp` 和 `return_speed` 恢复，跨越轨道半径的传送重置弹簧。

## 回归

- When an orbit retracts, sweep from the previous safe eye until the turn ends. Camera-only stair ramps retain direct steering. Run `./verify.ps1 settlement_routes` for the shoulder view and `--headless --fixed-fps 60 --path . --script res://tests/test_settlement_routes.gd -- --play-camera` with the console engine for the centred play view. Both check 46 visits with the same visibility and continuity limits.

- 坡顶、门楣、竖向起伏与狭缝用 `./verify.ps1 phase_one_camera camera tunnel_camera tunnel_side mill_croft`。
- 桥面逐帧和隔帧转向、楼梯快速转身用 `./verify.ps1 bridge_camera`。
- 蓄力、震动和接管用 `./verify.ps1 camera_shake pounce`。
