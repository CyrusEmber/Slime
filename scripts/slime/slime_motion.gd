extends Resource
## 软体共用倍率。生存模式的分体积参数可在下方展开，F3 只修改运行时副本。

const Volume := preload("res://scripts/slime/slime_volume_motion.gd")

@export_group("基础移动")
## 步行速度倍率，默认 1。
@export_range(0.5, 1.5, 0.01) var walk_speed: float = 1
## 跑步速度倍率，默认 1。
@export_range(0.5, 1.5, 0.01) var run_speed: float = 1
## 起步加速度倍率，默认 1。
@export_range(0.5, 2, 0.01) var start_response: float = 1
## 停步制动倍率，默认 1。
@export_range(0.5, 1.5, 0.01) var braking: float = 1
## 转向响应倍率，默认 1。
@export_range(0.3, 2, 0.01) var turn_response: float = 1

@export_group("身体律动")
## 腹部蠕动频率，默认 3Hz。
@export_range(1, 5, 0.01, "suffix:Hz") var stride_hz: float = 3
## 步幅与伸缩幅度倍率，默认 1。
@export_range(0.5, 1.2, 0.01) var stride_reach: float = 1
## 转弯身体倾斜增益，默认 0.72。
@export_range(0, 1, 0.01) var corner_shear_gain: float = 0.72
## 回弹角频率，默认 12rad/s。
@export_range(5, 20, 0.01, "suffix:rad/s") var sway_omega: float = 12
## 回摆阻尼比，默认 0.32。
@export_range(0.1, 1, 0.01) var sway_damping: float = 0.32

@export_group("跳跃")
## 生存模式轻跳目标高度，默认 0.18 米。
@export_range(0.1, 0.5, 0.01, "suffix:m") var tap_height := 0.18
## 生存模式满蓄跳高基准，乘以体积档倍率，默认 0.44 米。
@export_range(0.15, 1.5, 0.01, "suffix:m") var jump_height := 0.44
## 空中转向加速度基准，默认 5 米/秒²。
@export_range(0, 15, 0.1, "suffix:m/s²") var air_steering := 5.0
## 首次落地弹性倍率，默认 1。
@export_range(0, 1.5, 0.01) var landing_bounce: float = 1

@export_group("扑击")
## 蓄力移速占同体积步行速度的百分比，默认 50%。
@export_range(0, 150, 1, "suffix:%") var pounce_walk_percent: float = 50
## 蓄力起步响应倍率，默认 1。
@export_range(0.3, 2, 0.01) var pounce_start: float = 1
## 蓄力转向响应倍率，默认 1。
@export_range(0.3, 2, 0.01) var pounce_turn: float = 1
## 轻按扑击初速，默认 4.1m/s。
@export_range(0, 10, 0.01, "suffix:m/s") var pounce_tap: float = 4.1
## 满蓄扑击初速上限，默认 7.8m/s。
@export_range(0.1, 15, 0.01, "suffix:m/s") var pounce_full: float = 7.8

@export_group("防御")
## 防御移动速度倍率，默认 1。
@export_range(0, 1.5, 0.01) var guard_speed: float = 1
## 格挡减伤比例，默认 0.6。
@export_range(0, 1, 0.01) var damage_reduction: float = 0.6
## 完美防御碰撞反弹倍率，默认 1。
@export_range(0, 2, 0.01) var rebound: float = 1
## 防御蓄满时间，默认 0.45s。
@export_range(0.12, 2, 0.01, "suffix:s") var guard_charge: float = 0.45

@export_group("游泳")
## 游泳划水速度倍率，默认 1。
@export_range(0.5, 1.5, 0.01) var swim_speed: float = 1
## 潜水下沉加速度倍率，默认 1。
@export_range(0, 2, 0.01) var dive_speed: float = 1
## 浮力倍率，默认 1。
@export_range(0, 2, 0.01) var buoyancy: float = 1
## 水阻倍率，默认 1。
@export_range(0, 2, 0.01) var water_drag: float = 1

@export_group("输入容错")
## 跳跃与移动中扑击输入缓存，默认 0.8s。
@export_range(0, 1, 0.01, "suffix:s") var jump_input_buffer: float = 0.8
## 蓄力中允许短暂离地的时间，默认 0.1s。
@export_range(0, 0.5, 0.01, "suffix:s") var contact_grace: float = 0.1
## 原地扑击输入缓存，默认 0.15s。
@export_range(0, 1, 0.01, "suffix:s") var pounce_buffer: float = 0.15

@export_group("生存模式 · 分体积参数")
## 20 点及以下。
@export var small: Volume
## 100 点。
@export var standard: Volume
## 180 点及以上。
@export var large: Volume


func volume_defaults() -> Dictionary:
	return {"small": small.to_row(), "standard": standard.to_row(), "large": large.to_row()}
