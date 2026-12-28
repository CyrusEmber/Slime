extends RefCounted
## Converts the supported charge fraction into a distance multiplier before collision.

const Settings := preload("res://scripts/camera/slime_camera.gd")
const TAP_FRACTION := 0.15

var focus := 0.0
var _settings: Settings


func _init(settings: Settings) -> void:
	_settings = settings


func reset() -> void:
	focus = 0.0


func advance(charge: float, delta: float) -> float:
	var target := maxf(0.0, inverse_lerp(TAP_FRACTION, 1.0, charge))
	focus = maxf(target, focus - delta * 1000.0 / _settings.pounce_release_ms)
	return _settings.pounce_zoom_percent * 0.01 * smoothstep(0.0, 1.0, focus)
