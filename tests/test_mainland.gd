extends "res://tests/batch_case.gd"

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Waypost := preload("res://scripts/pcg/valley_waypost.gd")
const Routes := Rules.Valley.Routes
const Field := Rules.Valley.Field
const Laboratory := preload("res://scripts/pcg/mainland/nest.gd")
var passed := true
var previous_lip := Vector2.INF


func _check(ok: bool, message: String) -> void:
	if not ok:
		passed = false
		push_error(message)


func _initialize() -> void:
	_check_kit()
	for terrain in [2485, 76, 2026]:
		_survey(terrain)
	print("PASS_MAINLAND=", passed)
	_case_done(0 if passed else 1)


func _check_coasts(field: Field) -> void:
	# Cross the first open-sea waterline from both sides, outside the delta.
	# Use ungraded heights so roads and lots do not bias the comparison.
	for direction: int in [1, -1]:
		var grades := PackedFloat32Array()
		var depths := PackedFloat32Array()
		for z in range(155, 295, 2):
			var row := roundi(z / Field.PITCH) * Field.SIDE
			var start := row if direction > 0 else row + Field.SIDE - 1
			for step in range(1, Field.SIDE / 2):
				var i := start + direction * step
				if field.natural[i] < field.water_level:
					continue
				if step < 8:
					_check(false, "no space for shelf")
					break
				grades.append((field.natural[i + 4 * direction] - field.natural[i - 4 * direction]) / 4.0)
				var sea := i - 8 * direction
				depths.append(field.water_level - field.natural[sea])
				_check(field.beds[sea].x == field.heights[sea], "shore collision and bed agree")
				break
		_check(grades.size() == 70, "both coasts meet the ocean")
		if grades.is_empty():
			continue
		grades.sort()
		depths.sort()
		var median := grades.size() / 2
		if direction > 0:
			_check(grades[median] > 0.6 and depths[median] > 1.0, "exposed rock face and foot")
		else:
			_check(grades[median] > 0.03 and grades[median] < 0.14, "lee beach slope")
			_check(depths[median] < 0.7 and depths[-1] < 2.0, "no deep holes in lee shallows")


func _survey(terrain: int) -> void:
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "load legacy")
	var data := plan.draft()
	_check(not data.valley.has("mode"), "legacy remains implicit")
	data.valley.mode = "mainland"
	data.valley.terrain_seed = terrain
	_check(plan.parse(data), "select mainland")
	plan.lock(plan.regions[6])
	plan.valley.mainland.provider = Provider
	var ground := func(_x, _z): return 1.0
	if not plan.generate(ground, 0):
		_check(false, plan.valley.mainland.error)
		return
	var world := plan.valley
	var land := world.mainland
	_check_coasts(world.field)
	print("MAINLAND ", terrain, " lip=", land.cave.door, " rejected=", land.rejected)
	_check(previous_lip != land.cave.door, "geography varies")
	previous_lip = land.cave.door
	_check(not world.routes.access.has(-1), "ordinary spawn is not a trial")
	for lot in land.lots:
		for place in world.sites:
			_check(not place.bounds.intersects(lot.bounds), "no overlap with secular sites")
		for other in land.lots:
			_check(lot.id == other.id or not lot.bounds.intersects(other.bounds), "independent lots")
	_check(land.churches.size() == 2 and land.churches[0].frame.basis != land.churches[1].frame.basis, "two yaws")
	_check(is_equal_approx(land.profile.corona_center.y, 1.025 + Rules.Surface.LIFT + 35), "single lift")
	for site in land.churches:
		var door: Vector3 = site.frame * land.profile.lots[site.kind].door
		var at := Vector2(door.x, door.z)
		_check(is_equal_approx(world.field.height(at), door.y) and world.reserved(at), "flush reserved door")
		_check(world.routes.roads.any(func(line): return line[-1].is_equal_approx(at)), "road reaches door")
	var fork: Vector2 = world.routes.access[land.cave.id]
	_check_mileposts(world)
	var plots := Cover.forage(plan)
	_check(plots == Cover.forage(plan), "forage replay")
	for source in ["near", "chia"]:
		_check(plots.keys().any(func(at): return plots[at] == source and at.distance_to(fork) <= 10.01),
				"opening forage " + source)
	for at: Vector2 in plots:
		_check(not plan.masked(at, "flowers") and world.field.height(at) > world.field.water_level,
				"dry forage outside roads and lots")
	_check(plots.keys().any(func(at): return world.reserved(at) and not world.reserved(at, true)),
			"low plants in the protected vista")
	var choices := {}
	for line in world.routes.roads:
		if line[0] == fork and line[-1] != land.cave.door:
			choices[line[-1]] = true
		if line[-1] == fork:
			choices[line[0]] = true
	_check(choices.size() >= 2 and world.routes.jetty.is_finite(), "two destinations and lake shelter")
	_routes(world, fork)
	if terrain == 76:
		_check_survey(plan)
	var slope := 0.0
	for i in range(-29, 14):
		var point: Vector3 = land.cave.frame * Vector3(0, 0, i * 0.5)
		slope = maxf(slope, world.field.grade(Vector2(point.x, point.z)))
	print("CAVE max slope degrees=", rad_to_deg(atan(slope)), " choices=", choices)
	_check(slope <= 0.4, "exit within existing road survey grade")
	var copy := Rules.new()
	_check(copy.parse(JSON.parse_string(JSON.stringify(plan.draft(), "", true, true))), "round trip")
	copy.valley.mainland.provider = Provider
	copy.regions.reverse()
	_check(copy.generate(ground, 0) and copy.valley.mainland.lots == land.lots \
			and copy.valley.routes.reservations == world.routes.reservations \
			and copy.valley.routes.roads == world.routes.roads and copy.valley.field.heights == world.field.heights \
			and copy.valley.field.beds == world.field.beds, "replay with reversed input order")
	_check_laboratory(world, copy.valley)
	var old: Vector3 = land.churches[0].frame.origin
	var index := plan.add(Rect2(Vector2(old.x, old.z) - Vector2.ONE * 4, Vector2.ONE * 8))
	plan.regions[index].mode = "exclude"
	plan.regions[index].kind = "all"
	_check(plan.generate(ground, 0) and plan.valley.mainland.churches[0].frame.origin != old, "exclude church")
	_check(world.sites[0] == plan.valley.sites[0], "unrelated locked mill remains fixed")
	world = plan.valley
	plan.regions[index].rx = 500
	plan.regions[index].rz = 500
	_check(not plan.generate(ground, 0) and plan.valley == world and plan.draft() == world.mainland.accepted \
			and str(terrain) in world.mainland.error and "site=" in world.mainland.error, "reject and restore")
	if terrain == 2485:
		var impossible := Rules.Valley.Mainland.new()
		impossible.resolve_provider(terrain)
		impossible.profile = land.profile.duplicate(true)
		impossible.profile.corona_radius = 10000.0
		var site := impossible._choose(world, plan, "cave", impossible.CAVE_HALF, Vector3(0, 0, -15), Vector3(-48, 0, -25))
		_check(site.is_empty() and impossible.rejected.cave.has("sightline"), "reject impossible view")


func _check_kit() -> void:
	var minerals := preload("res://assets/textures/lab_minerals.res").get_image()
	_check(minerals.get_format() == Image.FORMAT_RGBA8 and minerals.get_mipmap_count() == 10,
			"four baked stone channels with full mip chain")
	var pixels := minerals.get_data()
	var response := preload("res://assets/textures/lab_stone_response.res").get_image()
	_check(response.get_format() == Image.FORMAT_RGBA8 and response.get_size() == minerals.get_size()
			and response.get_mipmap_count() == minerals.get_mipmap_count(), "stone response footprint")
	var coefficients := response.get_data()
	for level in range(minerals.get_mipmap_count() + 1):
		var i := minerals.get_mipmap_offset(level)
		var pigment := pixels[i] / 255.0
		var stain := pixels[i + 1] / 255.0
		var expected := [(1.28 * pigment + 0.7 * stain) / 1.98, (0.42 * pigment + 0.34 * stain) / 0.76,
				smoothstep(0.43, 0.68, stain + 0.34 * (pigment - 0.5)), smoothstep(0.39, 0.65, pigment)]
		for c in 4:
			_check(coefficients[i + c] == roundi(255 * expected[c]), "baked level %d channel %d" % [level, c])
	for channel in 4:
		var low := 255
		var high := 0
		for i in range(channel, minerals.get_mipmap_offset(1), 4 * 257):
			low = mini(low, pixels[i])
			high = maxi(high, pixels[i])
		_check(high - low > 20, "nonuniform mineral channel %d" % channel)
	var kit := Laboratory.KIT
	var modules := {}
	for item in kit.get_item_list():
		var id := kit.get_item_name(item)
		var mesh := kit.get_item_mesh(item)
		_check(not modules.has(id) and mesh.get_surface_count() == 1, "unique lab mesh " + id)
		modules[id] = mesh
		var arrays := mesh.surface_get_arrays(0)
		var count: int = arrays[Mesh.ARRAY_VERTEX].size()
		for channel in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
			_check(arrays[channel] != null and arrays[channel].size() == count, "lab finish channels " + id)
		_check(mesh.get_aabb().has_volume(), "closed lab part " + id)
	for id in Laboratory.GLASS:
		_check(modules.has(id), "transparent module " + id)
	if modules.has("crest"):
		_check(modules.crest.get_aabb().size.z > 0.05, "cast wall emblem has relief")


func _check_laboratory(world: RefCounted, replay: RefCounted) -> void:
	var preview := Laboratory.new()
	var play := Laboratory.new()
	preview.carve(world.mainland.cave, world.field, false)
	play.carve(replay.mainland.cave, replay.field, true)
	_check(preview._fixed.is_empty() and not play._fixed.is_empty(), "only play installs chamber contacts")
	_check(not preview._camera_pass.has(&"culture_bell") and play._camera_pass.has(&"culture_bell"),
			"glass contacts only in play")
	var bell_faces: PackedVector3Array = play._camera_pass[&"culture_bell"]
	_check(not bell_faces.is_empty() and bell_faces.size() <= 3 * 180, "low-poly glass contacts")
	_check_lab_budget(play)
	_check_lab_occlusion(play)
	_check_channel(play, world)
	_check(preview.pickups == play.pickups, "replay the harvest")
	_check(preview.modules.keys() == play.modules.keys(), "same Blender modules in both entries")
	for id in ["trestle", "balance", "padlock", "rim", "crest", "voussoir2", "step3",
			"culture_tray", "rear_seal", "culture_bell", "rolled_lip", "socket", "assay_head",
			"retort_cage", "retort_glass", "vent"]:
		_check(play.modules.has(id), "required lab module " + id)
	_check(play.modules.socket.poses.size() == 2, "paired instrument sockets")
	_check(play.modules.culture_bell.poses == play.modules.rolled_lip.poses
			and play.modules.culture_bell.mesh.get_aabb().size.y > 1.0, "full height culture glass and lip")
	var glass_tris := 0
	for id in ["culture_bell", "rolled_lip"]:
		glass_tris += play.modules[id].mesh.get_faces().size() / 3
	_check(glass_tris <= 3650, "baked glass triangle budget")
	_check(play.modules.retort_cage.poses == play.modules.retort_glass.poses, "ampoule seated in broken cage")
	for id in preview.modules:
		var visual: Dictionary = preview.modules[id]
		var installed: Dictionary = play.modules.get(id, {})
		_check(visual.mesh == installed.get("mesh") and visual.poses == installed.get("poses")
				and visual.tints == installed.get("tints"), "lab module replay " + id)
		for pose: Transform3D in visual.poses:
			_check(pose.is_finite() and pose.basis.determinant() > 0.0, "valid module transform " + id)
	_check(preview._groups.keys() == play._groups.keys(), "same chamber batches in both entries")
	for key in preview._groups:
		var batch: Dictionary = preview._groups[key]
		var other: Dictionary = play._groups.get(key, {})
		_check(batch.poses == other.get("poses") and batch.tints == other.get("tints"), "lab replay " + key)
	var gate: Vector3 = world.mainland.cave.frame * Vector3(Laboratory.GATE_X, 0, Laboratory.DRAIN_Z)
	_check(world.field.height(Vector2(gate.x, gate.z)) < world.field.water_level, "wet bed under the locked gate")
	for local: Vector2 in [Vector2(-6, Field.INLET_Z), Vector2(Field.INLET_X, Field.CROSSING_Z),
			Vector2(0, Field.CROSSING_Z), Vector2(Field.OUTLET_X, Field.CROSSING_Z)]:
		var point: Vector3 = world.mainland.cave.frame * Vector3(local.x, 0, local.y)
		_check(world.field.height(Vector2(point.x, point.z)) < world.field.water_level, "wet channel %s" % local)
	var crest: Vector3 = world.mainland.cave.frame * Vector3(0, 0, -Field.NEST_RUN)
	_check(absf(world.field.height(Vector2(crest.x, crest.z)) - world.field.water_level
			- 0.26 - Field.NEST_RISE) < Field.PITCH * 0.4, "stair crest follows the graded terrain")


func _check_lab_occlusion(play: Laboratory) -> void:
	var faces := play._room.affine_inverse() * play._occlusion_faces()
	# Check individual courses in room coordinates on every survey rotation.
	for ray: Array in [
			[Vector3(0, 1, 6), Vector3(0, 7, 6), true, "vault crown"],
			[Vector3(0, 1, 9), Vector3(0, -1, 9), true, "dry floor"],
			[Vector3(0, 1, 9), Vector3(0, 1, 15), true, "rear wall"],
			[Vector3(0, 3, -1), Vector3(0, 3, -3.8), true, "stair arch"],
			[Vector3(0, 1, 3), Vector3(0, 3.5, -8.5), false, "stairs"],
			[Vector3(2, 1, Laboratory.DRAIN_Z), Vector3(8, 1, Laboratory.DRAIN_Z), false, "sluice"],
			[Vector3(0, 1, Field.CROSSING_Z), Vector3(0, -1, Field.CROSSING_Z), false, "ford"]]:
		var blocked := false
		for i in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(ray[0], ray[1], faces[i], faces[i + 1], faces[i + 2]) != null:
				blocked = true
				break
		_check(blocked == ray[2], "lab occlusion " + ray[3])


func _check_channel(play: Laboratory, world: RefCounted) -> void:
	var inverse := play._room.affine_inverse()
	var spans: Array[AABB] = []
	# The terrain may be wet even when a separate collision deck seals the water.
	var top := Vector3(0, 0.2, Field.CROSSING_Z)
	for faces: PackedVector3Array in play._fixed.values():
		var local := inverse * faces
		for j in range(0, local.size(), 3):
			_check(Geometry3D.segment_intersects_triangle(top, top - Vector3.UP * 0.46,
					local[j], local[j + 1], local[j + 2]) == null, "no solid deck over the ford")
	for id: String in play.modules:
		if id != "backing" and not id.begins_with("floor"):
			continue
		var part: Dictionary = play.modules[id]
		for pose: Transform3D in part.poses:
			var bounds: AABB = (inverse * pose) * part.mesh.get_aabb()
			if id.begins_with("floor") and bounds.position.z > 0:
				for other in spans:
					_check(not bounds.intersects(other), "separate floor stones")
				spans.append(bounds)
			_check(not bounds.has_point(Vector3(0, -0.1, Field.CROSSING_Z)), "open crossing")
	var route := PackedVector2Array([Vector2(-5, Field.INLET_Z), Vector2(Field.INLET_X, Field.INLET_Z),
			Vector2(Field.INLET_X, Field.CROSSING_Z), Vector2(Field.OUTLET_X, Field.CROSSING_Z),
			Vector2(Field.OUTLET_X, Field.NEST_DRAIN_Z), Vector2(Laboratory.GATE_X, Field.NEST_DRAIN_Z)])
	for i in range(1, route.size()):
		for step in 41:
			var p := route[i - 1].lerp(route[i], step / 40.0)
			var at: Vector3 = world.mainland.cave.frame * Vector3(p.x, 0, p.y)
			_check(world.field.height(Vector2(at.x, at.z)) < world.field.water_level, "continuous bed %s" % p)
			for stone in spans:
				_check(not stone.has_point(Vector3(p.x, 0, p.y)), "open channel %s" % p)


func _check_lab_budget(play: Laboratory) -> void:
	var placed := 0
	var fixed := 0
	for faces: PackedVector3Array in play._fixed.values():
		fixed += faces.size() / 3
	for id: String in play.modules:
		var batch: Dictionary = play.modules[id]
		var triangles: int = batch.mesh.get_faces().size() / 3
		placed += triangles * batch.poses.size()
		var key := "stone" if id.begins_with("stone") else id
		if Laboratory.CONTACTS.has(key):
			var proxy: PackedVector3Array = batch.get("contacts", PackedVector3Array())
			_check(proxy.size() == Laboratory.CONTACTS[key].size() * 36, "contact boxes " + id)
			for i in range(0, proxy.size(), 3):
				var normal := (proxy[i+1] - proxy[i]).cross(proxy[i+2] - proxy[i])
				_check(normal.is_finite() and normal.length_squared() > 0.0, "valid contact " + id)
		elif batch.has("contacts"):
			_check(id == "backing" or id.begins_with("voussoir") or id.begins_with("crag"),
					"review full mesh collision " + id)
	print("LAB placed_triangles=", placed, " fixed_triangles=", fixed)
	_check(placed <= 285000 and fixed <= 7500, "assembled laboratory budget")


func _check_mileposts(world: Rules.Valley) -> void:
	_check(not world.routes.posts.is_empty(), "mainland includes distance signs")
	for post in world.routes.posts:
		var detail := world.stream("sign/%s" % post.at).randi()
		var preview := Waypost.new()
		var live := Waypost.new()
		preview.milepost(post, false, detail)
		live.milepost(post, true, detail)
		var forward := Vector3(post.dir.x, 0, post.dir.y)
		_check(live.frame.basis.x.is_equal_approx(forward), "milepost follows the road tangent")
		_check_surfaces(preview, live, 1.42)


## Normals split vertices at every bevel. Match edges by position so a
## missing cap or a collapsed inset is caught even at a hard seam.
func _check_surfaces(preview: Waypost, live: Waypost, half_width: float) -> void:
	_check(preview._fixed.is_empty() and live._fixed.size() == 1, "only the carved body collides in play")
	for part in ["carving", "ironwork", "panes"]:
		var mesh: ArrayMesh = live._shapes[part]
		var faces := mesh.get_faces()
		_check(not faces.is_empty() and faces == preview._shapes[part].get_faces(), "same waypost in F7 and play")
		if part == "carving":
			faces = Transform3D(Basis.from_scale(Waypost.WaypostMesh.STOCK), Vector3.ZERO) * faces
		var bounds := AABB(faces[0], Vector3.ZERO)
		var edges := {}
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			bounds = bounds.expand(a).expand(b).expand(c)
			_check(a.is_finite() and b.is_finite() and c.is_finite() \
					and (b - a).cross(c - a).length_squared() > 1e-14, "finite waypost triangle")
			for pair in [[a, b], [b, c], [c, a]]:
				pair.sort()
				edges[pair] = edges.get(pair, 0) + 1
		_check(bounds.position.x >= -half_width and bounds.end.x <= half_width, "inside the reserved shoulder")
		_check(edges.values().all(func(count): return count == 2), "closed waypost mesh " + part)


## Compare the indexed survey with world-space samples on the same graded
## terrain. Seed 76 includes the extended pier beyond the harbour bounds.
func _check_survey(plan: Rules) -> void:
	var field := plan.valley.field
	var sites := plan.valley.sites.duplicate()
	sites.append_array(plan.valley.mainland.lots)
	var routes := Routes.new()
	routes._land = field
	routes._survey(sites, plan.buildings)
	var grid := routes._grid
	for row in range(1, Routes.SIDE - 1):
		for col in range(1, Routes.SIDE - 1):
			var id := row * Routes.SIDE + col
			var at := Field.ORIGIN + Vector2(col, row) * Routes.STEP
			var y := field.height(at) - field.water_level
			var dry := y >= 0.44 and y <= 17.0 and field.grade(at) <= 0.4
			var allowed := dry and not Routes._occupied(at, sites, plan.buildings)
			if grid.has_point(id) != allowed:
				_check(false, "survey clearance at %s" % at)
				return
			if not allowed:
				continue
			var cost := 1.0 + field.grade(at) * 4.0 + maxf(0, 1.0 - y) + field.vegetation[Field.nearest(at)] * 0.3
			_check(is_equal_approx(grid.get_point_weight_scale(id), cost), "survey weight")
			for other: int in [id - 1, id - Routes.SIDE, id - Routes.SIDE - 1, id - Routes.SIDE + 1]:
				if not grid.has_point(other):
					continue
				var p := grid.get_point_position(other)
				var link := absf(field.height(p) - y - field.water_level) <= 0.35 * at.distance_to(p) \
						and field.height(at.lerp(p, 0.5)) > field.water_level + 0.3
				if grid.are_points_connected(id, other) != link:
					_check(false, "survey edge %s to %s" % [at, p])
					return


func _routes(world: Rules.Valley, fork: Vector2) -> void:
	var paths := world.routes
	var field := world.field
	var graph := AStar2D.new()
	var ids := {}
	for line in paths.roads:
		for i in line.size():
			var p := line[i]
			if not ids.has(p):
				ids[p] = ids.size()
				graph.add_point(ids[p], p)
			if i == 0:
				continue
			var a := line[i - 1]
			if a.distance_to(p) > Rules.Valley.Routes.LENGTH:
				_check(paths.bridges.any(func(span):
					var start := Vector2(span.start.x, span.start.z)
					var end := Vector2(span.end.x, span.end.z)
					return (start == a and end == p) or (start == p and end == a)), "span covers gap")
			else:
				for step in 5:
					_check(field.height(a.lerp(p, step * 0.25)) > field.water_level, "dry return lane")
			graph.connect_points(ids[a], ids[p], true)
	for target in [paths.landing, paths.spring, world.mainland.lots[0].door, world.mainland.lots[1].door]:
		var at: Vector2 = target
		_check(ids.has(at) and not graph.get_id_path(ids[fork], ids[at]).is_empty() \
				and not graph.get_id_path(ids[at], ids[fork]).is_empty(), "linked round trip %s" % at)
	var pier := preload("res://scripts/pcg/valley_waypost.gd").new()
	var origin := Vector3(paths.spring.x, field.height(paths.spring), paths.spring.y)
	pier.spring(origin, paths.jetty, field, false, world.stream("spring").randi())
	_check(not pier.weather_cover.is_empty() and field.height(paths.jetty) < field.water_level, "covered shelter over water")
