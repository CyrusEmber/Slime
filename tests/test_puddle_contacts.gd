extends "res://tests/batch_case.gd"

const Ripples := preload("res://scripts/render/street_ripples.gd")
const Impacts := preload("res://scripts/environment/surface_impacts.gd")
var _passed := true


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	_passed = _passed and ok


func _initialize() -> void:
	var water := Ripples.new()
	var events := water.impacts
	var point := Vector3.RIGHT * 0.25
	water.sample_player(0.1, Vector3.ZERO, Vector3.ZERO, 0.2, true, false)
	_check("idle", events.active == 0)
	water.sample_player(0.1, point, Vector3.RIGHT, 0.2, true, false)
	water.sample_player(0.05, point, Vector3(6, 1, 0), 0.4, true, true)
	_check("directed_pounce", events.active == 2 and events.motion[1].x == 6.0
			and events.motion[1].w > events.motion[0].w and events.motion[1].z > events.motion[0].z)
	water.sample_player(0.1, Vector3.ONE, Vector3.UP, 0.4, false, false)
	water.sample_player(0.1, Vector3.ONE, Vector3.DOWN * 5, 0.4, false, false)
	_check("no_air_steps", events.active == 2)
	water.sample_player(0.1, Vector3.RIGHT, Vector3.ZERO, 0.4, true, false)
	_check("impact", events.active == 3 and events.motion[2].w > 1.0 and water.landings == 1)
	water.sample_player(0.1, Vector3.ONE, Vector3.UP * 2, 0.4, false, false)
	_check("jump_origin", events.active == 4 and events.waves[3] == Vector4(1, 0, 0, 0))
	events.foot(1, point, 0.12, true)
	events.advance(0.1)
	events.foot(1, point, 0.12, true)
	events.foot(2, point, 0.08, false)
	_check("stationary", events.active == 4)
	events.advance(0.1)
	events.foot(2, point, 0.08, true)
	_check("independent_soles", events.active == 5 and events.waves[Impacts.PLAYER_SLOTS].x == point.x)
	var age := events.waves[0].w
	events.advance(0.0)
	_check("pause", events.waves[0].w == age)
	for i in 32:
		events.emit(point, Vector3.ZERO, 0.1, Impacts.Action.STEP)
	_check("crowd", events.active == 4 + Impacts.CAPACITY - Impacts.PLAYER_SLOTS and events.motion[1].x == 6.0)
	events.clear_player()
	_check("replace", events.waves[0] == Vector4.ZERO and events.motion[Impacts.PLAYER_SLOTS].w > 0.0)
	events.advance(1.0)
	_check("expire", events.active == 0)
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://assets/shaders/environment/valley_ground.gdshader")
	water._materials.append(ground)
	water._player = root
	ground.set_shader_parameter("weather_history", Vector3(0.9, 0.0, 0.0))
	_check("remaining_water", water._wet())
	events.emit(point, Vector3.ZERO, 0.1, Impacts.Action.STEP)
	water.publish()
	_check("publish", ground.get_shader_parameter("puddle_active") == true)
	ground.set_shader_parameter("weather_history", Vector3.ZERO)
	water.advance(0.1)
	water.publish()
	_check("dry", not water.enabled and events.active == 0 and ground.get_shader_parameter("puddle_active") == false)
	_case_done(0 if _passed else 1)
