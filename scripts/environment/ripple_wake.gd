extends Node

## One weak injection per interval while a floating body moves faster than
## `min_speed_mps`. Rings accumulate along the path; the interference between
## them is what reads as a V-shaped wake, so there is no wake geometry here.

var field: Node
var body: Node3D
var interval_s := 0.1
var min_speed_mps := 0.15
var radius_m := 0.12
var amplitude := 0.35

var injections := 0

var _previous := Vector2.ZERO
var _travel := Vector2.ZERO
var _elapsed := 0.0
var _primed := false

func attach(host: Node3D, ripple_field: Node, ripple: Dictionary) -> void:
	body = host
	field = ripple_field
	var wake: Dictionary = ripple.get("wake", {})
	interval_s = float(wake.get("interval_s", 0.1))
	min_speed_mps = float(wake.get("min_speed_mps", 0.15))
	radius_m = float(wake.get("radius_m", 0.12))
	amplitude = float(wake.get("amplitude", 0.35))
	_primed = false
	_elapsed = 0.0
	_travel = Vector2.ZERO
	set_process(body != null and field != null)

func step(delta: float) -> void:
	if field == null or body == null:
		return
	var xz := Vector2(body.global_position.x, body.global_position.z)
	if not _primed:
		_previous = xz
		_primed = true
		return
	_travel += xz - _previous
	_previous = xz
	_elapsed += delta
	while _elapsed >= interval_s:
		_elapsed -= interval_s
		if _travel.length() / interval_s > min_speed_mps:
			field.call("add_source", _previous, radius_m, amplitude)
			injections += 1
		_travel = Vector2.ZERO

func _process(delta: float) -> void:
	step(delta)
