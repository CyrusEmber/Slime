extends Resource

@export_group("基础移动")
## 地面移速倍率，20、100、180 点默认依次为 1、1、1.1。
@export_range(0.7, 1.3, 0.01) var speed: float = 1
## 起步响应倍率，20、100、180 点默认依次为 1.5、1、0.65。
@export_range(0.5, 2, 0.01) var start: float = 1
## 制动倍率，20、100、180 点默认依次为 1.4、1、0.65。
@export_range(0.3, 2, 0.01) var brake: float = 1
## 转向响应倍率，20、100、180 点默认依次为 1.6、1、0.55。
@export_range(0.3, 2, 0.01) var turn: float = 1

@export_group("跳跃")
## 跳跃蓄力时间，20、100、180 点默认依次为 0.4、0.65、0.9 秒。
@export_range(0.15, 2, 0.01, "suffix:s") var charge: float = 0.65
## 蓄力跳高度倍率，20、100、180 点默认依次为 1.25、1、0.85。
@export_range(0.6, 1.6, 0.01) var height: float = 1
## 助跑跳距离倍率，20、100、180 点默认依次为 0.9、1、1.2。
@export_range(0.5, 1.8, 0.01) var distance: float = 1
## 空中转向倍率，20、100、180 点默认依次为 1.5、1、0.6。
@export_range(0, 2, 0.01) var air: float = 1

@export_group("扑击")
## 扑击蓄力时间，20、100、180 点默认依次为 0.38、0.74、0.95 秒。
@export_range(0.15, 2, 0.01, "suffix:s") var pounce_charge: float = 0.74
## 扑击距离倍率，20、100、180 点默认依次为 0.76、1.08、1.35。
@export_range(0.6, 1.6, 0.01) var pounce_range: float = 1.08
## 扑击伤害倍率，20、100、180 点默认依次为 0.85、1.05、1.2。
@export_range(0.25, 2, 0.01) var pounce_damage: float = 1.05
## 扑击波动倍率，20、100、180 点默认依次为 0.7、1、1.35。
@export_range(0, 1.8, 0.01) var pounce_wave: float = 1

@export_group("防御")
## 防御波动倍率，20、100、180 点默认依次为 0.65、1、1.45。
@export_range(0, 1.8, 0.01) var guard_wave: float = 1


func to_row() -> Dictionary:
	return {
		"start": start,
		"turn": turn,
		"brake": brake,
		"speed": speed,
		"charge": charge,
		"height": height,
		"distance": distance,
		"air": air,
		"pounce_charge": pounce_charge,
		"pounce_range": pounce_range,
		"pounce_damage": pounce_damage,
		"pounce_wave": pounce_wave,
		"guard_wave": guard_wave,
	}
