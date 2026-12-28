extends Node3D

# Each station starts at its own approach. The last two use the side lane.
const SPAWNS := [
	Vector3(0.0, 0.62, 0.0),
	Vector3(8.0, 3.62, 3.2),
	Vector3(13.5, 0.62, 0.0),
	Vector3(21.0, 0.62, 0.0),
	Vector3(29.0, 0.62, 0.0),
	Vector3(42.4, 3.69, 0.0),
	Vector3(50.5, 0.62, -6.0),
	Vector3(58.5, 0.62, -6.0),
]

static var _station := 0

func _enter_tree() -> void:
	$Slime.position = SPAWNS[_station]
	$SlimePhysics.configure_slime()

func _ready() -> void:
	get_window().title = "Slime Playground"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_playground"):
		_restart(0)
	elif event is InputEventKey and event.pressed and not event.echo:
		var station: int = preload("res://scripts/core/player_bindings.gd").active.crawl_stations.find(event.physical_keycode)
		if station >= 0 and station < SPAWNS.size():
			_restart(station)

func _restart(station: int) -> void:
	var previous_station := _station
	_station = station
	var result := get_tree().reload_current_scene()
	if result != OK:
		_station = previous_station
		push_error("Cannot reload playground: %s" % error_string(result))
