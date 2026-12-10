extends "res://scripts/environment/islet_graybox.gd"

const Slime = preload("res://scenes/slime.tscn")
const FollowCamera = preload("res://scripts/camera_follow.gd")

var camera_settings: Dictionary
var camera: Camera3D
var player: SoftBody3D
var restart_pending := false
@export var playable := false
# Lets a probe run the animated water path without starting the player.
@export var force_ripples := false

func _ready() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	camera_settings = settings["camera"]
	var weather: Variant = environment.get("weather")
	if weather is Dictionary and weather.has("wetness"):
		var wetness: Variant = weather["wetness"]
		if typeof(wetness) in [TYPE_FLOAT, TYPE_INT]:
			get_node("/root/WetnessState").set_wetness(float(wetness))
		else:
			push_error("environment.weather.wetness: expected a number")
	if not build_environment(environment, playable or force_ripples):
		return
	var sunset := preload("res://scripts/render/islet_sunset.gd").new()
	add_child(sunset)
	sunset.configure(settings["sunset"], playable)
	if playable:
		_start_player(environment["player_spawn_xz"], environment.get("water", {}))
		_spawn_driftwood(environment)
	else:
		camera = Camera3D.new()
		add_child(camera)
		camera.make_current()
		aim_camera(camera_settings["shots"][0])
	set_physics_process(playable)
	set_process_unhandled_input(playable)
	camera.cull_mask &= ~Reflection.SHORE_MASK
	_add_underwater(camera, environment.get("water", {}))
	if DisplayServer.get_name() != "headless":
		var reflection := preload("res://scripts/environment/water_reflection.gd").new()
		reflection.name = "WaterReflection"
		add_child(reflection)
		reflection.setup(camera, $Water.material_override, environment["water"])

func _add_underwater(host: Camera3D, water: Dictionary) -> void:
	if OS.has_environment("SLIME_NO_UNDERWATER"):
		return
	var pass_node := preload("res://scripts/environment/underwater_post.gd").new()
	pass_node.name = "UnderwaterPost"
	host.add_child(pass_node)
	pass_node.configure(water)

func _start_player(spawn: Array, water: Dictionary) -> void:
	var slime := Slime.instantiate() as SoftBody3D
	slime.position = Vector3(spawn[0], height_at(spawn[0], spawn[1]) + 0.65, spawn[1])
	add_child(slime)
	player = slime
	_attach_wake(slime, water.get("ripple", {}))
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

func _attach_wake(host: Node3D, ripple: Dictionary) -> void:
	var field := get_node_or_null("Ripples")
	if field == null:
		return
	var binder := get_node_or_null("RippleBinder")
	if binder != null:
		binder.set("target", host)
	var wake := Node.new()
	wake.name = "RippleWake"
	wake.set_script(preload("res://scripts/environment/ripple_wake.gd"))
	add_child(wake)
	wake.attach(host, field, ripple)

func _physics_process(_delta: float) -> void:
	if player.body_center().y < -5.0:
		_restart()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_playground"):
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
