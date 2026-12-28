extends RefCounted

signal injured(cause: String)

var _fall_speed := 0.0
var _pending_damage := 0.0
var _cause := ""


func record_damage(amount: float, cause := "hurt") -> void:
	if amount > 0.0:
		_pending_damage += amount
		_cause = cause


func record_landing(speed: float) -> void:
	_fall_speed = maxf(_fall_speed, speed)


func reset() -> void:
	_fall_speed = 0.0
	_pending_damage = 0.0
	_cause = ""


## Retry blocked resizes on the next tick. The inventory handles dropping cargo on death.
func needs_respawn(player: Node3D, settings: Dictionary) -> bool:
	if _fall_speed > float(settings.fall_threshold_mps):
		var excess := _fall_speed - float(settings.fall_threshold_mps)
		record_damage(excess * float(settings.fall_damage_per_mps), "fall_hurt")
	_fall_speed = 0.0
	if _pending_damage > 0.0:
		var after: float = player.volume_ratio - _pending_damage
		if after <= float(settings.minimum_volume) or is_zero_approx(after):
			return true
		if player.resize(after):
			_pending_damage = 0.0
			injured.emit(_cause)
			_cause = ""
	return false
