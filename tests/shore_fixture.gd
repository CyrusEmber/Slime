extends "res://scripts/gen/islet.gd"

## Isolate the original shore collisions and controls from the playable PCG island.
func _init() -> void:
	name = "Islet"
	playable = true


func _ready() -> void:
	set_physics_process(false)
	_load_settings()
	var environment := _environment_settings
	environment.west.stretch = [3.8, 2.25]
	_create_course(environment)
	var ids: Array[String] = ["islet_sand", "beach_sedge", "beach_stone", "beach_bark",
			"beach_frond", "beach_shell", "islet_grass"]
	if not _prepare_land(environment, ids):
		return
	_build_land(environment, _material_library.get_material("islet_sand"))
	_build_crest(float(environment.water.level))
	_build_fixture_props(environment)
	_start_rig(environment)
	_start_shore_trials(environment)
	_spawn_driftwood(environment)
	set_physics_process(true)
	_track_weather(environment)
	weather.setup(self, _weather_rig, _render_settings)
	if environment.has("playground"):
		var tools := preload("res://scripts/entry/island_playground.gd").new()
		tools.name = "PlaygroundTools"
		tools.configure(self, environment)
		add_child(tools)


func _build_fixture_props(environment: Dictionary) -> void:
	# The shore trials and the forms course keep their original spawn clearances.
	_build_grass(environment["grass_patches"], _material_library.get_material("islet_grass"))
	var clipped_rock := ShaderMaterial.new()
	clipped_rock.shader = preload("res://assets/shaders/environment/shore_rock.gdshader")
	if has_node("Water/Sea"):
		$Water/Sea.shore_materials.append(clipped_rock)
	_build_dune_details(environment, clipped_rock)
	_build_palm(environment)
	_build_wall(clipped_rock)
	_build_reef(clipped_rock)
	add_child(preload("res://scripts/environment/islet_seabed.gd").build(self))


func _start_shore_trials(environment: Dictionary) -> void:
	var spawn: Array = environment.player_spawn_xz
	var at := Vector3(spawn[0], height_at(spawn[0], spawn[1]) + 0.65, spawn[1])
	var slime := respawn_slime(at, 0.0, environment.water.level)
	var follow := FollowCamera.new()
	var pitch := deg_to_rad(float(camera_settings["pitch_deg"]))
	var offset := Vector3(0, sin(pitch), cos(pitch)) * float(camera_settings["distance_m"])
	follow.offset = offset
	follow.target_path = NodePath("../Slime")
	follow.shoulder_offset = 0.0
	follow.look_height = 0.0
	follow.smooth = camera_settings["follow_rate"]
	follow.critically_damped = true
	camera = follow
	camera.position = slime.position + offset
	camera.fov = camera_settings["fov_deg"]
	add_child(camera)
	camera.make_current()
	if environment.has("slime_cargo"):
		cargo = SlimeCargo.new()
		cargo.name = "SlimeCargo"
		add_child(cargo)
		cargo.attach_player(player, player.body_center())
		cargo.configure(self, environment.slime_cargo, environment.water)


func start_course() -> void:
	if course.active:
		return
	if cargo != null:
		cargo.free()
		cargo = null
	player.free()
	player = null
	course.start(camera)


func _physics_process(_delta: float) -> void:
	if course.active:
		return
	if player.body_center().y < -5.0:
		_restart()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_playground"):
		_restart()
