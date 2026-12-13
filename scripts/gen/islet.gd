extends "res://scripts/environment/islet_graybox.gd"

const Preset := preload("res://scripts/gen/preset.gd")
const SlimeWaterShader := preload("res://assets/shaders/slime_jelly_water.gdshader")
const FollowCamera = preload("res://scripts/camera_follow.gd")
const RenderRig := preload("res://scripts/render/islet_sunset.gd")
const SlimeCargo := preload("res://scripts/slime_cargo.gd")

var camera_settings: Dictionary
var camera: Camera3D
var player: SoftBody3D
var cargo: Node3D
var course: Node3D
var restart_pending := false
var _render_settings: Dictionary
var _environment_settings: Dictionary
var _weather_rig: Node3D
var _crest: Node3D
var playable := false
var shore_trials := false # Only the isolated physics tests use the old shoreline.
@export var weather_preset := ""
# Lets a probe run the animated water path without starting the player.
@export var force_ripples := false

func _ready() -> void:
	_render_settings = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	_environment_settings = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/environment.json"))
	var environment := _environment_settings
	camera_settings = _render_settings["camera"]
	if weather_preset.is_empty():
		weather_preset = str(_render_settings.get("weather", "sunset"))
	if weather_preset not in ["sunset", "rainy"]:
		push_warning("Unknown weather preset '%s'. Using sunset." % weather_preset)
		weather_preset = "sunset"
	var look := RenderRig.weather_profile(_render_settings, weather_preset)
	var rain: Dictionary = environment["water"].get("rain", {})
	var weather: Variant = environment.get("weather")
	if weather is Dictionary and weather.has("wetness"):
		var wetness: Variant = weather["wetness"]
		if typeof(wetness) in [TYPE_FLOAT, TYPE_INT]:
			get_node("/root/WetnessState").set_wetness(float(wetness))
		else:
			push_error("environment.weather.wetness: expected a number")
	var layout := {}
	if playable:
		course = preload("res://scripts/gen/island_course.gd").new()
		course.name = "WestTerrace"
		course.configure(environment.west, environment.water)
		add_child(course)
		if not shore_trials:
			if not course.prepare_survival():
				return
			layout = course.survival_layout()
	if not build_environment(environment, playable or force_ripples, _rain_rate(look), shore_trials, layout):
		return
	_weather_rig = RenderRig.new()
	_weather_rig.name = "WeatherRig"
	add_child(_weather_rig)
	_weather_rig.configure(look, playable, float(rain.get("streak_speed", 1.0)))
	_apply_water_weather(look)
	if playable:
		if shore_trials:
			_start_shore_trials(environment)
		else:
			camera = FollowCamera.new()
			camera.shoulder_offset = 0.0
			camera.look_height = 0.0
			camera.critically_damped = true
			add_child(camera)
			camera.make_current()
			course.start(camera, true)
		_spawn_driftwood(environment)
	else:
		camera = Camera3D.new()
		add_child(camera)
		camera.make_current()
		aim_camera(camera_settings["shots"][0])
	set_physics_process(shore_trials)
	camera.cull_mask &= ~Reflection.SHORE_MASK
	if _crest != null:
		course.player_state.form_changed.connect(_track_crest_contact)
		_track_crest_contact(course.player_state.form_id, course.player)
	if has_node("Water"):
		_add_underwater(camera, environment.get("water", {}))
	_weather_rig.track_camera(camera, float(environment["water"]["level"]))
	if has_node("Water") and DisplayServer.get_name() != "headless":
		var reflection := preload("res://scripts/environment/water_reflection.gd").new()
		reflection.name = "WaterReflection"
		add_child(reflection)
		reflection.setup(camera, $Water.material_override, environment["water"])

	if shore_trials and environment.has("playground"):
		var tools := preload("res://scripts/island_playground.gd").new()
		tools.name = "PlaygroundTools"
		tools.configure(self, environment)
		add_child(tools)


func _build_water(animate_water: bool, environment: Dictionary, rain_rate: float) -> void:
	var native_ocean := OS.get_environment("SLIME_ISLAND_WATER") == "0"
	var ripples_enabled := bool(environment.water.get("ripple", {}).get("enabled", false))
	var native_contact := ripples_enabled and OS.get_environment("SLIME_LEGACY_FLANKS") != "1"
	if playable and not shore_trials and DisplayServer.get_name() != "headless" \
			and (native_ocean or native_contact):
		_crest = _create_crest()
		if _crest != null:
			_crest.name = "NativeCrest"
			add_child(_crest)
			if native_ocean:
				_crest.Setup(_bed_texture(Vector2(64, 64)), 64.0, environment.water.level,
						Reflection.SHORE_MASK, null, ripples_enabled)
				return
		else:
			push_warning("Build SlimeGame.csproj for Crest. Using the island fallback.")
	super(animate_water, environment, rain_rate)
	if playable and not shore_trials and has_node("Ripples"):
		# Keep entry waves and wake simulation when falling back to island water.
		$Ripples.spray_enabled = false
	if _crest != null:
		var surface: ShaderMaterial = $Water.material_override
		_crest.Setup(surface.get_shader_parameter("bed_height"), surface.get_shader_parameter("water_extent"),
				environment.water.level, Reflection.SHORE_MASK, surface, ripples_enabled)


func _create_crest() -> Node3D:
	var script := load("res://scripts/environment/CrestIsland.cs") as Script
	return script.new() if script != null and script.can_instantiate() else null


func _track_crest_contact(id: String, body: Node3D) -> void:
	var state = course.player_state
	var radius := float(state.profiles[id].body.radius_m) * pow(state.volume_ratio, 1.0 / 3.0)
	_crest.Track(body, radius)


func set_weather(preset: String) -> void:
	if preset not in ["sunset", "rainy"] or preset == weather_preset:
		return
	weather_preset = preset
	var look := RenderRig.weather_profile(_render_settings, weather_preset)
	_weather_rig.apply_profile(look)
	_apply_water_weather(look)
	var ripples := get_node_or_null("Ripples")
	if ripples != null:
		ripples.set_rain(_rain_rate(look))
	var reflection := get_node_or_null("WaterReflection")
	if reflection != null:
		reflection.refresh_environment()


func _apply_water_weather(look: Dictionary) -> void:
	if not has_node("Water"):
		return
	var material: ShaderMaterial = $Water.material_override
	var intensity := clampf(float(look.get("rain_intensity", 0.0)), 0.0, 1.0)
	material.set_shader_parameter("caustic_overcast", intensity)
	material.set_shader_parameter("sun_direction_world", _weather_rig.sun_direction())
	var diameter := float(look.get("sun_angular_deg", 0.78))
	material.set_shader_parameter("sun_radius_rad", deg_to_rad(diameter) * 0.5)


func _rain_rate(look: Dictionary) -> float:
	var rain: Dictionary = _environment_settings["water"].get("rain", {})
	var intensity := clampf(float(look.get("rain_intensity", 0.0)), 0.0, 1.0)
	return maxf(
			float(rain.get("intensity", 0.0)),
			intensity * float(look.get("rain_drops_per_second", 0.0)))


func _add_underwater(host: Camera3D, water: Dictionary) -> void:
	if OS.has_environment("SLIME_NO_UNDERWATER"):
		return
	var pass_node := preload("res://scripts/environment/underwater_post.gd").new()
	pass_node.name = "UnderwaterPost"
	host.add_child(pass_node)
	pass_node.configure(water)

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


static func create_player_slime() -> SoftBody3D:
	var slime := Preset.build("tunable_slime") as SoftBody3D
	slime.water_enabled = true
	slime.charged_jump_enabled = false
	slime.linear_stiffness = 0.5
	slime.damping_coefficient = 0.05
	var material := slime.get_surface_override_material(0) as ShaderMaterial
	var base_color: Color = material.get_shader_parameter("base_color")
	material.shader = SlimeWaterShader
	material.set_shader_parameter("base_color", base_color)
	return slime


func respawn_slime(at: Vector3, density: float, water_level: float) -> SoftBody3D:
	if is_instance_valid(player):
		player.free()
	var slime := create_player_slime()
	slime.position = at
	slime.relative_density = density
	add_child(slime)
	player = slime
	if cargo != null:
		cargo.attach_player(slime, at)
	var ripples := get_node_or_null("Ripples")
	if ripples != null:
		ripples.track_player(slime, water_level)
	if camera is FollowCamera:
		camera.retarget(slime, at)
	return slime


func _spawn_driftwood(environment: Dictionary) -> void:
	if not environment.has("driftwood_xz"):
		return
	var pos2: Array = environment["driftwood_xz"]
	var log := preload("res://scripts/environment/driftwood.gd").new()
	log.name = "Driftwood"
	add_child(log)
	var field := get_node_or_null("Ripples")
	var water: Dictionary = environment.get("water", {})
	var driftwood_cfg: Dictionary = environment.get("driftwood", {})
	var anchor := Vector2(float(pos2[0]), float(pos2[1]))
	var outward := ORIGIN.direction_to(anchor)
	if outward == Vector2.ZERO:
		outward = Vector2.RIGHT
	# The configured shore anchor can be dry. Check the landward end as
	# well as the centre so the generated cylinder clears the sloping bed.
	for step in 128:
		var shore_end := anchor - outward * log.LENGTH * 0.5
		if height_at(shore_end.x, shore_end.y) < float(water["level"]) - 2.0 * log.RADIUS:
			log.setup(anchor, water, field, driftwood_cfg)
			return
		anchor += outward * log.RADIUS
	log.queue_free()
	push_error("Could not find water deep enough for the driftwood near its anchor.")

func start_course() -> void:
	if course.active:
		return
	if cargo != null:
		cargo.free()
		cargo = null
	player.free()
	player = null
	var field := get_node_or_null("Ripples")
	if field != null:
		field.follow_player = true
	course.start(camera)


func _physics_process(_delta: float) -> void:
	if course.active:
		return
	if player.body_center().y < -5.0:
		_restart()

func _unhandled_input(event: InputEvent) -> void:
	if not playable and event is InputEventKey and event.pressed and not event.echo:
		var views := {KEY_1: "hero", KEY_2: "beach_props", KEY_3: "palm_detail", KEY_4: "shore_side"}
		for shot: Dictionary in camera_settings.shots:
			if shot.name == views.get(event.keycode):
				aim_camera(shot)
				get_viewport().set_input_as_handled()
				return
	if (not playable or shore_trials) and event.is_action_pressed("reset_playground"):
		get_viewport().set_input_as_handled()
		_restart()

func _restart() -> void:
	if restart_pending or not get_tree().current_scene:
		return
	restart_pending = true
	get_tree().reload_current_scene.call_deferred()

func aim_camera(shot: Dictionary) -> void:
	var point: Array = shot["target_xz"]
	var target := Vector3(point[0], height_at(point[0], point[1]) + float(shot.get("target_height_m", 0.35)), point[1])
	var pitch := deg_to_rad(float(shot.get("pitch_deg", camera_settings["pitch_deg"])))
	camera.fov = camera_settings["fov_deg"]
	var direction := Vector3(0, sin(pitch), cos(pitch)).rotated(Vector3.UP, deg_to_rad(float(shot.get("yaw_deg", 0))))
	camera.look_at_from_position(target + direction * float(shot.get("distance_m", camera_settings["distance_m"])), target)
