extends "res://tests/test_phase_three.gd"

const Catalog := preload("res://scripts/slime_forms/survival_catalog.gd")
var bag: Node3D
var family: Node3D
var garden: Node3D
var state: Node3D
var route: Node3D
var changes := 0


func _run() -> void:
	var entry := _start_play(true)
	await _ticks(6)
	route = entry.get_node("Islet").course
	bag = route.resources
	family = route.colony
	garden = family.garden
	state = route.player_state
	# Exercise harvesting and delivery at the den on the kingdom map.
	state.checkpoint = route.origin + route._vector(route._den.spawn)
	state.spawn("primitive", state.checkpoint)
	var record := func(_summary): changes += 1
	bag.inventory_changed.connect(record)
	await _ticks(45)
	_check("empty_bag", bag.carried.is_empty())
	_check_pickup_cells()
	_check_landscape(entry.get_node("Islet"))
	await _oil_plot()
	_source_rules()
	_batch_rules()
	await _ticks(20)
	_bowl_and_sac()
	await _bowl_boundary()
	_fixture_crop()
	await _ticks(10)
	_check("no_ghost_work", bag.processing.progress == 0.0)
	await _check_gel_cargo()
	bag.inventory_changed.disconnect(record)
	_case_done(0 if _passed else 1)


func _check_pickup_cells() -> void:
	var at: Vector3 = state.body.body_center() + Vector3.UP * 0.05
	var a: RigidBody3D = bag.add_item("berry", at)
	var b: RigidBody3D = bag.add_item("berry", at + Vector3.RIGHT * 20.0)
	a.freeze = true
	b.freeze = true
	_check("indexed_nearest", bag._nearby(["berry"]) == a)
	b.global_position = at
	_check("indexed_tie", bag._nearby(["berry"]) == b)
	_check("claim_before_storage", bag.hold_loose(b, self))
	_check("indexed_storage", bag._nearby(["berry"]) == a)
	_check("restore_from_storage", bag.return_held(b, self))
	b.collect_only = true
	_check("indexed_filter", bag._nearby(["berry"]) == a and bag._nearby([]) == b)
	a.global_position -= Vector3.RIGHT * 20.0
	_check("indexed_move", bag._nearby(["berry"]) != a)
	const Objects := preload("res://scripts/world/world_object.gd")
	_check("lazy_pickup", not a.has_meta(Objects.META))
	var old_key: String = a.object_key
	var old_id: int = a.entity
	var old: Objects = Objects.lookup(a)
	var saved: RigidBody3D = bag.add_item("berry", at, old_key)
	_check("restore_claim", saved.object_key == old_key and a.object_key != old_key
			and bag.pickup_entity(old_key) == saved.entity and not bag._entities.alive(old_id))
	_check("old_claim_retired", old and not old.invoke(bag, &"pickup", []))
	var current: Objects = Objects.lookup(a)
	_check("replacement_binding", current and current.query(bag).key == a.object_key)
	_check("grid identity", a.handle == a.entity and bag._pickup_index.slot(old_id) < 0
			and bag._pickup_index.slot(a.entity) >= 0 and saved.handle == saved.entity)
	_check("release optional binding", current.release(bag))
	var rebound: Objects = Objects.lookup(a)
	_check("reclaim live pickup", rebound and rebound != current and rebound.entity == a.entity
			and not current.invoke(bag, &"pickup", []))
	_check("withdraw_saved", bag.hold_loose(saved, self))
	var player_handle: int = state.entity
	var collision: RigidBody3D = bag.add_item("berry", at, "player")
	_check("namespaced key", player_handle != 0 and bag._entities.resolve_key("player") == player_handle
			and bag.pickup_entity("player") == collision.entity and collision.entity != player_handle)
	_check("withdraw_collision", bag.hold_loose(collision, self))
	collision.free()
	var saved_handle: int = saved.entity
	saved.free()
	_check("free_releases_key", not bag.pickup_entity(old_key) and bag._pickup_index.slot(saved_handle) == -1)
	for item in [a, b]:
		_check("remove_sample", bag.consume_loose(item))


func _check_gel_cargo() -> void:
	_empty()
	var stone := _give("stone")
	var pulp := _give("pulp")
	var samples: RefCounted = route.get_parent().weather.surfaces
	_check("carried_weather_off", not samples.moving.has(stone.get_instance_id())
			and not samples.moving.has(pulp.get_instance_id()))
	await _ticks(30)
	var material: ShaderMaterial = bag._cargo_material
	var shapes: PackedVector4Array = material.get_shader_parameter("carried_spheres")
	var tiles: PackedInt32Array = material.get_shader_parameter("carried_tiles")
	var trails: PackedVector4Array = material.get_shader_parameter("carried_trails")
	_check("gel_cube", tiles[0] == -1 and shapes[0].w > 0.0 and shapes[0].w < stone.radius)
	_check("gel_small_pulp", shapes[1].w > 0.0 and shapes[1].w < pulp.radius * 0.5)
	for i in 2:
		var tail := Vector3(trails[i].x, trails[i].y, trails[i].z)
		_check("gel_settles_%d" % i, shapes[i].y < state.body.body_center().y
				and trails[i].w == 1.0 and tail.length() <= shapes[i].w * 0.801)
	_empty()


func _check_landscape(island: Node3D) -> void:
	var landscape := island.get_node_or_null("SurvivalLandscape")
	_check("survival_only", landscape != null and not island.has_node("Palms")
			and not island.has_node("SlimeCargo") and island.has_node("PropLod"))
	if landscape == null:
		return
	for region in ["BeachPatch", "Meadow", "Deadwood", "Understory", "Strandline", "Wall", "Reef", "SeabedDetail", "HabitatEdges"]:
		var batch := landscape.get_node_or_null(region)
		_check("pcg_" + region, batch != null and batch.get_child_count() > 0
				and batch.get_child(0) is MultiMeshInstance3D)
	for region in ["BeachPatch", "Deadwood", "Wall", "Reef", "HabitatEdges"]:
		var shape := landscape.get_node_or_null("PropCollision/" + region) as CollisionShape3D
		_check("solid_" + region, shape != null and shape.shape is ConcavePolygonShape3D
				and not shape.shape.get_faces().is_empty())
	var layout: Dictionary = route.survival_layout()
	var clear := true
	var full_meshes := true
	var rock_meshes := {}
	var solid_faces := {}
	for collider: CollisionShape3D in landscape.get_node("PropCollision").get_children():
		if collider.shape is ConcavePolygonShape3D:
			solid_faces[collider.shape.get_faces()] = true
	var individual_solids := true
	# Deadwood retains only its full render mesh in play. Collision uses LOD2.
	var recipes := preload("res://scripts/environment/prop_recipes.gd").new()
	if not recipes.load_config(island._material_library):
		_check("prop_recipes", false)
		return
	var log_proxy: PackedVector3Array = recipes.get_parts("deadwood", 0)[0].levels.back().get_faces()
	var log_meshes := {}
	for node in landscape.get_node("Deadwood").get_children():
		log_meshes[node.multimesh] = true
	for node in landscape.find_children("*", "MultiMeshInstance3D", true, false):
		var material := node.material_override as ShaderMaterial
		if material and material.shader == preload("res://assets/shaders/environment/beach_stone.gdshader"):
			rock_meshes[node.multimesh] = material
	var rock_lods := not rock_meshes.is_empty()
	var reduced_rocks := 0
	for batch in island.get_node("PropLod").batches:
		var source: ArrayMesh = batch.levels[0]
		# A region-wide mesh covers the empty lake between distant props.
		if rock_meshes.has(batch.multi) or log_meshes.has(batch.multi):
			var proxy: PackedVector3Array = log_proxy if log_meshes.has(batch.multi) else batch.levels.back().get_faces()
			for placement: Transform3D in batch.transforms:
				individual_solids = individual_solids and solid_faces.has(placement * proxy)
		if rock_meshes.has(batch.multi):
			var material: ShaderMaterial = rock_meshes[batch.multi]
			rock_lods = rock_lods and batch.levels.size() == 3 \
					and material.get_shader_parameter("relief") == preload("res://assets/textures/shore_relief.png")
			var previous := 10000 * 3 + 1
			for mesh: ArrayMesh in batch.levels:
				var indices := mesh.surface_get_array_index_len(0)
				rock_lods = rock_lods and indices > 0 and indices < previous
				previous = indices
			rock_meshes.erase(batch.multi)
			if batch.multi.instance_count > 0:
				rock_lods = rock_lods and batch.level >= 0 and batch.multi.mesh == batch.levels[batch.level]
				if batch.level > 0:
					reduced_rocks += batch.multi.instance_count
		else:
			full_meshes = full_meshes and batch.levels.size() == 1 and batch.multi.mesh == source
		for transform: Transform3D in batch.transforms:
			var at := transform.origin
			var point := Vector2(at.x, at.z)
			clear = clear and not layout.plan.masked(point) and not layout.ramp.has_point(point)
	_check("outpost_and_ramp_clear", clear)
	_check("demo_source_props", full_meshes)
	_check("individual_prop_collisions", individual_solids)
	_check("survival_rock_lod", rock_lods and rock_meshes.is_empty() and reduced_rocks > 0)


func _give(kind: String) -> Node:
	var item: Node = bag.add_item(kind, state.body.body_center())
	_check("grant_" + kind, bag.collect_item(item))
	return item


func _empty() -> void:
	if not bag.carried.is_empty():
		_check("empty", bag.consume_items(bag.carried.duplicate()))


func _loose() -> int:
	var total := 0
	for item in bag.loose:
		if item.kind == "berry" and item != family.foraging.fruit and item != family.foraging.reserve:
			total += 1
	# Each independent roadside bush must retain its fruit throughout the
	# island quota test. Count releases, deaths and the fixture crop as before.
	var roadside: Dictionary = route.get_parent().valley_region.cover.harvest
	var laboratory := 3 if route.get_parent().pcg_plan.valley.mainland else 0
	return total - roadside.values().count("near") - laboratory


func _berries_on_branches(group: Dictionary) -> bool:
	var occupied := {}
	for item in bag.loose:
		if item.kind != "berry" or not item.freeze or not group.sockets.has(item.position):
			continue
		var socket: Vector3 = group.sockets[item.position]
		if occupied.has(socket) or not item.get_child(1).global_position.is_equal_approx(socket):
			return false
		occupied[socket] = true
	return occupied.size() == group.spots.size()


func _oil_plot() -> void:
	var oil: Dictionary = family.settings.oil_reaction
	var plot: RefCounted = garden.crops.plots.filter(func(p): return p.id == oil.habitat_id).front()
	var pair: Array = plot.items.duplicate()
	_check("oil_pair", pair.size() == 2 and pair[0] != pair[1] and pair[0].position != pair[1].position
			and plot.kinds == [oil.item_id, oil.item_id] and plot.visual.has_node("Harvest"))
	# The den may be viewed from either side. Walk toward world +X.
	var action := &"move_right" if root.get_camera_3d().global_basis.x.x > 0.0 else &"move_left"
	var reached := await _move(action, func() -> bool:
		return state.body.body_center().x >= plot.at.x - 0.45, 160)
	_check("oil_reached", reached and state.form_id == "primitive" and bag.collect_nearest())
	garden.crops.step(plot.period)
	_check("oil_partial", plot.items.size() == 1 and bag.carried.front() in pair and bag.collect_nearest())
	garden.crops.step(0.0)
	garden.crops.step(plot.period * 0.5)
	_check("oil_growing", plot.items.is_empty())
	garden.crops.step(plot.period * 0.5)
	_check("oil_regrown", plot.items.size() == 2 and plot.items[0] not in pair and plot.items[1] not in pair)
	state.water_learned = true
	await _gm_action("water")
	_check("oil_water", state.form_id == "water" and bag.carried.size() == 2)
	await _gm_action("primitive")
	_check("oil_return", state.form_id == "primitive" and pair[0] in bag.carried and pair[1] in bag.carried)
	_empty()
	state.spawn("water", state.checkpoint)
	await _ticks(40)


func _source_rules() -> void:
	var group: Dictionary = garden.crops.quotas.front()
	var far: Node
	for item in bag.loose:
		if item.kind == "berry" and group.sockets.has(item.position):
			far = item
			break
	var berry: Dictionary = family.catalog.items.berry
	var mesh: Mesh = bag.pickup_mesh("berry")
	var pod := route.get_node("Resonance")._fruit as MeshInstance3D
	_check("berry_views", far.model_id == berry.model_id and far.color == Color(berry.color)
			and family.foraging.fruit.model_id == far.model_id
			and far.get_child(1).mesh == mesh and family.foraging.fruit.get_child(1).mesh == mesh
			and pod.mesh == mesh and family._view._meal.mesh == mesh
			and mesh.surface_get_material(0).get_shader_parameter("catalog_color") == far.color
			and pod.material_override.get_shader_parameter("catalog_color") == far.color
			and pod.material_override.get_shader_parameter("extra_glow") > 0.0)
	_pickup_models()
	_check("berry_sockets", _berries_on_branches(group))
	_check("out_of_reach", not bag.collect_nearest() and _loose() == 6)
	var wild: RefCounted = garden.crops.plots.filter(func(p): return p.id == "fungi").front()
	var original: Node = wild.items.front()
	for i in bag.carry_slot_limit():
		_give("stone")
	_check("full_yield", not bag.collect_item(original))
	garden.crops.step(0.1)
	_check("unclaimed", wild.items.front() == original and wild.wait == 0.0)
	_empty()
	group.wait = 1.0
	_check("pick_far", bag.collect_item(far))
	_check("detach_socket", far.get_child(1).transform.is_equal_approx(Transform3D.IDENTITY))
	garden.crops.step(0.9)
	_check("quota_before", _loose() == 5)
	garden.crops.step(0.11)
	_check("quota_after", _loose() == 6 and group.wait == 12.0)
	_check("regrown_sockets", _berries_on_branches(group))
	_check("release", bag.release_last())
	garden.crops.refill()
	_check("released_counts", _loose() == 7)
	_check("recollect", bag.collect_item(far))
	# Leave a vacancy so ignoring a dropped berry would cause an extra refill.
	var shared: Node
	for item in bag.loose:
		if item.kind == "berry" and group.sockets.has(item.position):
			shared = item
			break
	_check("vacancy", bag.collect_item(shared) and bag.consume_items([shared]))
	bag.respawn()
	garden.crops.refill()
	_check("death_counts", _loose() == 6 and bag.carried.is_empty())
	_check("recollect_again", bag.collect_item(far))
	_empty()
	var source: Dictionary = family.catalog.habitats.patches.duplicate(true)
	source.id = "independent"
	source.renewal = "individual"
	source.anchors = [[3, 0, 3]]
	garden.crops.add_habitat(source, route.origin)
	garden.crops.refill()
	var plot: RefCounted = garden.crops.plots.back()
	_check("independent_quota", plot.items.size() == 3 and _loose() == 9)
	for item in bag.loose:
		if item.kind == "berry" and group.sockets.has(item.position):
			_check("take_shared", bag.collect_item(item))
			break
	_check("drop_independent", bag.collect_item(plot.items.front()) and bag.release_last())
	garden.crops.refill()
	_check("release_fills_vacancy", _loose() == 8)
	_empty()


func _check_grind_stroke(processing: RefCounted, batch: Dictionary) -> void:
	var stone: Node = batch.tools.front()
	var saved := []
	for item in batch.inputs:
		saved.append([item.motion.position, item.motion.velocity])
		item.motion.position = stone.motion.position + Vector3.RIGHT * (stone.radius + item.radius)
		item.motion.velocity = stone.motion.velocity
	_check("no_relative_grind", processing._grind_work(batch, 0.04, 0.02, 0.02) == 0.0)
	for item in batch.inputs:
		item.motion.velocity += Vector3.RIGHT
	# Three berries share one stroke of 0.011 m roll plus 0.020 m slip.
	_check("rolling_slip", is_equal_approx(processing._grind_work(batch, 0.04, 0.02, 0.02), 0.031))
	_check("travel_cap", is_equal_approx(processing._grind_work(batch, 0.01, 0.02, 0.02), 0.01))
	for i in batch.inputs.size():
		batch.inputs[i].motion.position = saved[i][0]
		batch.inputs[i].motion.velocity = saved[i][1]


func _batch_rules() -> void:
	var tech := route.get_node("Resonance")
	var a := _give("berry")
	var b := _give("berry")
	var observed := []
	var on_harvest := func(summary):
		observed.append(tech._cooldown > 0 and summary.used == 3 and bag.owns_items([bag.carried.back()]))
		if observed.size() == 1:
			tech._harvest_pod()
	bag.inventory_changed.connect(on_harvest)
	tech._harvest_pod()
	bag.inventory_changed.disconnect(on_harvest)
	_check("pod_committed_once", observed == [true] and bag.carried.size() == 3)
	var pod: Node = bag.carried.back()
	_check("pod", pod.delivery_pending and not a.delivery_pending)
	var processing: RefCounted = bag.processing
	processing.step(1.0)
	_check("no_tool", processing.recipe.is_empty())
	var stone := _give("stone")
	var grain := _give("grain")
	processing.step(0.016)
	_check("priority", processing.recipe == "pulp" and processing._batches.size() == 1)
	_check("stationary", processing.progress == 0.0)
	_check_grind_stroke(processing, processing._batches.front())
	var separate := []
	processing._batches.front().work = 0.5
	_check("unrelated", bag.store_last(separate, 2) and processing._batches.front().work == 0.5)
	_check("lost_tool", bag.store_last(separate, 2) and processing._batches.is_empty())
	_check("same_tool", bag.retrieve_last(separate))
	processing.step(0.016)
	_check("no_stale_work", processing.progress == 0.0)
	_check("restore_grain", bag.retrieve_last(separate) and bag.carried.has(grain))
	var before: Dictionary = bag.inventory_summary()
	changes = 0
	var ratio: float = bag.settings.capacity_ratio
	bag.settings.capacity_ratio = 0.001
	_check("no_room", not bag.transform_cargo([a, b, pod], "pulp", [stone]))
	bag.settings.capacity_ratio = ratio
	_check("no_dup", not bag.transform_cargo([a, a, pod], "pulp", [stone]))
	_check("no_change", changes == 0 and bag.inventory_summary() == before)
	_check("convert", bag.transform_cargo([a, b, pod], "pulp", [stone]) and changes == 1)
	var pulp: Node = bag.carried.back()
	_check("tool_stays", bag.carried.has(stone) and pulp.delivery_pending)
	_check("mill", bag.transform_cargo([grain], "flour", [stone]))
	_check("blend", bag.transform_cargo([pulp, bag.carried.back()], "mash"))
	_check("stored_credit", bag.store_last(separate, 1) and not tech._deliver())
	_check("delivery_once", bag.retrieve_last(separate) and tech._deliver()
			and tech.delivered and not tech._deliver())
	_empty()
	var chia := _give("chia_seed")
	processing.step(1.0)
	_check("partial_soak", processing.progress > 0.0)
	_check("remove_seed", bag.store_last(separate, 1))
	processing.step(4.0)
	_check("stored_seed", separate.front() == chia and chia.kind == "chia_seed")
	_give("chia_seed")
	processing.step(2.1)
	_check("replacement", bag.carried.back().kind == "chia_seed")
	bag.respawn()
	_check("cancel_death", processing._batches.is_empty())
	_check("retrieve", bag.retrieve_last(separate))
	_empty()
	# A new gel can join a mixing batch only on the next tick.
	_give("mycelium")
	_give("chia_seed")
	processing.step(3.1)
	_check("one_tick", bag.carried.back().kind == "gel" and processing._batches.is_empty())
	processing.step(0.016)
	_check("next_tick", processing.recipe == "substrate" and processing.progress == 0.0)
	var batch: Dictionary = processing._batches.front()
	var dt := 1.0 / 60.0
	_check("start_heading", processing._turn(batch, Vector2.RIGHT, dt) == 0.0)
	_check("slow_reset", processing._turn(batch, Vector2.RIGHT * 0.1, dt) == 0.0)
	_check("restart_opposite", processing._turn(batch, Vector2.LEFT, dt) == 0.0)
	var reversal: float = processing._turn(batch, Vector2.RIGHT, dt)
	_check("bounded_turn", reversal > 0.0 and reversal < batch.rule.required_work
			and is_equal_approx(processing._turn(batch, Vector2.LEFT, dt * 0.5), reversal * 0.5))
	_empty()


func _bowl_and_sac() -> void:
	var tech := route.get_node("Resonance")
	tech.delivered = false
	_give("fired_shell")
	family._use_bowl()
	var pulp := _give("pulp")
	pulp.delivery_pending = true
	family._use_bowl()
	_check("plain_pulp", family.bowl_ready and garden.nutrition == 30 and bag.carried.is_empty())
	_check("deposit_before_tick", tech.delivered and not pulp.delivery_pending and not tech._deliver())
	garden.refresh()
	_check("bowl_mesh", family._view._meal.mesh == bag.pickup_mesh("pulp"))
	_give("gel")
	_check("line", garden.build("gel_nest"))
	_give("gel")
	_check("upgrade", garden.build("nutrient_pool") and garden.nutrition == 30)
	_give("gel")
	_check("no_rebill", not garden.build("nutrient_pool") and bag.carried.size() == 1)
	_check("sac", garden.build("storage_sac"))
	var mash := _give("mash")
	mash.delivery_pending = true
	tech.delivered = false
	_check("overfill", not garden.pour() and garden.nutrition == 30 and bag.carried.has(mash))
	_check("rejected_credit", mash.delivery_pending and not tech.delivered)
	_empty()
	var child := preload("res://scripts/slime_forms/companion.gd").new()
	family.add_child(child)
	child.setup(state.checkpoint, 1.15, 0, family.settings.initial_limit)
	garden.feed(child, 1.2)
	garden.feed(child, 1.2)
	_check("partial_meal", is_equal_approx(child.volume, 1.2) and garden.nutrition == 25)
	child.queue_free()
	var stored := []
	for kind in ["berry", "stone", "berry"]:
		stored.append(_give(kind))
		changes = 0
		_check("store", bag.store_last(garden.storage, 3) and changes == 1 and bag.inventory_summary().mass_kg == 0.0)
	_give("stone")
	changes = 0
	_check("sac_full", not bag.store_last(garden.storage, 3) and changes == 0)
	for i in range(bag.carried.size(), bag.carry_slot_limit()):
		_give("stone")
	changes = 0
	_check("bag_full", not bag.retrieve_last(garden.storage) and changes == 0 and garden.storage == stored)
	_empty()
	garden.refresh()
	_check("stored_visual", garden._view._contents[0].mesh == stored[0].get_child(1).mesh)
	for i in 3:
		changes = 0
		_check("identity", bag.retrieve_last(garden.storage) and bag.carried.back() == stored.pop_back() and changes == 1)
	_empty()


func _bowl_boundary() -> void:
	var tech := route.get_node("Resonance")
	state.spawn("water", family._den + Vector3(-2.5, 0.5, -1.2))
	await _ticks(30)
	_check("bowl_edge", not family.at_den()
			and state.body.body_center().distance_to(family._bowl) < family.settings.bowl_reach_m)
	tech._cooldown = 0.0 # A new crop is available for this independent delivery case.
	tech._harvest_pod()
	_give("berry")
	await _press(&"bowl_interact")
	_check("unrelated_deposit", not tech.delivered and garden.nutrition == 35)
	var deposits := []
	var on_payment := func(_summary):
		deposits.append(tech.delivered and garden.nutrition == 45 and not garden.pour())
	bag.inventory_changed.connect(on_payment)
	await _press(&"bowl_interact")
	bag.inventory_changed.disconnect(on_payment)
	_check("settled_deposit", deposits == [true])
	_check("edge_delivery", tech.delivered and garden.nutrition == 45 and bag.carried.is_empty())


func _pickup_models() -> void:
	var counts := {"berry": 5008, "grain": 154752, "chia_seed": 129024,
			"mushroom": 7680, "mycelium": 309228}
	var tiles := []
	for kind in counts:
		var mesh := bag.pickup_mesh(kind) as ArrayMesh
		var radius: float = bag.settings.types[kind].radius_m
		_check("high_mesh_" + kind, mesh != null and mesh.get_surface_count() == 1
				and mesh.surface_get_array_index_len(0) == counts[kind] * 3
				and mesh.get_aabb().get_center().is_zero_approx()
				and is_equal_approx(mesh.get_aabb().get_longest_axis_size(), 2.0 * radius)
				and mesh.surface_get_material(0) is ShaderMaterial)
		if mesh == null:
			continue
		if counts[kind] > 100000:
			var imported := ImporterMesh.from_mesh(mesh)
			_check("pickup_lods_" + kind, imported.get_surface_lod_count(0) >= 2)
			if kind == "chia_seed":
				_check("chia_intermediate", imported.get_surface_lod_size(0, 0) >= 0.00149
						and imported.get_surface_lod_size(0, 0) < 0.004
						and imported.get_surface_lod_indices(0, 0).size() <= 16384 * 3)
		var source := mesh.surface_get_material(0) as ShaderMaterial
		var lit: ShaderMaterial = bag._pickup_light._material(source)
		_check("merged_light_" + kind, lit != null and lit != source and lit.next_pass == null
				and lit.shader.code.begins_with("#define PICKUP_LIGHT")
				and lit.get_shader_parameter("catalog_color") == source.get_shader_parameter("catalog_color")
				and lit == bag._pickup_light._material(source))
		tiles.append(mesh.get_meta("cargo_tile", 0))
	tiles.sort()
	_check("cargo_tiles", tiles == [1, 2, 3, 4, 5]
			and bag._cargo_material.get_shader_parameter("cargo_atlas") is Texture2D)
	for plot in garden.crops.plots:
		var species: Dictionary = family.catalog.habitats[plot.id]
		var model: Resource = family.catalog.plants[species.plant_id].plant_model
		var bush: bool = plot.primary == "berry"
		var plant: Node3D = plot.visual.get_node("Bush" if bush else "Heads")
		var detail: RefCounted = garden._view._detail
		var batched: bool = detail.query != null
		var driven: bool = plant.is_processing() != batched
		if batched:
			driven = driven and plant.batch == detail and garden._view.is_processing() \
					and plant._slot >= 0 and plant._slot < detail.members.size() \
					and detail.members[plant._slot] == plant and detail.levels[plant._slot] == plant.level
		_check("live_plant_" + plot.id, driven and plant.base.mesh == model.bases[plant.level])
		for item in plot.items:
			var view := item.get_child(1) as MeshInstance3D
			if bush:
				_check("wild_socket", item.freeze and item in bag.loose and view.mesh == bag.pickup_mesh("berry")
						and plant.items.any(func(socket): return view.global_position.is_equal_approx(
								socket.to_global(socket.mesh.get_aabb().get_center()))))
				continue
			var height: float = view.global_position.y + view.mesh.get_aabb().position.y - plot.at.y
			var seated := height > 0.07 and height <= 0.08001
			if plot.ground.is_valid():
				var p := view.global_position
				seated = is_equal_approx(height + plot.at.y, plot.ground.call(Vector2(p.x, p.z)))
			_check("plot_mesh_" + item.kind, view.mesh == bag.pickup_mesh(item.kind)
					and is_equal_approx(item.position.y - plot.at.y, 0.32)
					and seated)


func _fixture_crop() -> void:
	var tables := Catalog.read_tables()
	for row in tables.harvests:
		if row.id == "wild_fungi":
			row.outputs = {"mycelium": 1, "mushroom": 1}
	tables.plants.append({"id":"trial", "model_id":"plant_wheat", "harvest_id":"grain",
			"growth_seconds":1, "regrow_seconds":2})
	tables.habitats.append({"id":"trial", "plant_id":"trial", "renewal":"individual",
			"anchors":[[1, 0, 0], [2, 0, 0]]})
	var catalog := Catalog.new()
	_check("fixture", catalog.build(tables))
	var crops := preload("res://scripts/slime_forms/survival_crops.gd").new()
	crops._catalog = catalog.data
	crops._view = garden._view
	crops._bag = bag
	crops.add_habitat(catalog.data.habitats.trial, route.origin)
	var first: RefCounted = crops.plots[0]
	var second: RefCounted = crops.plots[1]
	var other: Node = second.items[0]
	var item: Node = first.items[0]
	_check("fixture_pick", bag.collect_item(item) and bag.store_last(garden.storage, 3))
	crops.step(0.01)
	crops.step(1.5)
	_check("empty", first.items.is_empty() and second.items[0] == other)
	crops.step(0.51)
	_check("regrown", first.items.size() == 1 and first.items[0] != item
			and second.items[0] == other and garden.storage[0] == item)
	var live_count: int = garden.crops._plots.count(garden.crops._plots.compile_query([&"plot_order"]))
	crops.add_habitat(catalog.data.habitats.fungi, route.origin)
	_check("independent catalog", crops._plots != garden.crops._plots and garden.crops._plots.count(
			garden.crops._plots.compile_query([&"plot_order"])) == live_count)
	var fungi: RefCounted = crops.plots.back()
	var heads: Node = fungi.visual.get_node("Heads")
	_check("primary_mesh", fungi.items[0].get_child(1).mesh == bag.pickup_mesh("mushroom")
			and heads.items.size() == 3 and heads.items[0].mesh == catalog.data.plants.fungi.plant_model.items[heads.level]
			and fungi.items[0].kind == "mushroom" and fungi.items[1].kind == "mycelium")
	_check("take_secondary", bag.collect_item(fungi.items[1]))
	crops.step(0.01)
	_check("primary_visible", heads.visible and fungi.items.size() == 1)
	_check("take_primary", bag.collect_item(fungi.items[0]))
	crops.step(0.01)
	_check("primary_hidden", not heads.visible and fungi.items.is_empty())
	_empty()
