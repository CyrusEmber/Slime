extends SceneTree

const Rules = preload("res://scripts/gen/poi_regions.gd")
const Kingdom = preload("res://scripts/gen/kingdom.gd")
const ISLAND = preload("res://scenes/pcg_test.tscn")
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, condition: bool) -> void:
	if not condition:
		push_error("Region regression: " + label)
		_passed = false


func _run() -> void:
	_rules()
	_belfry()
	_editor()
	await _walk_gate(false)
	await _play_current_plan()
	print("PASS_POI_REGIONS=", _passed)
	quit(0 if _passed else 1)


func _walk_gate(with_courier: bool) -> void:
	# Exercise the original gate route with an explicit legacy fixture.
	var legacy := ISLAND.instantiate()
	legacy.pcg_plan = Rules.new()
	_check("legacy fixture", legacy.pcg_plan.read_file(Rules.WORLD))
	legacy.playable = true
	change_scene_to_node(legacy)
	await scene_changed
	var world := current_scene
	var city := world.get_node_or_null("Kingdom6") as Kingdom
	_check("world includes both settlements", world.playable and city != null
			and city.scale.is_equal_approx(Vector3.ONE) and world.has_node("WestTerrace/Outpost")
			and world.has_node("WestTerrace/Resonance"))
	if not city:
		return
	var start: Vector3 = world.course.player_state.checkpoint
	_check("start on approach", city.to_local(start).z > 9.1 and city.to_local(start).z < 19.5)
	var life := city.get_node("Surface/DailyLife")
	var courier: Node3D
	for worker in life.workers:
		if worker.rig.role == &"COURIER":
			courier = worker
			break
	_check("courier on duty", courier != null)
	if not courier:
		return
	if not with_courier:
		courier.process_mode = Node.PROCESS_MODE_DISABLED
	for tick in 30:
		await physics_frame
	var waiting := courier.position
	Input.action_press("move_forward")
	for tick in 205:
		await physics_frame
	Input.action_release("move_forward")
	var inside := city.to_local(world.course.player.body_center())
	print("GATE courier=", with_courier, " end=", inside)
	_check("walk through main gate, courier=%s" % with_courier, inside.z < 8.5 and inside.y > 0 and inside.y < 1)
	if with_courier:
		_check("courier yields then resumes", waiting.is_equal_approx(courier.home)
				and courier.position.distance_to(waiting) > 0.3)
		_check("courier remains solid", courier._solid.collision_layer == PhysicsLayers.IMPACT_SOLID)


func _play_current_plan() -> void:
	await _walk_gate(true)
	var key := InputEventKey.new()
	key.keycode = KEY_F7
	key.pressed = true
	current_scene._unhandled_input(key)
	await scene_changed
	var ui = current_scene._poi_editor
	var plan: Rules = ui.plan
	plan.read_file("res://tests/poi_regions.json")
	plan.world_seed += 17
	plan.regions[0].x -= 1.0
	plan.regions[0].kind = "city"
	ui._refresh()
	var gate: Vector3 = plan.buildings[0].gate
	current_scene._unhandled_input(key)
	await scene_changed
	var island := current_scene
	_check("play edited map", island.playable and island.pcg_plan == plan
			and island.has_node("SurvivalLandscape/NaturalPOI")
			and not island.has_node("RegionEditor") and island.course.active
			and island.camera._target == island.course.player)
	var camp := island.get_node("WestTerrace/Outpost")
	_check("generated settlement", camp.global_position.is_equal_approx(gate)
			and not camp.people.is_empty() and island.has_node("WestTerrace/Resonance"))
	island._restart()
	await scene_changed
	_check("restart same plan", current_scene.playable and current_scene.pcg_plan == plan
			and current_scene.get_node("WestTerrace/Outpost").global_position.is_equal_approx(gate))
	current_scene._unhandled_input(key)
	await scene_changed
	_check("return to draft", current_scene._poi_editor.visible and current_scene._poi_editor.plan == plan
			and not current_scene.playable and not current_scene.has_node("WestTerrace")
			and plan.buildings[0].gate.is_equal_approx(gate))
	plan.regions[0].kind = "kingdom"
	current_scene._poi_editor._refresh()
	current_scene._poi_editor.start_play()
	await scene_changed
	var solid := false
	for child in current_scene.get_children():
		if child is Kingdom:
			# The settlement also contains movable residents with capsule
			# shapes. Every chunk of the terrain and building body needs faces.
			var body := child.get_node_or_null("SurfaceCollision")
			solid = body != null and body.get_child_count() > 0
			if body:
				for shape in body.get_children():
					solid = solid and shape.shape is ConcavePolygonShape3D and not shape.shape.get_faces().is_empty()
	_check("kingdom replaces the camp", current_scene.course.active
			and not current_scene.has_node("WestTerrace/Outpost") and solid)


func _rules() -> void:
	var dry := func(_x, _z): return 1.0
	var wet := func(_x, _z): return -1.0
	var plan := Rules.new()
	_check("default plan", plan.read_file("res://tests/poi_regions.json"))
	var zone := plan.regions[2]
	var town := plan.regions[0]
	var grove := plan.regions[1]
	zone.chance = 0
	plan.generate(dry, 0)
	_check("zero chance", plan.results[zone.id].kind == "" and plan.results[zone.id].count == 0)
	_check("fixed village", plan.buildings.size() == 1 and plan.buildings[0].kind == "village")
	zone.chance = 100
	zone.weight = 0
	plan.generate(dry, 0)
	_check("second candidate", plan.results[zone.id].kind == zone.other)
	zone.weight = 100
	plan.generate(dry, 0)
	_check("first candidate", plan.results[zone.id].kind == zone.kind)
	var initial := plan.samples.duplicate(true)
	var draw: int = plan.results[zone.id].draw
	zone.chance = draw
	plan.generate(dry, 0)
	_check("inclusive boundary and replay", initial == plan.samples)
	zone.chance = draw - 1
	plan.generate(dry, 0)
	_check("one roll per area", plan.results[zone.id].kind == "")
	zone.chance = 100
	plan.lock(grove)
	plan.reroll(grove)
	plan.world_seed += 1
	plan.generate(dry, 0)
	var belongs := func(sample): return sample.zone == grove.id
	_check("lock", initial.filter(belongs) == plan.samples.filter(belongs) and grove.revision == 0)
	var other := func(sample): return sample.zone != zone.id
	var before := plan.samples.duplicate(true)
	plan.reroll(zone)
	plan.generate(dry, 0)
	_check("only reroll active region", before != plan.samples and before.filter(other) == plan.samples.filter(other))
	_check("radial falloff", Rules.density(grove, 0) > Rules.density(grove, 0.5)
			and is_equal_approx(Rules.density(grove, 1), 0.12))
	_check("mask clips natural POIs", not plan.samples.any(func(sample):
		var p: Vector3 = sample.transform.origin
		return Rules.contains(plan.regions[4], Vector2(p.x, p.z))))
	var copy := Rules.new()
	var json := JSON.stringify({"regions": plan.regions, "seed": plan.world_seed}, "", true, true)
	_check("draft parses", copy.parse(JSON.parse_string(json)))
	copy.generate(dry, 0)
	_check("draft replay", copy.samples == plan.samples and copy.buildings == plan.buildings)
	var invalid: Dictionary = JSON.parse_string(json)
	invalid.regions[0].rx = 0
	_check("reject broken drafts atomically", not copy.parse(invalid) and copy.regions[0].rx == town.rx)
	plan.generate(wet, 0)
	_check("reject submerged sites", plan.samples.is_empty() and plan.buildings.is_empty())
	var mask := plan.regions[4]
	mask.x = town.x + 8
	mask.z = town.z
	mask.kind = "city"
	plan.generate(dry, 0)
	_check("selective exclusion", plan.buildings.size() == 1)
	town.kind = "city"
	plan.generate(dry, 0)
	_check("deck corner conflict", plan.buildings.is_empty() and not plan.results[town.id].blocked.is_empty())
	mask.kind = "village"
	plan.generate(dry, 0)
	_check("fixed city", plan.buildings.size() == 1 and plan.buildings[0].kind == "city")
	town.rx = 1.0
	plan.generate(dry, 0)
	_check("footprint cannot fit", plan.buildings.is_empty())


func _belfry() -> void:
	# The headless dummy renderer does not retain MultiMesh transforms or bounds.
	var kit := preload("res://scripts/gen/outpost_architecture.gd").new()
	kit.house(Vector3.ZERO, 3.6, 6, true)
	var roof := AABB()
	for pose: Transform3D in kit._groups.outpost_masonry_spire.poses:
		roof = roof.merge(pose * kit._shapes.spire.get_aabb())
	_check("spire over bell", roof.end.y > 8.0)
	var drum := kit.buildings.models[-1]
	_check("four upper windows", drum.windows.size() == 4 and drum.uses.get("rose_light") == 4)
	for window in drum.windows:
		_check("upper window height", is_equal_approx(window.origin.y, 4.32))
		var planar := Vector2(window.origin.x, window.origin.z).abs()
		var face := 1.135 if planar.y > planar.x else 0.99
		var rim := -INF
		for p: Vector3 in drum.groups[drum.STONE].vertices:
			rim = maxf(rim, p.dot(window.basis.z))
		_check("window in stone reveal", rim - face > 0.0 and rim - face < 0.08)
		_check("pane recessed in wall", is_equal_approx(planar.length(), face))
	_check("transparent belfry", drum.groups.has(drum.GLASS) and drum.glazing().albedo_color.a < 0.2)


func _architecture(settlement: Node3D) -> bool:
	var materials := {}
	var bell := false
	for batch: MultiMeshInstance3D in settlement.find_children("*", "MultiMeshInstance3D", true, false):
		var multi := batch.multimesh
		if not multi or not multi.instance_count or not batch.material_override:
			return false
		if batch.get_parent().name == "Buildings":
			if not batch.material_override.get_shader_parameter("joinery_uv") or not multi.mesh:
				return false
			continue
		if not multi.use_colors:
			return false
		var family: String = batch.get_meta("surface", "")
		materials[family] = true
		if family != "lamp" and not batch.material_override.get_shader_parameter("use_vertex_tint"):
			return false
		if batch.name == "outpost_masonry_bell":
			bell = multi.instance_count == 1
	return bell and materials.has_all(["outpost_wood", "outpost_masonry", "lamp"])


func _editor() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var island := ISLAND.instantiate()
	viewport.add_child(island)
	var ui = island._poi_editor
	var prior: Transform3D = island.camera.transform
	_check("kingdom preview", not ui.visible and island.has_node("RegionPOI/Kingdom6"))
	# Keep the check independent of the user's saved draft.
	ui.plan.read_file("res://tests/poi_regions.json")
	ui._refresh()
	ui.handle_key(KEY_P)
	var preview := island.get_node("RegionPOI")
	var village: Node = preview.get_child(0)
	_check("static settlement", village.people.is_empty() and not village.is_physics_processing()
			and village.find_children("*", "StaticBody3D", true, false).is_empty())
	_check("village architecture", _architecture(village))
	ui._select(2)
	var slider: HSlider = ui.find_children("*", "HSlider", true, false)[0]
	slider.value = 0
	_check("slider updates", ui.plan.results[3].kind == "")
	slider.value = 100
	_check("slider restores", ui.plan.results[3].count > 0)
	var a: Vector2 = ui._pixel(Vector2(-33, 6))
	var b: Vector2 = ui._pixel(Vector2(-25, 13))
	ui._finish(a, b)
	_check("draw on terrain", ui.selected == 5 and Rules.center_of(ui.plan.regions[5]).is_equal_approx(Vector2(-29, 9.5)))
	if ui.selected != 5:
		viewport.free()
		return
	var changed: int = ui.plan.results[6].seed
	ui.handle_key(KEY_N)
	_check("reroll shortcut", changed != ui.plan.results[6].seed)
	ui.plan.regions[0].kind = "city"
	ui._refresh()
	_check("swap settlement", not is_instance_valid(village) and preview.get_child(0).people.is_empty())
	_check("city architecture", _architecture(preview.get_child(0)))
	var lod := island.get_node("PropLod")
	var count: int = lod.batches.size()
	ui._refresh()
	_check("no orphaned LOD entries", lod.batches.size() == count)
	ui.handle_key(KEY_P)
	_check("camera restored", not ui.visible and prior.is_equal_approx(island.camera.transform))
	viewport.free()
