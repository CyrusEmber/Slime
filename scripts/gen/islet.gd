extends "res://scripts/env/islet_graybox.gd"

const Slime = preload("res://scenes/slime.tscn")
const FollowCamera = preload("res://scripts/camera_follow.gd")

var camera_settings: Dictionary
var camera: Camera3D
var player: SoftBody3D
var restart_pending := false
@export var playable := false

func _ready() -> void:
	var settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/env.json"))
	camera_settings = settings["camera"]
	build_environment(environment, playable)
	var sunset := preload("res://scripts/render/islet_sunset.gd").new()
	add_child(sunset)
	sunset.configure(settings["sunset"], playable)
	if playable:
		_start_player(environment["player_spawn_xz"])
	else:
		camera = Camera3D.new()
		add_child(camera)
		camera.make_current()
		aim_camera(camera_settings["shots"][0])
	set_physics_process(playable)
	set_process_unhandled_input(playable)

func _start_player(spawn: Array) -> void:
	var slime := Slime.instantiate() as SoftBody3D
	slime.position = Vector3(spawn[0], height_at(spawn[0], spawn[1]) + 0.65, spawn[1])
	add_child(slime)
	player = slime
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
