extends "res://scripts/gen/phase_one.gd"

## The west terrace shares the island's water, weather, camera and collision world.
const Preset := preload("res://scripts/gen/preset.gd")
const Outpost := preload("res://scripts/gen/island_outpost.gd")
const Colony := preload("res://scripts/slime_forms/colony.gd")

var origin: Vector3
var anchor_crawl := false
var active := false
var colony: Node3D
var catalog: Dictionary
var _survival_settings: Dictionary
var _drop_height: float
var _water: Dictionary
var _crossing := false
var _entry_sign: Label3D
var _mobility_signs: Array[Label3D] = []


func configure(settings: Dictionary, water: Dictionary) -> void:
	origin = _vector(settings.den_origin)
	_drop_height = settings.drop_height_m
	_water = water.duplicate()
	_water["slime_shader"] = "res://assets/shaders/slime_jelly_water.gdshader"
	_water.merge({"width": 64.0, "entry_z": 32.0, "ramp_end_z": -32.0})


func _ready() -> void:
	config = JSON.parse_string(FileAccess.get_file_as_string(CourseData))
	_den = JSON.parse_string(FileAccess.get_file_as_string(DenData))
	phase_two = true
	with_view = false
	set_physics_process(false)
	_build_slot(config.slot, origin)
	var barrier: Dictionary = config.route.wall
	var lane := origin + Vector3(-3.3, 0.0, -2.5 - float(barrier.center[2]))
	wall = add_box("BrittleWall", lane + _vector(barrier.center), _vector(barrier.size),
			Color(config.route.colors.brittle))
	for drop: Array in barrier.drops:
		var at := lane + _vector(drop)
		drop.assign([at.x, at.y, at.z])
	_sign("Stone  /  Ram", Vector3.UP * 1.22, wall)
	_sign("Water  /  Ctrl", origin + Vector3(0, 2.22, 0), self)
	_entry_sign = _sign("9  /  Start forms and kiln", origin + _vector(_den.spawn) + Vector3.UP, self)
	_build_mobility_lane()


# Keep the course colliders exact while matching the island's dry stone walls.
func add_box(label: String, center: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := super(label, center, size, color)
	var visual := body.get_node("Surface") as MeshInstance3D
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(center)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := Vector3i(ceili(size.x / 0.72), ceili(size.y / 0.4), ceili(size.z / 0.72))
	var block := size / Vector3(count)
	for x in count.x:
		for y in count.y:
			for z in count.z:
				var at := (Vector3(x, y, z) + Vector3.ONE * 0.5) * block - size * 0.5
				preload("res://scripts/environment/islet_assets.gd").add_wall_stone(
						surface, at, 0.0, block, rng)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	if label != "BrittleWall":
		material.albedo_color = Color(0.62, 0.64, 0.66)
	visual.mesh = surface.commit()
	visual.material_override = material
	return body


# Reuse the detached fixtures so dimensions, friction and clearances track the
# physics presets. Only the selected bodies enter the island's physics world.
func _build_mobility_lane() -> void:
	var playground := Preset.build("crawl_playground")
	var fixtures := playground.get_node("Course")
	var turn := Basis(Vector3.UP, PI * 0.5)
	var tunnel := origin + Vector3(-6.25, 0, -1.5)
	for part in ["TunnelNorth", "TunnelSouth", "TunnelRoof"]:
		var body := fixtures.get_node(part) as StaticBody3D
		_take_fixture(body)
		body.transform = Transform3D(turn, tunnel) * Transform3D(
				body.basis, body.position - Vector3(32, 0, 0))
	_sign("Ctrl  /  Tunnel", tunnel + Vector3.UP, self)
	var ramp := fixtures.get_node("UphillRamp") as StaticBody3D
	_take_fixture(ramp)
	ramp.transform = Transform3D(turn, origin + Vector3(-9.8, 0, 4.7)) * Transform3D(
			ramp.basis, ramp.position - Vector3(62, 0, -6))
	_sign("Ramp", origin + Vector3(-9.8, 1.4, -2.2), self)
	var step := fixtures.get_node("Step") as StaticBody3D
	_take_fixture(step)
	step.position = origin + Vector3(-9.8, step.position.y, -4.2)
	step.rotate_y(PI * 0.5)
	playground.free()

	var room := Preset.build("test_room")
	var box := room.get_node("Box") as RigidBody3D
	_take_fixture(box)
	box.position = origin + Vector3(-6.25, box.position.y, 3.0)
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color(config.route.colors.brittle)
	box.get_node("BoxMesh").material_override = timber
	_sign("Push", Vector3.UP * 0.75, box)
	room.free()


func _take_fixture(body: PhysicsBody3D) -> void:
	body.owner = null
	for child in body.get_children():
		child.owner = null
	body.reparent(self, false)


func toggle_crawl() -> void:
	anchor_crawl = not anchor_crawl
	if player_state.form_id == "water":
		var slime := player.get_node("Slime") as SoftBody3D
		slime.release_crawl_anchors()
		slime.anchor_crawl_enabled = anchor_crawl


func _sign(title: String, at: Vector3, host: Node3D) -> Label3D:
	var label := Label3D.new()
	label.text = title
	label.position = at
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.004
	label.visibility_range_end = 15.0
	host.add_child(label)
	if host == self:
		_mobility_signs.append(label)
	return label


func prepare_survival() -> bool:
	var loader := preload("res://scripts/slime_forms/survival_catalog.gd").new()
	if not loader.build(loader.read_tables()):
		push_error(loader.error)
		return false
	catalog = loader.data
	_survival_settings = JSON.parse_string(FileAccess.get_file_as_string(Colony.CONFIG))
	return true


func survival_layout() -> Dictionary:
	var ramp := get_node("UphillRamp/Surface") as MeshInstance3D
	var bounds := ramp.global_transform * ramp.get_aabb()
	return {"habitats": catalog.habitats,
			"ramp": Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z),
			"outpost": Outpost.footprint(origin, _survival_settings.outpost.gate_z)}


func start(follow: Camera3D, survival := false) -> void:
	active = true
	_entry_sign.queue_free()
	camera = follow
	# The transparent ceiling constrains the slime but leaves it visible.
	camera.collision_exceptions.assign([$TunnelRoof.get_rid()])
	camera.water_ramp_m = 0.0
	camera.set_physics_process(true)
	var route := {"lake": _water, "resources": []}
	if survival:
		config.forms.append("fire")
		route["items"] = catalog.items
		route["physics_menu"] = Preset.build("slime_physics_menu")
		for point: Array in catalog.habitats.patches.anchors:
			var start_at := origin + _vector(point) + Vector3(-0.6, 0.06, -0.85)
			route.resources.append({"kind": "stone", "origin": [start_at.x, start_at.y, start_at.z],
				"columns": 4, "rows": 1, "spacing": 0.4})
	else:
		route.resources = [
			{"kind": "water", "origin": [origin.x - 2.1, origin.y + 0.17, origin.z + 4],
				"columns": 3, "rows": 2, "spacing": 0.35},
			{"kind": "stone", "origin": [origin.x - 4.1, origin.y + 0.22, origin.z - 4.5],
				"columns": 4, "rows": 2, "spacing": 0.4},
		]
	_start_course(route, origin + _vector(_den.spawn), origin)
	if survival:
		colony = Colony.new()
		colony.name = "Colony"
		add_child(colony)
		colony.setup(player_state, resources, origin, _vector(_den.spawn), catalog, _survival_settings)
		var combat := preload("res://scripts/slime_forms/water_combat.gd").new()
		combat.name = "WaterCombat"
		add_child(combat)
		combat.setup(player_state, colony, camera, Vector3(wall.global_position.x, origin.y, origin.z))
		var village := Outpost.new()
		village.name = "Outpost"
		add_child(village)
		village.setup(player_state, colony.settings.outpost, origin, resources)
		var progress := preload("res://scripts/slime_forms/resonance.gd").new()
		progress.name = "Resonance"
		add_child(progress)
		progress.setup(colony, village, origin)
		var companion := preload("res://scripts/slime_forms/space_slime.gd").new()
		companion.name = "SpaceSlime"
		add_child(companion)
		var water_mesh := get_parent().get_node_or_null("Water") as MeshInstance3D
		companion.setup(player_state, _water.level, water_mesh.material_override if water_mesh else null)
		resources.enable_space_bag()
	_add_inventory(colony.hud if survival else get_node_or_null("../PlaygroundTools"))
	set_physics_process(true)


func drop_trial() -> void:
	player_state.spawn(player_state.form_id, player_state.checkpoint + Vector3.UP * _drop_height)


func _on_form_changed(id: String, body: Node3D) -> void:
	super(id, body)
	if id == "fire":
		var flames := body.get_node("Flames")
		flames.ground = get_parent().get_node_or_null("SandPoint")
		var ocean := get_parent().get_node_or_null("Water") as MeshInstance3D
		var sea := ocean.get_node_or_null("Sea") if ocean else null
		if sea and "contacts" in sea:
			flames.ocean = ocean.material_override
			flames.contacts = sea.contacts
			flames.contacts.track_player(body.get_node("Slime"), _water.level)
	var field := get_parent().get_node_or_null("Ripples")
	if id == "water":
		var slime := body.get_node("Slime") as SoftBody3D
		slime.anchor_crawl_enabled = anchor_crawl
		if field != null:
			field.track_player(slime, _water.level)


func _physics_process(_delta: float) -> void:
	var center: Vector3 = player.body_center()
	if colony != null:
		for sign in _mobility_signs:
			if is_instance_valid(sign):
				sign.visible = sign.global_position.distance_squared_to(center) > 2.25
	var limit := 1024.0 if get_parent().has_node("OceanRegions") else 30.0
	if absf(center.x) > limit or absf(center.z) > limit or center.y < -5.0:
		resources.respawn()
		return
	var local := center - origin
	var water := player_state.form_id == "water"
	if water and absf(local.x) < float(config.slot.width) * 0.5 and local.y < 1.0:
		if absf(local.z + float(config.slot.length) * 0.5) < 0.3:
			_crossing = true
		if _crossing and local.z < -float(config.slot.length):
			_exited_slot = true
	else:
		_crossing = false
	var depth := float(_water.level) - center.y
	if depth > 0.05 and depth <= float(config.route.lake.surface_objective_depth_m) and water:
		_visited_lake_surface = true
	if not water and depth > 0.5 and player.body_is_grounded():
		_visited_lake_bottom = true


func progress() -> String:
	var goals := PackedStringArray()
	if not _break_requested:
		goals.append("Ram wall")
	if not _exited_slot:
		goals.append("Squeeze")
	if not _visited_lake_surface:
		goals.append("Float")
	if not _visited_lake_bottom:
		goals.append("Sink as stone")
	var items: Dictionary = resources.inventory_summary().counts
	var task := "Through the gap to clay  /  E Collect"
	var kiln := get_node("Kiln")
	if kiln._remaining > 0.0:
		task = "Firing clay"
	elif is_instance_valid(kiln._finished):
		task = "E  Collect the fired shell"
	elif items.has("clay"):
		task = "Return to the kiln  /  G Fire clay"
	elif items.has("fired_shell"):
		task = "Fired shell collected"
	var form: String = player_state.profiles[player_state.form_id].display_name
	if anchor_crawl and player_state.form_id == "water":
		form += " (crawl)"
	return "%s   |   %s\n%s" % [form, task,
			"Form trials complete" if goals.is_empty() else "Trials   " + "   /   ".join(goals)]
