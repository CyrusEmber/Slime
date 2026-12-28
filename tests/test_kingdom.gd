extends SceneTree

const Rules = preload("res://scripts/gen/poi_regions.gd")
const Kingdom = preload("res://scripts/gen/kingdom.gd")
const Motion = preload("res://scripts/gen/kingdom_motion.gd")
const Tour = preload("res://scripts/entry/kingdom_tour.gd")
const ISLAND = preload("res://scenes/pcg_test.tscn")
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if not condition:
		_passed = false
		push_error("Kingdom: " + label)


func _run() -> void:
	_regions()
	_geometry()
	# The camp junction used to grow a tall tuft between the wheel ruts.
	var junction := Kingdom.Surface.new()
	junction.build(1625110800)
	_streets(junction)
	await _tour()
	print("PASS_KINGDOM=", _passed)
	quit(0 if _passed else 1)


func _regions() -> void:
	var plan := Rules.new()
	_check(plan.read_file("res://tests/poi_regions.json"), "example plan")
	var dry := func(_x, _z): return 1.0
	var zone := plan.regions[0]
	zone.mode = "weighted"
	zone.other = "kingdom"
	zone.chance = 100
	zone.weight = 0
	plan.generate(dry, 0)
	_check(plan.buildings.size() == 1 and plan.buildings[0].kind == "kingdom", "weighted selection")
	var before := plan.buildings.duplicate(true)
	plan.lock(zone)
	plan.world_seed += 1
	plan.generate(dry, 0)
	_check(plan.buildings == before, "lock retains placement and detail seed")
	plan.lock(zone)
	plan.reroll(zone)
	plan.generate(dry, 0)
	_check(plan.buildings[0].seed != before[0].seed and plan.buildings[0].bounds == before[0].bounds,
			"reroll varies detail, never expands the city")
	var mask := plan.regions[4]
	mask.kind = "kingdom"
	mask.x = zone.x
	mask.z = zone.z
	plan.generate(dry, 0)
	_check(plan.buildings.is_empty() and plan.results[zone.id].blocked != "", "city exclusion")
	_check("kingdom" not in Rules.choices("gradient"), "buildings cannot be thinned")


func _geometry() -> void:
	var center: Vector3 = Rules.Outpost.DECK_CENTER
	var bounds: Rect2 = Rules.Outpost.footprint(Vector3.ZERO, 0.0).expand(Vector2(0, 1.7))
	bounds.position -= Vector2(center.x, center.z)
	for script in [Kingdom.Surface, Kingdom.Depths]:
		var kit = script.new()
		var replay = script.new()
		kit.build(173)
		replay.build(173)
		if script == Kingdom.Surface:
			_streets(kit)
		var extent := AABB()
		_check(not kit._groups.is_empty(), "generated geometry")
		for key in kit._groups:
			var group: Dictionary = kit._groups[key]
			_check(group.poses == replay._groups[key].poses and group.tints == replay._groups[key].tints,
					"repeatable " + key)
			# The dummy renderer loses MultiMesh bounds. Use the vertices of the
			# source mesh so even the rotated, faceted edge rocks are checked.
			var vertices: PackedVector3Array = group.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for pose: Transform3D in group.poses:
				for v: Vector3 in vertices:
					extent = extent.expand(pose * v)
		_check(Tour.MODEL_BOUNDS.encloses(extent), "gallery keeps the whole model")
		var low := Vector2(extent.position.x, extent.position.z) * Kingdom.MODEL_SCALE
		var high := Vector2(extent.end.x, extent.end.z) * Kingdom.MODEL_SCALE
		_check(bounds.encloses(Rect2(low, high - low)), "within reserved footprint %s / %s" % [extent, bounds])


func _streets(kit: Kingdom.Surface) -> void:
	var high := Kingdom.Surface.lane(kit.HIGH_STREET)
	var arch := Vector2(0, 9.1)
	_check(high.get_closest_point(arch).distance_to(arch) < 0.12, "road through arch")
	_check(high.get_closest_point(kit.FOUNTAIN).distance_to(kit.FOUNTAIN) > 1.92,
			"bend clears fountain basin")
	for points in [kit.APPROACH, kit.INN_LANE, kit.CART_LANE]:
		var junction: Vector2 = points[-1] if points == kit.APPROACH else points[0]
		_check(high.get_closest_point(junction).distance_to(junction) < 0.06, "connected street")
	var approach := Kingdom.Surface.lane(kit.APPROACH)
	var carving: Dictionary = kit._groups["outpost_wood_carving"]
	_check(carving.poses.size() == 1, "one carved sign on the approach")
	var sign_pose: Transform3D = carving.poses[0]
	var station := approach.get_closest_offset(kit.WAYPOST)
	var toward_gate := approach.sample_baked_with_rotation(station).x
	_check(sign_pose.basis.x.normalized().is_equal_approx(Vector3(toward_gate.x, 0, toward_gate.y)),
			"upper arrow follows the road toward the gate")
	_check(kit.solid_chunks().has(sign_pose * carving.mesh.get_faces()), "carved sign supplies collision")
	for junction: Vector2 in [kit.CAMP_PATH[0], kit.MILL_PATH[0]]:
		_check(approach.get_closest_point(junction).distance_to(junction) < 0.06, "connected country path")
	# This POI has no colliders. Probe both sides of the lane in the actual
	# instance frames so a rotated counter, cart or crate cannot close a turn.
	var samples := PackedVector3Array()
	for route in [kit.APPROACH, kit.HIGH_STREET, kit.INN_LANE, kit.CART_LANE, kit.MILL_PATH, kit.CAMP_PATH]:
		var curve := Kingdom.Surface.lane(route)
		var length := curve.get_baked_length()
		for step in ceili(length / 0.16) + 1:
			var pose := curve.sample_baked_with_rotation(minf(step * 0.16, length))
			for offset in [-0.33, 0, 0.33]:
				var p := pose * Vector2(0, offset)
				samples.append(Vector3(p.x, 0.36, p.y))
	for group: Dictionary in kit._groups.values():
		var model: AABB = group.mesh.get_aabb()
		for pose: Transform3D in group.poses:
			var box := pose * model
			if box.end.y < 0.36 or box.position.y > 1.51 or box.end.z < -1.1:
				continue
			var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
			for p in samples:
				if rect.has_point(Vector2(p.x, p.z)):
					var local := pose.affine_inverse()
					var a := local * p
					var b := local * (p + Vector3.UP * 1.15)
					# A box would close the path around the round base of the mill.
					if group.mesh is CylinderMesh:
						var axis := Geometry2D.get_closest_point_to_segment(Vector2.ZERO,
								Vector2(a.x, a.z), Vector2(b.x, b.z))
						if axis.length() > model.size.x * 0.5:
							continue
					var hit: Variant = model.intersects_segment(a, b)
					if hit != null:
						_check(false, "street blocked at %s by %s" % [p, pose.origin])
						return


func _activity(city: Kingdom) -> void:
	var motion := city._motion
	_check(motion.time > 0, "surface runs outside the editor")
	var first := {}
	var used := {}
	for joint in motion.joints:
		first[joint] = joint.pose
		_check(not joint.pieces.is_empty(), "joint carries visible parts")
		for piece in joint.pieces:
			var slot := [piece.mesh, piece.index]
			_check(piece.mesh != null and piece.index < piece.mesh.instance_count, "bound surface piece")
			_check(not used.has(slot), "one pivot per instance")
			used[slot] = true
	var still := motion.rotation
	motion.advance(0.53, 0.0)
	_check(motion.rotation == still, "calm air holds the sails")
	var active := {}
	var planted := {}
	var slip := 0.0
	# The headless dummy renderer returns identity for every MultiMesh slot.
	var read_instances := RenderingServer.get_rendering_device() != null
	# Sample both directions and both turns. Never count a lifted boot as planted.
	for i in 240:
		motion.advance(0.04, 2.8)
		for joint in motion.joints:
			if read_instances and i % 47 == 0:
				for piece in joint.pieces:
					var batch := city.get_node("Surface/" + piece.group) as MultiMeshInstance3D
					var drawn := batch.multimesh.get_instance_transform(piece.index)
					_check(drawn.is_equal_approx(joint.pose * piece.local),
							"rendered pose %s[%d]" % [piece.group, piece.index])
			if not joint.pose.is_equal_approx(first[joint]):
				active[joint.action] = true
			if joint.action == Motion.Action.BOOT:
				var at := joint.pose.origin
				var height := joint.inverse.affine_inverse().origin.y
				if not is_equal_approx(at.y, height):
					planted.erase(joint)
				elif planted.has(joint):
					slip = maxf(slip, at.distance_to(planted[joint]))
				else:
					planted[joint] = at
		_check(not planted.is_empty(), "a boot supports the load")
	_check(slip < 0.0001, "porter plants each step while walking and turning")
	for action in Motion.Action.values():
		_check(active.has(action), "motion for " + Motion.Action.keys()[action])
	if read_instances:
		print("PASS_KINGDOM_INSTANCES=", _passed)


func _inn_zoom(tour: Tour, viewport: SubViewport, camera: Camera3D) -> void:
	var site := Tour.VIEWS["外城区"].keys().find("酒馆")
	var wheel := InputEventMouseButton.new()
	wheel.position = Vector2(400, 380)
	wheel.pressed = true
	for resolution in [Vector2i(1024, 768), Vector2i(1280, 720)]:
		viewport.size = resolution
		await process_frame
		tour.show_site(2, site)
		var eye := camera.global_position
		var initial := camera.fov
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		for i in 8:
			viewport.push_input(wheel, true)
			_check(camera.global_position.is_equal_approx(eye), "inn zoom stays inside curtain")
		var wide := camera.fov
		_check(wide > initial, "inn zoom out")
		wheel.button_index = MOUSE_BUTTON_WHEEL_UP
		viewport.push_input(wheel, true)
		_check(camera.fov < wide, "inn zoom reverses immediately")
		tour.show_site(2, site)
		_check(is_equal_approx(camera.fov, initial), "reset inn lens")


func _gate_labels(city: Kingdom) -> void:
	var labels := city.get_node("Surface").find_children("*", "Label3D", false, false)
	_check(labels.size() == 4, "both gate sign arms have two faces")
	if labels.size() != 4:
		return
	var language := root.get_node("Language")
	var original := TranslationServer.get_locale()
	for locale in ["zh_CN", "en"]:
		language.set_language(locale, false)
		for side in 2:
			_check(labels[side].text == tr("%s  %d m") % [tr("南桥"), 7], "south bridge distance")
			_check(labels[2 + side].text == tr("%s  %d m") % [tr("城门"), 4], "gate distance")
	language.set_language(original, false)


func _tour() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var scene := ISLAND.instantiate()
	viewport.add_child(scene)
	var camera: Camera3D = scene.camera
	var pose := camera.transform
	var fov := camera.fov
	var far := camera.far
	var editor = scene._poi_editor
	editor.plan.read_file("res://tests/poi_regions.json")
	editor.plan.regions[0].kind = "kingdom"
	editor._refresh()
	editor.handle_key(KEY_P)
	editor._select(0)
	var city := scene.get_node("RegionPOI/Kingdom1") as Kingdom
	_check(city.get_child_count() == 1 and city.get_node("Surface").get_child_count() > 0, "lazy section")
	_gate_labels(city)
	_check(not city._lamps.is_empty(), "generated lanterns")
	scene.weather.set_review_hour(0.0)
	city._update_lamps()
	for lamp in city._lamps:
		_check(lamp.visible and lamp.light_energy > 0.0 and not lamp.shadow_enabled
				and lamp.light_bake_mode == Light3D.BAKE_DYNAMIC
				and lamp.distance_fade_enabled, "local night light")
	scene.weather.set_review_hour(12.0)
	city._update_lamps()
	_check(city._lamps.all(func(lamp): return not lamp.visible), "no midday lanterns")
	scene.weather.set_review_hour(18.0)
	city._update_lamps()
	_check(city.find_children("*", "CollisionObject3D", true, false).is_empty(), "preview only")
	editor._focus()
	var tour: Tour = editor._tour
	_check(tour.visible and not editor.visible, "enter preview")
	await process_frame
	await process_frame
	_activity(city)
	await _inn_zoom(tour, viewport, camera)
	tour.show_site(0, 0)
	for panel: Control in tour.get_children():
		_check(tour.get_rect().encloses(panel.get_rect()), "toolbar fits 720p")
	var view := camera.transform
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = Vector2(400, 380)
	wheel.pressed = true
	viewport.push_input(wheel, true)
	_check(not camera.transform.is_equal_approx(view), "zoom from the preview canvas")
	tour.show_site(0, 0)
	_check(camera.transform.is_equal_approx(view), "reset zoom")
	var alley := Tour.VIEWS["总览"].keys().find("晾衣巷")
	_check(alley >= 0, "street level stop")
	tour.show_site(0, alley)
	var eye := city.to_local(camera.global_position)
	_check(camera.far < far, "wall screens the island")
	for i in 8:
		var point := Tour.MODEL_BOUNDS.get_endpoint(i)
		var depth := -camera.basis.z.dot(point - eye) * Kingdom.MODEL_SCALE
		_check(depth <= camera.far + 0.001, "street view keeps corner %s" % point)
	var props := scene.get_node("PropLod") as Tour.PropLod
	var street := Vector3(-1, 2, 5)
	tour._clip_view(street, Vector3.BACK)
	_check(is_equal_approx(camera.far, far) and props.inspection_planes.size() == 2, "gate preserves island")
	for side: int in [-1, 1]:
		var gate := city.to_global(Vector3(side * 1.28, 1.5, 9.1))
		var jamb := city.to_global(Vector3(side * 2.5, 1.5, 9.1))
		var behind_stone := false
		for plane: Plane in props.inspection_planes:
			_check(not plane.is_point_over(gate), "whole passage inside view")
			behind_stone = behind_stone or plane.is_point_over(jamb)
		_check(behind_stone, "tower screens island props")
	for side: int in [-1, 1]:
		tour._clip_view(Vector3(0, 1.5, 6), Vector3(0.86 * side, 0, 0.5).normalized())
		_check(is_equal_approx(camera.far, far), "a sliver of the gate keeps the island")
	tour._clip_view(Vector3(-14.35, 1.18, 4.16), Vector3(-0.49, -0.62, 1.39).normalized())
	_check(camera.far < far and props.inspection_planes.is_empty(), "oblique wall screens island")
	tour._clip_view(street, Vector3.BACK)
	editor.handle_key(KEY_ESCAPE)
	_check(is_equal_approx(camera.far, far) and props.inspection_planes.is_empty(), "restore island visibility")
	editor._focus()
	var visits := 0
	for area in Tour.VIEWS.size():
		for site in Tour.VIEWS.values()[area].size():
			var underground: bool = Tour.VIEWS.keys()[area] == "地下"
			_check(tour._area == area and tour._site == site, "site navigation")
			_check(camera.transform.is_finite() and not camera.is_position_behind(city.to_global(tour._target)),
					"camera faces target")
			_check(city.get_node("Surface").visible != underground, "expose exactly one layer")
			if underground:
				_check(city.get_node("Depths").visible and city.get_node("Depths").get_child_count() > 1,
						"complete cutaway")
			if site > 0 and area > 0:
				visits += 1
			editor.handle_key(KEY_RIGHT)
	_check(visits == 21 and tour._area == 0 and tour._site == 0, "one circuit, all 21 sites")
	editor.handle_key(KEY_LEFT)
	var cut := city.get_node("Depths")
	_check(cut.visible, "backward to ruins")
	_check(city._lamps.all(func(lamp): return not lamp.is_visible_in_tree()), "no surface light in ruins")
	var stopped := city._motion.time
	await process_frame
	_check(city._motion.time == stopped, "cutaway pauses the surface")
	editor.handle_key(KEY_ESCAPE)
	_check(editor.visible and not tour.visible and not cut.visible and city.get_node("Surface").visible,
			"return to plan with no underground lights")
	await process_frame
	_check(city._motion.time > stopped, "returning to the plan resumes motion")
	editor.handle_key(KEY_P)
	_check(camera.transform.is_equal_approx(pose) and is_equal_approx(camera.fov, fov), "restore camera")
	editor.handle_key(KEY_P)
	editor._focus()
	tour.show_site(4, 1)
	_check(cut == city.get_node("Depths"), "reuse across visits")
	_check(not editor.handle_key(KEY_2) and not tour.visible and not cut.visible, "return to camera shortcuts")
	viewport.free()
