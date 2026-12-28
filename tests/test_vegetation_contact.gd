extends "res://tests/test_water_combat.gd"

const VegetationContact = preload("res://scripts/environment/vegetation_contact.gd")
const GroundScorch = preload("res://scripts/environment/ground_scorch.gd")
const HeatField = preload("res://scripts/slime_forms/heat_field.gd")
const State = VegetationContact.State


func _run() -> void:
	var entry := current_scene if current_scene else _start_play()
	await _ticks(5)
	var island := entry.get_node("Islet")
	var landscape: VegetationContact = island.get_node("SurvivalLandscape")
	var sounds := []
	landscape.child_entered_tree.connect(func(node): sounds.append(node.get_meta(&"cue", "")))
	var route: Node3D = island.course
	var state: Node3D = route.player_state
	var palm := _nearest(landscape, Vector3(-9.7, 1, 4.4), true)
	var grass := _nearest(landscape, Vector3(-6.4, 1, 6.25), false)
	var tuft := landscape.plants[grass]
	var tree := landscape.plants[palm]
	_check("flame_blades", _surface_sites(landscape, tuft, 0))
	_check("flame_roots_and_bark", _surface_sites(landscape, tree, 0))
	_check("flame_leaflets", _surface_sites(landscape, tree, 1))
	_check("vegetation_fire_cache", _fire_cache(landscape))
	_check("dry_grass_roots", tuft.batches[0].custom[tuft.indices[0]].b == 1.0
			and tree.batches[1].custom[tree.indices[1]].b == 0.0)
	var upright := tree.collider.transform
	var stem := tree.zones[2].end
	var across := upright.basis.z.normalized() * 0.32
	_check("trunk_solid", _solid(landscape, stem - across, stem + across))
	_check("land_only", not landscape.plants.is_empty() and landscape.plants.values().all(
			func(plant): return plant.state == State.DRY and plant.batches.size() == (2 if plant.palm else 1)))
	var submerged := 0
	for node in landscape.get_node("SeabedDetail").get_children():
		for batch in island.get_node("PropLod").batches:
			if node.multimesh == batch.multi:
				for placement: Transform3D in batch.transforms:
					submerged += 1
					if landscape.plants.has(placement.origin):
						_check("unexpected_seabed_plant", false)
	_check("seabed_excluded", submerged > 0)
	await _check_rules(island)
	_check_patches(island)
	_check_tree_front(island)
	# Use an open, grounded tuft for the trail, away from the lake rim.
	var trail := _nearest(landscape, Vector3(-7, 1, 7), false)
	state.spawn("primitive", trail + Vector3.UP * 0.54)
	await _ticks(30)
	_check("primitive_contact", landscape.plants[trail].state == State.DRY and state.body.body_is_grounded())
	var imprint: Vector4 = state._grass_history[state._grass_cursor - 1]
	var center: Vector3 = state.body.body_center()
	_check("grass_under_slime", Vector2(imprint.x, imprint.z).distance_to(Vector2(center.x, center.z)) < 0.1
			and absf(imprint.y - trail.y) < 0.2 and imprint.w >= state.body_radius("primitive", state.volume_ratio))
	state.spawn("fire", grass + Vector3.UP * 3.0)
	await _ticks(3)
	var cleared: bool = state.surface_contact().y > grass.y + 1.0 and not state._grass_history.is_empty()
	for sample_point: Vector4 in state._grass_history:
		cleared = cleared and sample_point == Vector4.ZERO
	_check("grass_respawn_clears_trail", cleared)
	# Replay takeoff with the last grounded imprint while the body is above the tips.
	state._grass_history.fill(imprint)
	state._update_grass()
	_check("grass_takeoff_keeps_trail", state._grass_history[state._grass_cursor - 2] == imprint
			and state._grass_history[state._grass_cursor - 1] == Vector4.ZERO)
	for tick in state._grass_history.size() - 1:
		state._update_grass()
	_check("grass_air_trail_expires", state._grass_history.count(Vector4.ZERO) == state._grass_history.size())
	_check("above_tips", tuft.state == State.DRY)
	state.spawn("fire", grass + Vector3.UP * 0.54)
	state.body.get_node("Flames").intensity = 0.0
	await _ticks(12)
	_check("passive_fire", tuft.state == State.BURNING and _render_state(tuft, State.BURNING))
	_check("brush_crackle", landscape._fire_sound.playing and sounds.count("brush_fire") == 1)
	if RenderingServer.get_rendering_device():
		_check("grass_flame_attachment", _attached(landscape, tuft))
		_check("terrain_mask", landscape.ground == island.get_node("SandPoint").material_override
				and landscape.ground.get_shader_parameter("scorch_map") is ImageTexture
				and _soot(landscape._fire_view._scorch, grass) > 0.95)
	var camera: Camera3D = route.camera
	camera.set_physics_process(false)
	camera.look_at_from_position(grass + Vector3(0, 2, 3), grass)
	camera.rotate_y(PI)
	await process_frame
	await process_frame
	_check("offscreen", not camera.is_position_in_frustum(grass) and _registered(tuft))
	var before: float = landscape._clock
	paused = true
	await _ticks(5)
	paused = false
	_check("pause", landscape._clock == before)
	state.water_learned = true
	state.spawn("water", grass + Vector3.UP * 0.54)
	await _ticks(15)
	_check("passive_extinguish", tuft.state == State.WET and state.water_amount == 0.0)
	if RenderingServer.get_rendering_device():
		_check("soot_after_water", _soot(landscape._fire_view._scorch, grass) > 0.95)
	camera.look_at_from_position(grass + Vector3(0, 2, 3), grass)
	await process_frame
	await process_frame
	_check("restored_wet", camera.is_position_in_frustum(grass) and _registered(tuft) and _render_state(tuft, State.WET))
	camera.set_physics_process(true)
	state.spawn("fire", grass + Vector3.UP * 0.54)
	await _ticks(12)
	_check("wet_resists_fire", tuft.state == State.WET)
	state.spawn("water", palm + Vector3(1.65, 0.56, 0))
	await _ticks(38)
	route.camera.arrive(palm + Vector3.RIGHT, palm)
	landscape.ignite(palm, palm, 0.01)
	_check("whole_palm", tree.state == State.BURNING and _render_state(tree, State.BURNING))
	await _attack(&"water_marble")
	await _ticks(25)
	_check("marble", tree.state == State.WET and _render_state(tree, State.WET))
	state.spawn("primitive", state.checkpoint)
	await _ticks(6)
	landscape.step(VegetationContact.WET_SECONDS + 0.1)
	_check("palm_drains", tree.state == State.DRY)
	state.spawn("water", palm + Vector3(1.65, 0.56, 0))
	await _ticks(38)
	route.camera.arrive(palm + Vector3.RIGHT, palm)
	landscape.ignite(palm, palm, 0.01)
	await _attack(&"water_whip")
	await _ticks(25)
	_check("whip", tree.state == State.WET)
	island.set_weather("rainy")
	# Rounding the count before dividing by the duration used to miss the
	# final placement for some island sizes, including a batch of 31.
	var shower := VegetationContact.new()
	island.add_child(shower)
	for i in 31:
		shower._rain_order.append(VegetationContact.Plant.new())
	shower.step(0.6)
	_check("rain_last_plant", shower._wet.size() == 31)
	shower.free()
	await _ticks(45)
	_check("rain_puts_out_fire", landscape._burning.is_empty() and landscape.plants.values().all(
			func(plant): return plant.state in [State.WET, State.CHARRED]))
	landscape.step(10.0)
	landscape.ignite(palm, palm, 0.01)
	_check("rain_keeps_wet", tree.state == State.WET)
	_check("rain_hush", not landscape._fire_sound.playing and sounds.has("snuff"))
	island.set_weather("sunset")
	landscape.step(5.9)
	_check("rain_stopped", tree.state == State.WET)
	landscape.step(0.2)
	_check("sun_drains", tree.state == State.DRY)
	_check("rescued_tree_stands", tree.collider.transform == upright and not tree.collider.disabled
			and tree.batches[0].transforms[tree.indices[0]] == upright)
	# Leave the tree itself untouched. The patch on its east side feeds the roots.
	state.spawn("fire", palm + Vector3(1.1, 0.62, -0.20))
	await _ticks(22)
	_check("grass_before_tree", not landscape._burning.is_empty() and tree.state == State.DRY)
	await _ticks(53)
	_check("island_grass_lights_tree", tree.state == State.BURNING and tree.first_zone == 0)
	if RenderingServer.get_rendering_device():
		_check("palm_flame_attachment", _attached(landscape, tree))
	landscape.step(3.1)
	_check("palm_lasts_longer", tree.state == State.BURNING)
	landscape.step(2.25)
	_check("crown_burns_back", tree.state == State.BURNING and tree.batches[1].custom[tree.indices[1]].a > 5.0
			and tree.collider.transform == upright and not tree.collider.disabled)
	landscape.step(0.75)
	_check("palm_charred", tree.state == State.CHARRED and _render_state(tree, State.CHARRED))
	var trunk := tree.batches[0]
	var index := tree.indices[0]
	var tilt := trunk.transforms[index].basis.y.normalized().y
	_check("tree_tipping", tilt > 0.5 and tilt < 1.0 and tree.collider.disabled)
	camera.set_physics_process(false)
	# At sunset the trunk is behind this camera but its long shadow
	# still crosses the view. Then turn away from both tree and shadow.
	camera.look_at_from_position(palm + Vector3(0, 2, 4), palm)
	camera.rotate_y(PI)
	await process_frame
	await process_frame
	_check("fall_shadow_visible", camera.is_position_behind(palm) and _registered(tree)
			and trunk.node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
	var sun: Vector3 = island.get_node("WeatherRig")._sun.global_basis.z
	var toward_sun := Vector3(sun.x, 0, sun.z).normalized()
	camera.look_at_from_position(palm + toward_sun * 4.0 + Vector3.UP * 2.0, palm + toward_sun * 8.0)
	await process_frame
	await process_frame
	_check("fall_offscreen", not camera.is_position_in_frustum(palm) and _registered(tree))
	landscape.step(1.5)
	await _ticks(3)
	var fallen := trunk.transforms[index]
	_check("tree_down", absf(fallen.basis.y.normalized().y) < 0.45 and not tree.collider.disabled
			and tree.collider.transform.is_equal_approx(fallen) and landscape._falling.is_empty())
	_check("old_trunk_clear", not _solid(landscape, stem - across, stem + across))
	_check("tree_sound", sounds.has("tree_fall") and sounds.count("brush_fire") == 1)
	var log_center := fallen * (upright.affine_inverse() * stem)
	_check("fallen_log_solid", _solid(landscape, log_center + Vector3.UP * 0.25, log_center))
	camera.look_at_from_position(palm + Vector3(0, 2, 4), palm)
	await process_frame
	await process_frame
	_check("fallen_after_cull", _registered(tree) and (fallen * trunk.levels[0].get_aabb()).has_point(log_center)
			and (DisplayServer.get_name() == "headless" or trunk.multi.get_instance_transform(index).is_equal_approx(fallen)))
	landscape.wet(palm, palm, 0.5)
	landscape.ignite(palm, palm, 0.5)
	landscape.step(8.0)
	_check("spent_log_stays", tree.state == State.CHARRED and trunk.transforms[index] == fallen)
	island.weather.inspect("wetness", 0.78)
	island.weather.inspect("cover", 0.67)
	island.strike_weather(island.camera.global_position + Vector3.RIGHT * 343.0)
	# This restart goes through the game's scene switch, outside the fixture loader.
	var fixture = get_meta(&"play_fixture") if has_meta(&"play_fixture") else null
	if fixture:
		fixture.finish_scene(Time.get_ticks_usec())
	var start := Time.get_ticks_msec()
	island._restart()
	await scene_changed
	if fixture:
		fixture.record_setup(start, 0)
	await _ticks(5)
	var fresh := current_scene.get_node("Islet/SurvivalLandscape") as VegetationContact
	var weather := current_scene.get_node("Islet/IslandWeather")
	_check("clean_weather", weather.state.wetness == 0.0 and weather.state.cover == 0.0
			and weather.state.pending.is_empty() and weather.state.events.is_empty()
			and root.get_node("WetnessState").get_wetness() == 0.0)
	_check("clean_ground", fresh.ground.get_shader_parameter("scorch_map") == null)
	_check("new_game_standing", fresh.plants[palm].collider.transform.is_equal_approx(upright))
	_check("new_game", fresh.plants.has(palm) and fresh.plants.has(grass) and fresh.plants.values().all(
			func(plant): return plant.state == State.DRY and _render_state(plant, State.DRY)))
	_case_done(0 if _passed else 1)


func _solid(landscape: Node3D, start: Vector3, end: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(start, end, PhysicsLayers.WORLD)
	var hit := landscape.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.get("collider") == landscape.get_node("PropCollision")


func _nearest(landscape: VegetationContact, point: Vector3, palm: bool) -> Vector3:
	var nearest := Vector3.INF
	for base in landscape.plants:
		var plant := landscape.plants[base]
		if plant.palm != palm or base.distance_to(point) >= nearest.distance_to(point):
			continue
		# Some tufts grow under logs or boulders. Test direct body contact on open grass.
		if not palm and _solid(landscape, base + Vector3.UP, plant.zones[0].start):
			continue
		nearest = base
	return nearest


func _surface_sites(land: VegetationContact, plant: VegetationContact.Plant, part: int) -> bool:
	var batch := plant.batches[part]
	var mesh := batch.levels[0]
	var placement := batch.transforms[plant.indices[part]]
	var joint := placement.affine_inverse() * plant.zones[-1].start
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var parts: Dictionary = mesh.get_meta(&"part_ranges")
	var covered := {}
	var stem := PackedVector3Array()
	# Rebuild the dense paths only for this geometry check. The runtime keeps
	# just the volume tips and the finished surface.
	var samples: Array[VegetationContact.FlameSites.Site] = []
	if part == 1:
		for frond: Vector2i in parts.frond:
			land._sites._frond(samples, frond, points, uv, joint)
	else:
		samples.append_array(land._sites.tips[mesh])
		if plant.palm:
			land._sites._bark(samples, parts.bark[0], points, uv, joint.y)
	for site in samples:
		var index := points.find(site.point)
		if index < 0:
			return false
		if part == 1:
			if site.zone != 4 or uv[index].x < 0.0 or site.leaflet != uv[index].x \
					or not is_equal_approx(site.reach, site.point.distance_to(joint)):
				return false
			for frond: Vector2i in parts.frond:
				if index >= frond.x and index < frond.x + frond.y:
					# Each frond needs a continuous path from its own joint.
					var previous: Vector3 = covered.get(frond.x, joint)
					if site.point.distance_to(previous) > 0.16:
						return false
					covered[frond.x] = site.point
					break
		elif plant.palm:
			var bark: Vector2i = parts.bark[0]
			if (site.zone > 0) != (index < bark.x + bark.y):
				return false
			if site.zone > 0:
				stem.append(site.point)
			covered[site.zone] = true
		else:
			if uv[index].x < 0.0 or site.zone != 0:
				return false
			covered[index] = true
	if part == 1:
		for frond: Vector2i in parts.frond:
			var end: Vector3 = covered.get(frond.x, joint)
			var extent := 0.0
			for k in range(frond.x, frond.x + frond.y):
				extent = maxf(extent, points[k].distance_to(joint))
			if end.distance_to(joint) < 0.75 * extent:
				return false
		return true
	# Check for gaps up the bark even when all three sections have a flame.
	for point in stem:
		if point.y < 0.15:
			continue
		var linked := false
		for other in stem:
			if other.y < point.y and point.distance_to(other) < 0.22:
				linked = true
				break
		if not linked:
			return false
	if plant.palm:
		return covered.has_all([0, 1, 2, 3])
	return covered.size() == 1 and _on_blades(mesh, land._sites.surfaces[mesh])


func _fire_cache(land: VegetationContact) -> bool:
	var copies := {}
	for plant in land.plants.values():
		var foliage: ArrayMesh = plant.batches[-1].levels[0]
		copies[foliage] = copies.get(foliage, 0) + 1
		if copies[foliage] > 1:
			continue
		var sheet := land._sites.surfaces[foliage]
		var parts: Dictionary = foliage.get_meta(&"part_ranges")
		if sheet.get_surface_count() != 1:
			return false
		if not plant.palm:
			if sheet.strips != mini(3, parts.blade.size()) or land._sites.tips[foliage].size() != 1 \
					or not _vertices_contain_tips(land, foliage) \
					or not _on_blades(foliage, sheet):
				return false
			continue
		var stem: ArrayMesh = plant.batches[0].levels[0]
		if land._sites.tips[stem].size() != 6:
			return false
		if sheet.strips != parts.frond.size() or land._sites.tips[foliage].size() != sheet.strips:
			return false
		if not _vertices_contain_tips(land, stem) or not _vertices_contain_tips(land, foliage):
			return false
	if copies.size() != land._sites.surfaces.size():
		return false
	for source in copies:
		if land._sites.surfaces[source].copies != copies[source]:
			return false
	return not copies.is_empty()


func _vertices_contain_tips(land: VegetationContact, source: ArrayMesh) -> bool:
	var vertices: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for site in land._sites.tips[source]:
		if not vertices.has(site.point):
			return false
	return true


func _on_blades(source: ArrayMesh, sheet: VegetationContact.FlameSites.FireSurfaceMesh) -> bool:
	var blades := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = blades[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = blades[Mesh.ARRAY_TEX_UV]
	var midrib := {}
	for k in vertices.size():
		if is_equal_approx(uv[k].y, 0.5):
			midrib[vertices[k]] = uv[k].x
	var strip := sheet.surface_get_arrays(0)
	var tips := {}
	for i in strip[Mesh.ARRAY_VERTEX].size():
		var point: Vector3 = strip[Mesh.ARRAY_VERTEX][i]
		var section: Vector2 = strip[Mesh.ARRAY_TEX_UV2][i]
		if not midrib.has(point) or section.y != 0.0 or section.x < 0.0:
			return false
		if section.x == 0.0 and strip[Mesh.ARRAY_TEX_UV][i].y != 0.0:
			return false
		if midrib[point] == 1.0 and section.x > 0.0:
			tips[point] = true
	return tips.size() == sheet.strips


func _attached(land: VegetationContact, plant: VegetationContact.Plant) -> bool:
	var multi := land._fire_view.multimesh
	var feet := PackedVector3Array()
	for slot in multi.visible_instance_count:
		var box := multi.get_instance_transform(slot)
		feet.append(box.origin - box.basis.y * 0.45)
	for part in plant.batches.size():
		var batch := plant.batches[part]
		var placement := batch.transforms[plant.indices[part]]
		if not plant.palm or part == 1:
			var source := batch.levels[0]
			var sheet := land._sites.surfaces[source]
			var batch_fire := land._fire_view._surfaces[source].multimesh
			var found := false
			for index in batch_fire.visible_instance_count:
				if batch_fire.get_instance_transform(index).is_equal_approx(placement):
					found = batch_fire.get_instance_custom_data(index).is_equal_approx(
							Color(plant.started, plant.lifetime, plant.first_zone, sheet.joint_height))
			if not found or batch_fire.mesh != sheet:
				return false
		for site in land._sites.tips[batch.levels[0]]:
			var point: Vector3 = site.point
			var expected := placement * point
			# Undoing the box offset can cross a rounding boundary by one float ULP.
			var slot := -1
			for i in feet.size():
				if feet[i].distance_to(expected) < 0.000001:
					slot = i
					break
			if slot < 0:
				return false
			var wind := multi.get_instance_color(slot)
			var timing := multi.get_instance_custom_data(slot)
			if not wind.is_equal_approx(Color(placement.origin.x, placement.origin.z, point.y, Vector2(point.x, point.z).length())):
				return false
			var delay := plant.delay(site.zone)
			if not timing.is_equal_approx(Color(plant.started + delay, plant.lifetime - delay, site.reach, site.leaflet)):
				return false
	return true


func _registered(plant: VegetationContact.Plant) -> bool:
	for i in plant.batches.size():
		var batch := plant.batches[i]
		if not batch.node.is_visible_in_tree() or plant.indices[i] >= batch.multi.instance_count \
				or batch.multi.visible_instance_count not in [-1, batch.multi.instance_count]:
			return false
	return true


func _render_state(plant: VegetationContact.Plant, state: int) -> bool:
	for part in plant.batches.size():
		var batch := plant.batches[part]
		var index := plant.indices[part]
		if batch.custom[index].g != state:
			return false
		if DisplayServer.get_name() != "headless" and batch.multi.get_instance_custom_data(index).g != state:
			return false
	return true


func _check_rules(island: Node3D) -> void:
	# A row of touching tufts followed by a gap. No generated scene or visible props.
	var row := VegetationContact.new()
	island.add_child(row)
	var origin := Vector3.UP * 20.0
	for x: float in [0.0, 0.36, 0.72, 1.08, 1.6]:
		row.add_plant(Transform3D(Basis.IDENTITY, origin + Vector3.RIGHT * x), {"arch": 0.2, "height": 0.26}, false)
	var plants := row.plants.values()
	var field := HeatField.new(island.course.catalog.oil_reaction)
	field.flame_contact = row.ignite
	field.add_segment(origin, origin, 0.05, field.settings.spark_heat)
	_check("spark_ignored", plants[0].state == State.DRY)
	field.add_flame(origin, origin, 0.05, field.settings.campfire_heat)
	_check("direct", plants[0].state == State.BURNING and plants[1].state == State.DRY)
	row.step(0.21)
	_check("slow_sparse_spread", plants[1].state == State.DRY)
	row.step(0.8)
	_check("one_hop", plants[1].state == State.BURNING and plants[2].state == State.DRY)
	var middle := origin + Vector3.RIGHT * 0.72
	row.wet(middle, middle, 0.01)
	row.step(1.01)
	_check("firebreak", plants[2].state == State.WET and plants[3].state == State.DRY)
	var far := origin + Vector3.RIGHT * 1.08
	row.ignite(far, far, 0.01)
	var contact := HeatField.new(field.settings)
	row.emit_heat(contact)
	contact.sample(root, origin, 0.1)
	_check("burning_contact", contact.power == field.settings.campfire_heat)
	row.ignite(origin, origin, 0.01)
	row.step(1.01)
	_check("gap", plants[3].state == State.BURNING and plants[4].state == State.DRY)
	_check("no_extension", plants[0].state == State.CHARRED and plants[1].state == State.BURNING)
	row.wet(origin, origin, 0.01)
	row.ignite(origin, origin, 0.01)
	_check("spent", plants[0].state == State.CHARRED)
	row.wet(middle, middle, 0.01)
	row.step(5.8)
	row.ignite(middle, middle, 0.01)
	_check("refresh", plants[2].state == State.WET)
	row.step(0.25)
	_check("dry_again", plants[2].state == State.DRY)
	row.ignite(middle, middle, 0.01)
	row.wet(middle, middle, 0.01)
	row.ignite(middle, middle, 0.01)
	_check("water_wins", plants[2].state == State.WET)
	row.free()

	var blocked := VegetationContact.new()
	island.add_child(blocked)
	for offset in [0.0, 0.26, 0.36]:
		blocked.add_plant(Transform3D(Basis.IDENTITY, origin + Vector3.RIGHT * offset),
				{"arch": 0.2, "height": 0.26}, false)
	var wall: Node3D = island.course.add_box("Barrier", origin + Vector3.RIGHT * 0.18,
			Vector3(0.06, 1, 1), Color.WHITE)
	await _ticks(2)
	var other := blocked.plants.values().back() as VegetationContact.Plant
	blocked.ignite(origin, origin, 0.01)
	_check("stone_divides_patch", blocked._burning.size() == 1)
	blocked.step(1.01)
	_check("stone_blocks", other.state == State.DRY)
	wall.queue_free()
	await _ticks(2)
	blocked.step(1.01)
	_check("opening_restores_spread", other.state == State.BURNING)
	blocked.free()


func _check_patches(island: Node3D) -> void:
	# The ignition touches just the first plant. Two more overlap it in a chain
	# within the patch radius. The next group must wait for the front to arrive.
	var row := VegetationContact.new()
	island.add_child(row)
	var origin := Vector3(0.83, 20.0, 0.0)
	for x: float in [0.0, 0.22, 0.44, 0.66, 0.88, 1.10, 1.32, 1.54]:
		row.add_plant(Transform3D(Basis.IDENTITY, origin + Vector3.RIGHT * x), {"arch": 0.2, "height": 0.26}, false)
	var plants := row.plants.values()
	var barrier := origin + Vector3.RIGHT * 1.10
	row.wet(barrier, barrier, 0.01)
	row.ignite(origin, origin, 0.01)
	_check("dense_patch", row._burning.size() == 3 and plants[2].state == State.BURNING)
	row.step(0.99)
	_check("bounded_front", plants[3].state == State.DRY)
	row.step(0.02)
	_check("next_patch", row._burning.size() == 5 and plants[4].state == State.BURNING)
	row.step(1.01)
	_check("wet_divides_patch", plants[5].state == State.WET and plants[6].state == State.DRY)
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://assets/shaders/environment/islet_sand.gdshader")
	var marks := GroundScorch.new(ground, row.plants)
	marks.draw(row._burning, row._clock, true)
	_check("connected_scorch", _soot(marks, origin) > 0.95 and _soot(marks, origin + Vector3.RIGHT * 0.33) > 0.90
			and _soot(marks, origin + Vector3.RIGHT * 1.54) == 0.0)
	row.wet(origin, origin, 0.24)
	marks.draw(row._burning, row._clock, true)
	var last := origin + Vector3.RIGHT * 0.88
	_check("wet_leaves_scorch", plants[0].state == State.WET and _soot(marks, origin) > 0.95)
	row.step(3.0)
	marks.draw(row._burning, row._clock, true)
	_check("spent_leaves_scorch", plants[4].state == State.CHARRED and _soot(marks, last) > 0.95)
	row.step(3.0)
	marks.draw(row._burning, row._clock, false)
	_check("local_fade", _soot(marks, origin) > 0.0 and _soot(marks, origin) < _soot(marks, last))
	row.step(2.2)
	marks.draw(row._burning, row._clock, false)
	_check("first_patch_clears", _soot(marks, origin) == 0.0 and _soot(marks, last) > 0.0)
	row.step(3.0)
	marks.draw(row._burning, row._clock, false)
	_check("ground_restored", marks._until.is_empty() and _soot(marks, last) == 0.0
			and plants[4].state == State.CHARRED and plants[0].state == State.DRY)
	row.free()


func _soot(marks: GroundScorch, point: Vector3) -> float:
	var uv := (Vector2(point.x, point.z) - marks._origin) * GroundScorch.PIXELS_PER_METRE
	return marks._image.get_pixelv(Vector2i(uv.floor())).r


func _check_tree_front(island: Node3D) -> void:
	var stand := VegetationContact.new()
	island.add_child(stand)
	var origin := Vector3.UP * 20.0
	var base := origin + Vector3.RIGHT * 0.60
	var shape := {"height": 1.8, "lean": 0.0, "bow": 0.0, "radius": 0.10, "span": 0.8, "root_span": 0.45}
	stand.add_plant(Transform3D(Basis.IDENTITY, origin), {"arch": 0.2, "height": 0.26}, false)
	stand.add_plant(Transform3D(Basis.IDENTITY, base), shape, true)
	var tree := stand.plants[base]
	var crown := tree.zones[-1].start
	var leaf := crown + Vector3.RIGHT * 0.42
	stand.ignite(origin, origin, 0.01)
	stand.step(0.98)
	_check("tree_waits", tree.state == State.DRY)
	stand.step(0.04)
	_check("roots_catch", tree.state == State.BURNING and tree.first_zone == 0)
	stand.step(1.6)
	var field := HeatField.new(island.course.catalog.oil_reaction)
	stand.emit_heat(field)
	field.sample(root, base, 0.01)
	_check("root_fire", field.power > 0.0)
	field.sample(root, leaf, 0.01)
	_check("crown_waits", field.power == 0.0)
	stand.step(0.25)
	var full := HeatField.new(field.settings)
	stand.emit_heat(full)
	full.sample(root, leaf, 0.01)
	_check("crown_catches", full.power > 0.0)
	stand.wet(base, base, 0.01)
	stand.step(6.1)
	stand.ignite(leaf, leaf, 0.01)
	var top := HeatField.new(field.settings)
	stand.emit_heat(top)
	top.sample(root, base, 0.01)
	_check("crown_first", tree.first_zone == 4 and top.power == 0.0)
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://assets/shaders/environment/islet_sand.gdshader")
	var marks := GroundScorch.new(ground, stand.plants)
	marks.draw(stand._burning, stand._clock, true)
	_check("no_scorch_under_crown", _soot(marks, base) == 0.0)
	stand.wet(crown, crown, 0.01)
	stand.step(2.0)
	_check("water_stops_climb", tree.state == State.WET and stand._burning.is_empty())
	stand.step(4.1)
	stand.ignite(leaf, leaf, 0.01)
	stand.step(1.81)
	marks.draw(stand._burning, stand._clock, true)
	_check("scorch_after_descent", _soot(marks, base) > 0.95)
	stand.free()
