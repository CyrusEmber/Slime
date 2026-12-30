extends Node3D
const LoadTimes := preload("res://scripts/gen/load_times.gd")

const Sounds := preload("res://data/GameAudio.tres")

const Player := preload("res://scripts/slime_forms/player.gd")
const Resources := preload("res://scripts/slime_forms/resources.gd")
const CourseData := "res://data/world/training_course.tres"
const DenData := "res://data/gameplay/den.tres"
const FloorColor := Color(0.35, 0.38, 0.32)
const WallColor := Color(0.46, 0.42, 0.38)

var config: Dictionary
var player: Node3D:
	get:
		return player_state.body
var player_state: Player
var with_view := true
var slot_fixture := false
var phase_two := false
var wall: StaticBody3D
var camera: Camera3D
var resources: Node3D
var _audio: Node
var _break_requested := false
var _completed := false
var _at_exit := false
var _status: Label
var _den: Dictionary
var _visited_lake_bottom := false
var _visited_lake_surface := false
var _exited_slot := false


func _ready() -> void:
	config = preload(CourseData).to_row()
	if phase_two and not slot_fixture:
		_den = preload(DenData).to_row()
	var route: Dictionary = config.route
	var floor_config: Dictionary = config.floor if slot_fixture else route.floor
	add_box("Floor", _vector(floor_config.center), _vector(floor_config.size), FloorColor)
	_build_slot(config.slot)
	if not slot_fixture:
		_build_route(route)
	var spawn := _vector(config.spawn if slot_fixture else route.spawn)
	if not _den.is_empty():
		spawn = _vector(_den.spawn)
	_start_course(route, spawn)


func _start_course(route: Dictionary, spawn: Vector3, origin := Vector3.ZERO) -> void:
	player_state = Player.new()
	player_state.body_volume_scale = route.get("player_body_volume_scale", 1.0)
	player_state.soft_stiffness_change_per_volume = route.get("soft_stiffness_change_per_volume", 0.0)
	player_state.volume_motion = route.get("volume_motion", {})
	player_state.volume_ratio = route.get("player_start_volume", 1.0)
	var tick := Time.get_ticks_usec()
	if not player_state.setup(config.forms, {} if slot_fixture else route.lake, config.switch,
			route.get("form_cache")):
		return
	tick = LoadTimes.mark("player.forms", tick)
	add_child(player_state)
	if route.has("physics_menu"):
		route.physics_menu.bind_water(player_state)
		add_child(route.physics_menu)
	player_state.form_changed.connect(_on_form_changed)
	player_state.control_changed.connect(_follow_control)
	player_state.checkpoint = spawn
	tick = LoadTimes.mark("player.menu", tick)
	player_state.spawn(config.forms[0], spawn)
	tick = LoadTimes.mark("player.spawn", tick)
	if not slot_fixture:
		_add_resources(route)
		tick = LoadTimes.mark("player.resources", tick)
		if not _den.is_empty():
			_add_den(origin)
			tick = LoadTimes.mark("player.den", tick)
	if with_view:
		_add_view()
		_on_form_changed(player_state.form_id, player)


func _follow_control() -> void:
	var resident := player_state.controlled_resident
	if resident:
		camera.follow_form(resident.motor.body, player_state.profiles.primitive.camera)
	else:
		camera.follow_form(player_state.body, player_state.profiles[player_state.form_id].camera)


func _on_form_changed(id: String, body: Node3D) -> void:
	if camera != null:
		camera.follow_form(body, player_state.profiles[id].camera)
	_update_status()
	if body.has_signal("contacted") and not body.is_connected("contacted", _on_stone_contact):
		body.connect("contacted", _on_stone_contact)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_update_status()


func _update_status() -> void:
	if _status == null:
		return
	if _completed:
		_status.text = "Phase 1 complete"
		return
	var id := player_state.form_id
	var movement: String = {"water": "   {key.jump} Jump   {key.crawl} Squeeze / Dive", "stone": "   {key.jump} Jump"}.get(id, "")
	_status.text = tr("%s   |   {key.movement} Move%s   {key.switch_form} Switch   {key.cargo_collect} Carry   {key.cargo_release} Release   {key.cargo_eat} Eat") % [
		tr(player_state.profiles[id].display_name), tr(movement) if not movement.is_empty() else ""]
	if not _den.is_empty():
		_status.text += tr("\nBring lake clay back to the kiln   |   {key.cargo_collect} Use kiln")
		return
	if _at_exit:
		var remaining := PackedStringArray()
		if not _break_requested:
			remaining.append(tr("Break the rock wall"))
		if not _exited_slot:
			remaining.append(tr("Squeeze through the gap as water"))
		if not _visited_lake_bottom:
			remaining.append(tr("Reach the lakebed as stone or rock"))
		if not _visited_lake_surface:
			remaining.append(tr("Float near the lake surface as water"))
		_status.text += "\n" + "   |   ".join(remaining)


func _on_stone_contact(collider: Object, normal: Vector3, incoming_velocity: Vector3) -> void:
	if is_instance_valid(wall) and collider == wall:
		if _break_requested:
			return
		if -incoming_velocity.dot(normal) >= float(config.route.wall.ram_speed_mps):
			_break_requested = true
			_break_wall.call_deferred()
			return
	if _audio:
		_audio.rigid_hit(collider, normal, incoming_velocity)


func _break_wall() -> void:
	if is_instance_valid(wall):
		Sounds.play_at(self, "break_wall", wall.global_position)
		wall.queue_free()
		for drop: Array in config.route.wall.drops:
			resources.add_item("stone", _vector(drop))


func _add_resources(route: Dictionary) -> void:
	resources = Resources.new()
	resources.show_backpack = phase_two
	add_child(resources)
	resources.setup(player_state, route.lake, route.get("items", {}))
	_audio = preload("res://scripts/audio/course_audio.gd").new()
	_audio.name = "CourseAudio"
	add_child(_audio)
	_audio.setup(player_state, resources)
	if not phase_two:
		resources.settings.carry_slots = config.carry_slots
	for preset: Dictionary in route.resources:
		for row in int(preset.rows):
			for column in int(preset.columns):
				var at := _vector(preset.origin)
				at += Vector3(column, 0.0, row) * float(preset.spacing)
				resources.add_item(preset.kind, at)


func _add_den(origin: Vector3) -> void:
	var kiln := preload("res://scripts/gen/slime_kiln.gd").new()
	kiln.name = "Kiln"
	kiln.position = origin + _vector(_den.kiln.origin)
	kiln.setup(_den.kiln, resources)
	add_child(kiln)
	for point: Array in _den.clay:
		resources.add_item(_den.kiln.ingredient, origin + _vector(point))
	var marker := preload("res://scripts/ui/overhead_text.gd").new()
	marker.text = "Lake clay"
	marker.position = origin + _vector(_den.clay.front()).lerp(_vector(_den.clay.back()), 0.5)
	marker.position.y += 0.38
	marker.pixel_size = 0.003
	marker.visibility_range_end = 4.0
	add_child(marker)


func _physics_process(_delta: float) -> void:
	if slot_fixture or player == null:
		return
	var center: Vector3 = player.body_center()
	var route: Dictionary = config.route
	for checkpoint: Array in route.checkpoints:
		var spot := _vector(checkpoint)
		if center.distance_squared_to(spot) < 0.49 and player.body_is_grounded():
			player_state.checkpoint = spot
			if player_state.form_id == "water":
				_exited_slot = true
	if center.y < float(route.side_bottom) - 2.0:
		resources.respawn(true)
		return
	var lake: Dictionary = route.lake
	if center.z < float(lake.entry_z) and center.z > float(lake.ramp_end_z):
		var depth: float = float(lake.level) - center.y
		var rigid: bool = player_state.profiles[player_state.form_id].body_type == "rigid"
		if rigid and depth >= float(lake.depth) - float(lake.bottom_objective_clearance_m):
			_visited_lake_bottom = true
		if player_state.form_id == "water" and depth > 0.05 and depth <= float(lake.surface_objective_depth_m):
			_visited_lake_surface = true
	if not _completed and _den.is_empty():
		var at_exit := center.z < float(lake.ramp_end_z) - 0.8
		var complete := at_exit and _break_requested and _exited_slot and _visited_lake_bottom and _visited_lake_surface
		if at_exit != _at_exit or complete:
			_at_exit = at_exit
			_completed = complete
			_update_status()


func _build_route(route: Dictionary) -> void:
	var wall_config: Dictionary = route.wall
	var color := Color(route.colors.wall)
	wall = add_box("BrittleWall", _vector(wall_config.center), _vector(wall_config.size), Color(route.colors.brittle))
	var side_height := float(route.side_top) - float(route.side_bottom)
	var slot: Dictionary = config.slot
	var slot_edge := float(slot.width) * 0.5 + float(slot.wall_thickness)
	var flank_width := float(route.side_x) - slot_edge
	for side in [-1.0, 1.0]:
		add_box("Boundary", Vector3(side * float(route.side_x), float(route.side_top) - side_height * 0.5,
				route.side_center_z), Vector3(0.3, side_height, route.side_length), color)
		add_box("WallFlank", Vector3(side * 2.0, 1.0, wall_config.center[2]), Vector3(2.0, 2.0, 0.5), color)
		add_box("SlotFlank", Vector3(side * (slot_edge + flank_width * 0.5), float(slot.wall_height) * 0.5,
				float(slot.entrance_z) - float(slot.length) * 0.5), Vector3(flank_width, slot.wall_height, 0.8), color)
	for stop_z: float in route.end_stops_z:
		add_box("Boundary", Vector3(0.0, float(route.side_top) - side_height * 0.5, stop_z),
				Vector3(float(route.side_x) * 2.0, side_height, 0.3), color)
	var exit_config: Dictionary = route.exit
	add_box("Exit", _vector(exit_config.center), _vector(exit_config.size), Color(route.colors.exit))
	_build_lake(route.lake, Color(route.colors.floor), Color(route.colors.water))


func _build_lake(lake: Dictionary, bed_color: Color, water_color: Color) -> void:
	var inlet: float = lake.entry_z
	var flat_end: float = lake.flat_end_z
	var ramp_end: float = lake.ramp_end_z
	var level: float = lake.level
	var depth: float = lake.depth
	var width: float = lake.width
	add_box("LakeBottom", Vector3(0.0, level - depth - 0.25, (inlet + flat_end) * 0.5),
			Vector3(width, 0.5, inlet - flat_end), bed_color)
	var run := flat_end - ramp_end
	var angle := atan2(depth, run)
	var offset := Vector3(0.0, -0.25 * cos(angle), -0.25 * sin(angle))
	var ramp := add_box("LakeRamp", Vector3(0.0, level - depth * 0.5, (flat_end + ramp_end) * 0.5) + offset,
			Vector3(width, 0.5, Vector2(run, depth).length()), bed_color)
	ramp.rotation.x = angle
	var surface := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(width, inlet - ramp_end)
	surface.mesh = plane
	surface.position = Vector3(0.0, level, (inlet + ramp_end) * 0.5)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(water_color, 0.43)
	material.roughness = 0.18
	surface.material_override = material
	add_child(surface)


func _build_slot(slot: Dictionary, origin := Vector3.ZERO) -> void:
	var length: float = slot.length
	var width: float = slot.width
	var thickness: float = slot.wall_thickness
	var height: float = slot.wall_height
	var entrance: float = slot.entrance_z
	for side in [-1.0, 1.0]:
		var x: float = side * (width + thickness) * 0.5
		add_box("SlotWall", origin + Vector3(x, height * 0.5, entrance - length * 0.5),
				Vector3(thickness, height, length), WallColor)
		_add_slot_lead(origin, slot, side, entrance, 1.0)
		if not _den.is_empty():
			_add_slot_lead(origin, slot, side, entrance - length, -1.0)


func _add_slot_lead(origin: Vector3, slot: Dictionary, side: float, at_z: float, direction: float) -> void:
	var width: float = slot.width
	var height: float = slot.wall_height
	var thickness: float = slot.wall_thickness
	var lead: float = slot.lead_length
	var spread := (float(slot.approach_width) - width) * 0.5
	var angle := atan2(spread, lead)
	var center := Vector3(side * (width + spread) * 0.5, height * 0.5, at_z + direction * lead * 0.5)
	center += Vector3(side * cos(angle), 0.0, -direction * sin(angle)) * thickness * 0.5
	var wall_size := Vector3(thickness, height, Vector2(lead, spread).length())
	var lead_wall := add_box("SlotLead", origin + center, wall_size, WallColor)
	lead_wall.rotation.y = side * direction * angle


func add_box(label: String, center: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.name = label
	body.position = center
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.name = "Surface"
	visual.mesh = mesh
	body.add_child(visual)
	add_child(body, true)
	return body


func _add_view() -> void:
	camera = preload("res://scripts/camera/camera_follow.gd").new()
	camera.position = player.body_center() + Vector3(0.0, 2.2, 4.0)
	camera.water_ramp_m = 0.0
	add_child(camera)
	camera.make_current()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, -30.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)
	var world_env := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.42, 0.57, 0.66)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.78, 0.84, 0.89)
	environment.ambient_light_energy = 0.65
	world_env.environment = environment
	add_child(world_env)
	var hud := CanvasLayer.new()
	_status = Label.new()
	var ui := preload("res://scripts/ui/gm_theme.gd")
	_status.add_theme_stylebox_override("normal", ui.frame(16, 12, true))
	_status.add_theme_color_override("font_color", ui.TEXT)
	_status.position = Vector2(18.0, 12.0)
	hud.add_child(_status)
	add_child(hud)
	_add_inventory(hud)


func _add_inventory(game_hud: CanvasLayer) -> void:
	if phase_two and resources != null:
		var inventory := preload("res://scripts/slime_forms/inventory_hud.gd").new()
		inventory.name = "InventoryHUD"
		inventory.setup(player_state, resources, game_hud)
		add_child(inventory)


static func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])
