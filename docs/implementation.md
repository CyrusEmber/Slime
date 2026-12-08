# Slime 实现说明

> 对应 DESIGN.md v0.3，M1–M3 已达成。本文只写**当前实际实现**，不写规划。
> 引擎 Godot 4.7.2 / Jolt Physics / Forward+，网格 2562 顶点（Blender Ico Sphere 细分 5）。

---

## 1. 文件职责

| 文件 | 职责 |
| --- | --- |
| `scenes/main.tscn` | 入口，仅实例化 test_room |
| `scenes/test_room.tscn` | 测试房间：地面、光照、跟随相机、Slime 实例、方块 |
| `scenes/slime.tscn` | 史莱姆预制：SoftBody3D + 交互节点 + 两个音源 |
| `scripts/slime_controller.gd` | 只表达"想怎么动"：移动、跳跃、落地音效 |
| `scripts/slime_interaction.gd` | 鼠标戳击的局部形变 |
| `scripts/camera_follow.gd` | 第三人称平滑跟随 |
| `assets/models/make_slime.py` | Blender 无头生成球体，导出 obj/glb |
| `assets/audio/make_audio.py` | Python 生成 squish/jump WAV |
| `tests/*.gd` | 无头验收脚本（SceneTree） |

物理参数（`slime.tscn`）：

```
simulation_precision = 5
total_mass           = 1.0
linear_stiffness     = 0.5
pressure_coefficient = 4.0     # 1.0 会塌成饼，静置高度仅 0.363
damping_coefficient  = 0.05
drag_coefficient     = 0.0
collision_layer/mask = 1
```

---

## 2. 冲量怎么给

### 2.1 结论：按速度目标给，不按力给

力驱动（`apply_central_force`）会被地面静摩擦锁死：5N 推不动 1kg 方块，6N 时穿透 8cm，8N 时 13.6cm。原因是软体顶点与地面接触点被摩擦钳制，持续力只换来形变和穿透。

改为**每物理帧把速度往目标速度拉，差值转成冲量**：

```gdscript
var target_vel := dir * target_speed          # target_speed = 2.2 m/s
var max_dv := accel * get_physics_process_delta_time()   # accel = 30 m/s²，单帧上限 0.5 m/s
var dv_x := clampf(target_vel.x - vel.x, -max_dv, max_dv)
var dv_z := clampf(target_vel.z - vel.z, -max_dv, max_dv)
apply_central_impulse(Vector3(dv_x, 0.0, dv_z) * total_mass)
```

要点：

- **冲量 = 质量 × 速度差**。`total_mass` 必须乘，否则质量参数改变后行为不一致。
- **限幅用 `accel * delta`**，不是 `accel` 本身。早期写成 `clampf(err, -accel, accel) * mass * delta`，等于把速度差当加速度再乘一次 dt，等效加速度只有 2 m/s²，巡航速度卡在 0.64 m/s。
- **只改水平分量**（`y = 0`），垂直方向交给重力与软体求解，避免悬空滑行。
- 期望速度来自 `Input.get_axis`：`x = move_left/right`，`z = move_forward/back`（W 得 -1，即 -Z 前进）。
- `vel` 由**顶点中心**逐帧差分得到，不用节点变换（见 3.1）。

实测：按住 2 秒位移 4.13m，巡航 2.11 m/s；推 1kg 方块 4.96m，峰值 3.03 m/s，不弹飞。

### 2.2 跳跃

```gdscript
if Input.is_action_just_pressed("jump") and _on_ground:
    apply_central_impulse(Vector3.UP * jump_impulse)   # jump_impulse = 4.0
    _jump_sound.play()
```

`4.0 N·s / 1kg = 4 m/s` 起跳速度，实测起跳高度 0.93m。落地压缩由软体自身形变完成，控制器不干预。

### 2.3 着地判定

从顶点中心向下打一条 0.65m 射线，命中即视为着地：

```gdscript
var query := PhysicsRayQueryParameters3D.create(
    c, c + Vector3.DOWN * 0.65, collision_mask
)
query.exclude = [get_physics_rid()]
_on_ground = not space.intersect_ray(query).is_empty()
```

`get_physics_rid()`（4.7）而非 `get_rid()`。软体形变时中心会上下浮动，射线长度留出行程余量。

### 2.4 局部戳击的冲量

鼠标左键 → 相机射线命中软体 → 对命中点 0.3m 半径内顶点逐个施加冲量，方向为射线方向（向内）：

```gdscript
var point_mass := _soft.total_mass / float(count)      # 1/2738 kg
var impulse := direction.normalized() * poke_speed * point_mass   # poke_speed = 2.0
for i in count:
    if _soft.get_point_transform(i).distance_to(hit_world) < poke_radius:
        _soft.apply_impulse(i, impulse)
```

**必须按顶点质量缩放**。早期直接给每个顶点 4 N·s，等效速度 4×2738 m/s，顶点被甩到 153m 外。缩放后凹陷 9.2cm，1.5 秒内回弹，最大离中心距离 0.686m。

### 2.5 落地音效的力度映射

```gdscript
if not _was_on_ground and _on_ground and _fall_speed > 1.0:
    _squish_sound.volume_db = linear_to_db(clampf(_fall_speed / 6.0, 0.25, 1.0))
    _squish_sound.play()
```

下落速度取离地期间的逐帧差分值，落地瞬间用它换算 0.25–1.0 的线性音量再转 dB。

---

## 3. 镜头怎么设

### 3.1 关键约束：不能读 `SoftBody3D.global_position`

软体的节点变换**恒为原点**，模拟只移动顶点。实测移动 240 帧后节点位置仍是 `(0,0,0)`，而顶点中心已到 `(11.3, -0.65, 0)`。任何"跟随节点"的写法都会拍到空场景。

因此控制器暴露顶点中心：

```gdscript
func body_center() -> Vector3:
    var n := point_count()
    var sum := Vector3.ZERO
    for i in n:
        sum += get_point_transform(i)
    return sum / n
```

`point_count()` 取 `mesh.surface_get_arrays(0)[ARRAY_VERTEX].size()`，因为 4.7 的 `SoftBody3D` 没有 `get_point_count()`。

### 3.2 跟随实现

```gdscript
@export var offset := Vector3(0, 3.2, 5.5)
@export var smooth := 8.0

func _physics_process(delta: float) -> void:
    var c: Vector3 = _target.body_center()
    var goal := c + offset
    global_position = global_position.lerp(goal, 1.0 - exp(-smooth * delta))
    look_at(c, Vector3.UP)
```

- **指数平滑**：`lerp(t)` 取 `1 - exp(-k·dt)`，与帧率无关；直接写 `lerp(goal, k·dt)` 在高帧率下会变慢。
- **每帧 `look_at` 顶点中心**，目标始终居中；`offset` 非零保证不会出现相机与目标重合导致 `look_at` 退化。
- 镜头在 `_physics_process` 更新，与软体模拟同一时间步，避免视觉抖动。
- 参数：高度 3.2m、后撤 5.5m（约 6.4m 距离），`smooth = 8`。

实测：移动与转向全程史莱姆在视野内（`is_position_in_frustum` 失败 0 帧），相机单帧最大位移 0.072m（4.3 m/s），跟随距离 5.8m。

### 3.3 未做

- 遮挡回避（镜头与史莱姆之间无物体，测试房间没有墙）。
- 鼠标控制视角（当前固定后上方视角）。

---

## 4. 其他实现细节

- **输入映射**由 `ProjectSettings` 写入 `project.godot`：`move_forward/back/left/right` = WASD 与方向键，`jump` = 空格。`InputEventKey.device` 必须为 `-1`；写成具体设备号会导致真实键盘完全不匹配。
- **材质**：`StandardMaterial3D`，`transparency = 1`，`albedo_color = (0.4, 0.85, 0.5, 0.8)`，`roughness = 0.15`，开启次表面散射 `strength = 0.6`。
- **音效**：`AudioStreamPlayer3D` 挂在软体节点下，`unit_size = 8.0`；WAV 由 `make_audio.py` 用正弦扫频 + 衰减包络生成，无外部素材。
- **地面摩擦** 0.3（`PhysicsMaterial`），高于此值方块推不动，低于此值史莱姆移动会打滑。

---

## 5. 验收与复现

```bat
cd /d E:\Slime
for %f in (test_movement test_camera test_poke test_push test_bounce test_box_interaction test_audio) do @("E:\Godot\Godot_v4.7.2-stable_mono_win64_console.exe" --headless --script res://tests/%f.gd)
```

| 测试 | 关键指标 |
| --- | --- |
| `test_movement` | 位移 >0.3m，巡航 1.5–4.0 m/s，起跳 >0.15m |
| `test_camera` | 脱框 0 帧，单帧位移 <0.3m，跟随距离 4–9m |
| `test_poke` | 凹陷 >2cm，回弹误差 <5cm，最大离心距 <2m |
| `test_push` | 方块位移 >0.1m，峰值 <3.5 m/s，不离地，穿透 <5cm |
| `test_bounce` | 12 次碰撞，前后均值漂移 <15%，穿透 <5cm |
| `test_box_interaction` | 砸击不弹飞，推行不弹飞，不穿透 |
| `test_audio` | 两个音频流加载，落地与跳跃均触发 |

全部当前通过。

---

## 6. 已知限制

- 体积保持偏弱：静置高度 0.66（直径 1.0），属 `SoftBody3D` 求解器固有问题，`pressure_coefficient` 只能缓解。
- 提高 `simulation_precision` 到 10 对穿透几乎无改善（0.136 → 0.139）。
- 跳跃是瞬时冲量，没有 DESIGN 第 4 节写的"蓄力"阶段。
- 软体之间不互撞，与自身也不自碰撞。
- 20×20 地面之外没有碰撞，滑出边缘会坠落。
