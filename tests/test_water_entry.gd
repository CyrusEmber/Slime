extends SceneTree

## Run headless for the drop regression. Pass a fresh label with Forward+ to
## capture the same drops over the islet seabed.
const LOG := preload("res://scripts/environment/driftwood.gd")
const ISLET := preload("res://scenes/islet_graybox.tscn")
const RIPPLE_FIELD := preload("res://scripts/environment/water_ripples.gd")
const WATER_BODY := preload("res://scripts/environment/rigid_water_body.gd")
const CLEARANCE := 0.55
const STEP := 1.0 / 60.0
const AT := Vector2(5.5, -4.7)
const FRAME := Vector2i(1280, 720)

var _host: Node3D
var _view: SubViewport
var _field: Node
var _water: Dictionary
var _log_settings: Dictionary
var _directory := ""
var _capture_ok := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cfg: Dictionary = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/environment.json"))
	_water = cfg["water"]
	_log_settings = cfg["driftwood"]
	if DisplayServer.get_name() == "headless":
		_host = Node3D.new()
		root.add_child(_host)
		_field = RIPPLE_FIELD.new()
		_field.configure(_water["ripple"])
		_host.add_child(_field)
	else:
		if not _setup_capture():
			quit(1)
			return
	_field.set_process(false)

	var tip := await _drop("end_first", PI * 0.5)
	var side := await _drop("broadside", 0.0)
	var light := await _box_at_density(0.32)
	var dense := await _box_at_density(0.72)
	var heavy := await _box_at_density(1.20)
	var matched: bool = absf(tip["entry_mps"] - side["entry_mps"]) < 0.10
	var motion_ok: bool = (
			tip["lowest_m"] < side["lowest_m"] - 0.10
			and tip["center_travel_m"] > side["center_travel_m"] + 0.05
			and tip["down_mps_at_0_08s"] > side["down_mps_at_0_08s"] + 0.25
			and side["rise_time_s"] > 0.0 and tip["rise_time_s"] > side["rise_time_s"] + 0.06)
	var ripple_ok: bool = (
			tip["ring_half_span_m"] < 0.02 and side["ring_half_span_m"] > 0.20
			and tip["ring_amplitude_mm"] > 0.0
			and side["ring_amplitude_mm"] > tip["ring_amplitude_mm"] * 1.4)
	var density_ok := (
			absf(light.x - 0.32) < 0.04 and absf(dense.x - 0.72) < 0.04
			and dense.y < light.y - 0.06 and heavy.x > 0.99 and heavy.y < -1.0)
	var result := {"end_first": tip, "broadside": side, "drop_clearance_m": CLEARANCE,
		"box_light": [light.x, light.y], "box_dense": [dense.x, dense.y],
		"box_heavier_than_water": [heavy.x, heavy.y]}
	print("WATER_ENTRY ", JSON.stringify(result))
	print("PASS_matched_speed=", matched)
	print("PASS_orientation=", motion_ok)
	print("PASS_ripple_shape=", ripple_ok)
	print("PASS_density=", density_ok)
	if not _directory.is_empty():
		var file := FileAccess.open(_directory.path_join("metrics.json"), FileAccess.WRITE)
		if file == null:
			_capture_ok = false
		else:
			file.store_string(JSON.stringify(result, "  "))
	quit(0 if matched and motion_ok and ripple_ok and density_ok and _capture_ok else 1)


func _setup_capture() -> bool:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		push_error("Supply a fresh capture label.")
		return false
	_directory = ProjectSettings.globalize_path("res://screenshots/islet/" + args[0])
	if DirAccess.dir_exists_absolute(_directory) or DirAccess.make_dir_recursive_absolute(_directory) != OK:
		push_error("Could not create a fresh capture directory.")
		return false
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_view = SubViewport.new()
	_view.size = FRAME
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var scene := ISLET.instantiate()
	scene.force_ripples = true
	_view.add_child(scene)
	_host = scene
	_field = scene.get_node("Ripples")
	scene.get_node("Water").get_child(0).set("animate", false)
	scene.camera.look_at_from_position(
			Vector3(AT.x, 2.75, AT.y + 2.1), Vector3(AT.x, -0.14, AT.y))
	return true


func _drop(label: String, pitch: float) -> Dictionary:
	var level := float(_water["level"])
	var body := LOG.new()
	_host.add_child(body)
	body.setup(AT, _water, _field, _log_settings)
	body.rotation = Vector3(pitch, 0.0, 0.0) if pitch != 0.0 else Vector3(0.0, PI * 0.5, 0.0)
	body.position.y += level + CLEARANCE - body.water_body.lowest_height()
	_field.follow(AT)
	var result := {"entry_mps": 0.0, "lowest_m": 0.0, "center_travel_m": 0.0,
		"down_mps_at_0_08s": 0.0, "rise_time_s": -1.0,
		"ring_amplitude_mm": 0.0, "ring_half_span_m": -1.0}
	var first := -1
	var contact_y := 0.0
	var min_y := INF
	for tick in 125:
		await physics_frame
		var y := body.global_position.y - level
		var lowest := body.water_body.lowest_height() - level
		if first < 0 and lowest <= 0.0:
			first = tick
			contact_y = y
			result["entry_mps"] = -body.linear_velocity.y
		_field.step(STEP)
		if first < 0:
			continue
		var age := tick - first
		min_y = minf(min_y, y)
		result["lowest_m"] = minf(result["lowest_m"], lowest)
		result["center_travel_m"] = contact_y - min_y
		if age == 5:
			result["down_mps_at_0_08s"] = -body.linear_velocity.y
		if result["rise_time_s"] < 0.0 and y > min_y + 0.02:
			result["rise_time_s"] = age * STEP
		if result["ring_amplitude_mm"] <= 0.0:
			for wave in _field._waves:
				if wave.kind == RIPPLE_FIELD.Kind.IMPACT:
					result["ring_amplitude_mm"] = wave.amplitude * 1000.0
					result["ring_half_span_m"] = wave.half_span.length()
					break
		if _view != null and age in [6, 16, 30, 48]:
			await RenderingServer.frame_post_draw
			_save("%s_%03dms" % [label, roundi(age * STEP * 1000.0)])
	body.free()
	_field.step(2.0)
	return result


func _box_at_density(relative_density: float) -> Vector2:
	var body := RigidBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.4, 0.20, 0.4)
	collider.shape = box
	body.add_child(collider)
	body.collision_mask = 0
	body.collision_layer = 0
	_host.add_child(body)
	var level := float(_water["level"])
	body.position = Vector3(0.0, level + 0.30, 0.0)
	var buoyancy := WATER_BODY.new()
	buoyancy.configure(body, collider, _water, relative_density, 6.0, null)
	for tick in 240:
		await physics_frame
		buoyancy.step(STEP)
	var result := Vector2(buoyancy.submerged_fraction(), body.position.y - level)
	body.free()
	return result


func _save(label: String) -> void:
	var image := _view.get_texture().get_image()
	if image == null or image.save_png(_directory.path_join(label + ".png")) != OK:
		_capture_ok = false
