extends CanvasLayer

## In-game controls for repeatable water and weather trials on the island.
const LOG := preload("res://scripts/environment/driftwood.gd")
const VIEWS := ["Follow", "Water test", "Shoreline", "Underwater"]

var _island: Node3D
var _water: Dictionary
var _driftwood: Dictionary
var _shore: Vector2
var _station: Vector2
var _level: float
var _log_clearance: float
var _slime_drop: float
var _cargo_drop: float
var _densities: Array[float] = [0.0]
var _density_index := 0
var _view := 0
var _test_log: RigidBody3D
var _panel: PanelContainer
var _status: Label
var _controls: Label


func configure(island: Node3D, environment: Dictionary) -> void:
	_island = island
	_water = environment["water"]
	_driftwood = environment["driftwood"]
	_level = float(_water["level"])
	var settings: Dictionary = environment["playground"]
	var shore: Array = environment["player_spawn_xz"]
	var point: Array = settings["water_station_xz"]
	_shore = Vector2(shore[0], shore[1])
	_station = Vector2(point[0], point[1])
	_log_clearance = float(settings["log_drop_clearance_m"])
	_slime_drop = float(settings["slime_drop_height_m"])
	_cargo_drop = float(environment.get("slime_cargo", {}).get("dry_drop_clearance_m", 0.0))
	for density in settings["test_densities"]:
		_densities.append(float(density))


func _ready() -> void:
	if "--phase-three" in OS.get_cmdline_user_args():
		_run_action.call_deferred(KEY_P)
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	layer = 1
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 16)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var surface := StyleBoxFlat.new()
	surface.bg_color = Color(0.045, 0.085, 0.105, 0.92)
	surface.border_color = Color(0.25, 0.42, 0.46, 0.88)
	surface.set_border_width_all(1)
	surface.set_corner_radius_all(10)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		surface.set_content_margin(side, 12)
	_panel.add_theme_stylebox_override("panel", surface)
	add_child(_panel)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 7)
	_panel.add_child(stack)
	stack.add_child(_label("Island playground", 19, Color("f2f5f3")))
	_status = _label("", 14, Color("d0ece8"))
	stack.add_child(_status)
	var controls := [
		"P  Survival  /  Core & colony",
		"9  West terrace  /  Forms, backpack & kiln",
		"T  Weather     1  Shore     2  Slime drop",
		"3  End-first log     4  Broadside log",
		"5  Wake     6  Slime density     7  Camera",
		"R  Reset island     F1  Hide controls",
		"WASD  Move   Space  Jump   Mouse  Look / poke",
	]
	if _island.cargo != null:
		controls.append("E  Swallow   Q  Spit where you look   8  Drop trial")
	_controls = _label("\n".join(controls), 14, Color("f2f5f3"))
	stack.add_child(_controls)


func _label(value: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _process(_delta: float) -> void:
	if not _panel.visible:
		return
	if _island.course.active:
		_status.text = _island.course.progress()
		return
	var player: SoftBody3D = _island.player
	var relative_y: float = player.body_center().y - _level
	_status.text = "%s  /  %s\nSlime density %.2f× water   %+.2f m" % [
		_island.weather_preset.capitalize(), VIEWS[_view], player.loaded_buoyancy_density(), relative_y,
	]
	var cargo: Node3D = _island.cargo
	if cargo != null:
		var ball: RigidBody3D = cargo.carried_ball
		_status.text += "\nCarrying %s" % ball.material_name if ball != null else "\nEmpty"
		if cargo.release_blocked:
			_status.text += "  /  Aim at open space"


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var keys := [KEY_T, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_P, KEY_F1]
	if _island.course.active:
		keys = [KEY_0, KEY_9, KEY_B, KEY_T, KEY_F1]
		if _island.course.colony != null:
			keys = [KEY_B, KEY_T, KEY_F1]
	if event.physical_keycode in keys:
		get_viewport().set_input_as_handled()
		_run_action.call_deferred(event.physical_keycode)


func _run_action(key: Key) -> void:
	if _island.course.active and key not in [KEY_0, KEY_9, KEY_B, KEY_T, KEY_F1]:
		return
	match key:
		KEY_P:
			_clear_test_log()
			_island.camera.reset_orbit()
			_island.start_course(true)
			if _panel != null:
				_panel.hide()
		KEY_9:
			_island.camera.reset_orbit()
			if _island.course.active:
				var state: Node3D = _island.course.player_state
				state.spawn(state.form_id, state.checkpoint)
				return
			_clear_test_log()
			_island.start_course()
			if _controls != null:
				_controls.text = "\n".join([
					"WASD  Move    Space  Jump    Ctrl  Squeeze / dive",
					"B  Toggle anchor crawl    Shift  Roll    Mouse  Poke",
					"F  Form    E  Take    Q  Release    C  Eat",
					"Tab  Backpack    G  Kiln    T  Weather",
					"9  Den    0  Fall test    R  Reset to shore    F1  Hide",
				])
		KEY_B:
			_island.course.toggle_crawl()
		KEY_0:
			_island.course.drop_trial()
		KEY_T:
			_island.set_weather("sunset" if _island.weather_preset == "rainy" else "rainy")
		KEY_1:
			var ground: float = _island.height_at(_shore.x, _shore.y)
			_respawn(_shore, ground + 0.65)
			_set_view(0)
		KEY_2:
			_clear_test_log()
			_respawn(_station, _level + _slime_drop)
			_set_view(1)
		KEY_3:
			_spawn_test_log(PI * 0.5, false)
		KEY_4:
			_spawn_test_log(0.0, false)
		KEY_5:
			_spawn_test_log(0.0, true)
		KEY_6:
			_density_index = (_density_index + 1) % _densities.size()
			_island.player.relative_density = _densities[_density_index]
		KEY_7:
			_set_view((_view + 1) % VIEWS.size())
		KEY_8:
			if _island.cargo != null:
				var ground: float = _island.height_at(_shore.x, _shore.y)
				_respawn(_shore, ground + _cargo_drop)
				_set_view(0)
		KEY_F1:
			if _island.course.colony != null:
				_island.course.colony.hud.visible = not _island.course.colony.hud.visible
			elif _panel != null:
				_panel.visible = not _panel.visible


func _respawn(at: Vector2, y: float) -> void:
	_island.respawn_slime(Vector3(at.x, y, at.y), _densities[_density_index], _level)


func _clear_test_log() -> void:
	if is_instance_valid(_test_log):
		_test_log.free()


func _spawn_test_log(pitch: float, wake: bool) -> void:
	_clear_test_log()
	var slime_center: Vector3 = _island.player.body_center()
	if Vector2(slime_center.x, slime_center.z).distance_to(_station) < 1.5:
		var ground: float = _island.height_at(_shore.x, _shore.y)
		_respawn(_shore, ground + 0.65)
	var log_body := LOG.new()
	log_body.name = "WaterTestLog"
	_island.add_child(log_body)
	log_body.setup(_station, _water, _island.get_node_or_null("Ripples"), _driftwood)
	log_body.rotation = Vector3(pitch, PI * 0.5, 0.0)
	if wake:
		log_body.position.y = _level - 0.02
		log_body.linear_velocity = Vector3(1.2, 0.0, 0.0)
	else:
		log_body.position.y += _level + _log_clearance - log_body.water_body.lowest_height()
	_test_log = log_body
	_set_view(1)


func _set_view(index: int) -> void:
	_view = index
	var camera: Camera3D = _island.camera
	var field := _island.get_node_or_null("Ripples")
	camera.fov = float(_island.camera_settings["fov_deg"])
	camera.set_physics_process(_view == 0)
	if field != null:
		field.follow_player = _view == 0
		if _view != 0:
			field.follow(_station)
	if _view == 0:
		camera.retarget(_island.player, _island.player.body_center())
		return

	var at := Vector3(_station.x, _level, _station.y)
	match _view:
		1:
			camera.look_at_from_position(at + Vector3(0.0, 2.75, 2.1), at, Vector3.UP)
		2:
			var eye := at + Vector3(2.3, 2.0, 4.4)
			camera.look_at_from_position(eye, at + Vector3(-2.1, 0.2, 0.0), Vector3.UP)
		3:
			camera.fov = 55.0
			camera.look_at_from_position(
					at + Vector3(0.0, -0.43, 0.55), at + Vector3(-1.5, -0.35, 2.2), Vector3.UP)
