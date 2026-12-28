extends CanvasLayer

## In-game controls for repeatable water and weather trials on the island.
const UI := preload("res://scripts/ui/gm_theme.gd")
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
	if island.course.colony != null:
		return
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
	if _island.course.colony != null or DisplayServer.get_name() == "headless":
		set_process(false)
		return
	layer = 1
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 16)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", UI.frame(16, 14, true))
	add_child(_panel)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 7)
	_panel.add_child(stack)
	var title := _label("Island playground", 19, UI.TEXT)
	UI.title(title, 20)
	stack.add_child(title)
	_status = _label("", 14, UI.BLUE)
	stack.add_child(_status)
	var controls := [
		"{key.go_to_den}  West terrace  /  Forms, backpack & kiln",
		"{key.weather_panel}  Weather     {key.preview_shore}  Shore     {key.preview_slime}  Slime drop",
		"{key.end_first_log}  End-first log     {key.broadside_log}  Broadside log",
		"{key.wake}  Wake     {key.density}  Slime density     {key.camera_view}  Camera",
		"{key.reset_playground}  Reset island     {key.show_help}  Hide controls",
		"{key.movement}  Move   Mouse  Look",
	]
	if _island.cargo != null:
		controls.append("{key.cargo_collect}  Swallow   {key.cargo_release}  Spit where you look   {key.drop_trial}  Drop trial")
	_controls = _label("\n".join(controls), 14, UI.MUTED)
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
	_status.text = tr("%s  /  %s\nSlime density %.2f× water   %+.2f m") % [
		tr(_island.weather_preset.capitalize()), tr(VIEWS[_view]), player.loaded_buoyancy_density(), relative_y,
	]
	var cargo: Node3D = _island.cargo
	if cargo != null:
		var ball: RigidBody3D = cargo.carried_ball
		_status.text += tr("\nCarrying %s") % tr(ball.material_name) if ball != null else tr("\nEmpty")
		if cargo.release_blocked:
			_status.text += tr("  /  Aim at open space")


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var actions := ["anchor_crawl", "weather_panel", "show_help"]
	if not _island.course.active:
		actions.append_array(["preview_shore", "preview_slime", "end_first_log", "broadside_log",
				"wake", "density", "camera_view", "drop_trial", "go_to_den"])
	elif _island.course.colony == null:
		actions.append_array(["fall_test", "go_to_den"])
	for action in actions:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_run_action.call_deferred(action)
			return


func _run_action(key: String) -> void:
	match key:
		"go_to_den":
			_island.camera.reset_orbit()
			if _island.course.active:
				var state: Node3D = _island.course.player_state
				state.spawn(state.form_id, state.checkpoint)
				return
			_clear_test_log()
			_island.start_course()
			if _controls != null:
				_controls.text = "\n".join([
					"{key.movement}  Move    {key.jump}  Jump    {key.crawl}  Squeeze / dive",
					"{key.anchor_crawl}  Toggle anchor crawl    {key.roll}  Roll",
					"{key.switch_form}  Form    {key.cargo_collect}  Take    {key.cargo_release}  Release    {key.cargo_eat}  Eat",
					"{key.inventory_toggle}  Backpack / Guide    {key.build_toggle}  Build    {key.map_toggle}  Map    {key.weather_panel}  Weather",
					"{key.go_to_den}  Den    {key.fall_test}  Fall test    {key.reset_playground}  Reset to shore    {key.show_help}  Hide",
				])
		"anchor_crawl":
			_island.course.toggle_crawl()
		"fall_test":
			_island.course.drop_trial()
		"weather_panel":
			_island.set_weather("sunset" if _island.weather_preset == "rainy" else "rainy")
		"preview_shore":
			var ground: float = _island.height_at(_shore.x, _shore.y)
			_respawn(_shore, ground + 0.65)
			_set_view(0)
		"preview_slime":
			_clear_test_log()
			_respawn(_station, _level + _slime_drop)
			_set_view(1)
		"end_first_log":
			_spawn_test_log(PI * 0.5, false)
		"broadside_log":
			_spawn_test_log(0.0, false)
		"wake":
			_spawn_test_log(0.0, true)
		"density":
			_density_index = (_density_index + 1) % _densities.size()
			_island.player.relative_density = _densities[_density_index]
		"camera_view":
			_set_view((_view + 1) % VIEWS.size())
		"drop_trial":
			if _island.cargo != null:
				var ground: float = _island.height_at(_shore.x, _shore.y)
				_respawn(_shore, ground + _cargo_drop)
				_set_view(0)
		"show_help":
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
	camera.fov = float(_island.camera_settings["fov_deg"])
	camera.set_physics_process(_view == 0)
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
