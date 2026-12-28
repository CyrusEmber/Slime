extends RefCounted

## Inspection and play share rock LODs, placements and materials.
signal preview_cover_changed(boxes: Array[AABB])

const BeachPatch = preload("res://scripts/environment/beach_patch.gd")
const Seabed = preload("res://scripts/environment/islet_seabed.gd")
const Understory = preload("res://scripts/environment/island_understory.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const PropLod = preload("res://scripts/environment/prop_lod.gd")
const VegetationContact = preload("res://scripts/environment/vegetation_contact.gd")
const PoiRegions = preload("res://scripts/gen/poi_regions.gd")
const Kingdom = preload("res://scripts/gen/kingdom.gd")
const SHORE_MASK := 2
const SHELL_FOOTPRINT := 0.08

var _host: Node3D
var _settlement_cover: Array[AABB] = []
var _outer_cover: Array[AABB] = []
var _regions: Node3D
var _plants: VegetationContact
var _definitions: Dictionary
var _recipes := PropRecipes.new()
var _library: MaterialLibrary
var _seed: int
var _level: float
var _lod: PropLod
var _collision: StaticBody3D
var _plan: PoiRegions
var _ramp: Rect2
var _campfire: Rect2
var _preview: Node3D
var _draw_jobs: Array[Dictionary] = []
var _preview_index := 0
var _preview_buildings: Array[Dictionary] = []


func build(host: Node3D, environment: Dictionary, library: MaterialLibrary, layout := {}) -> bool:
	_host = host
	_library = library
	_seed = int(environment.beach_seed)
	_level = float(environment.water.level)
	var entries: Variant = JSON.parse_string(FileAccess.get_file_as_string(PropRecipes.CONFIG_PATH))
	var beach: Variant = JSON.parse_string(FileAccess.get_file_as_string(BeachPatch.CONFIG))
	if not entries is Dictionary or not beach is Dictionary:
		push_error("Expected island and beach prop recipe tables")
		return false
	for id: String in ["meadow", "reed", "tuft", "stone", "palm", "shell", "deadwood"]:
		if not entries.has(id):
			push_error("%s: missing recipe '%s'" % [PropRecipes.CONFIG_PATH, id])
			return false
	for id: String in beach:
		if entries.has(id):
			push_error("Duplicate island prop recipe '%s'" % id)
			return false
	entries.merge(beach)
	_recipes.native_grass = not layout.is_empty() and OS.get_environment("SLIME_GRASS_INDEX") != "0"
	if not _recipes.configure(entries, library):
		return false
	BeachPatch.bind_textures(library, _level)
	_lod = PropLod.new()
	_lod.name = "PropLod"
	host.add_child(_lod)
	_regions = host
	if not layout.is_empty():
		_plan = layout.plan
		_ramp = layout.ramp.grow(0.52)
		_campfire = layout.get("campfire", Rect2())
		_definitions = entries
		_plants = VegetationContact.new()
		_plants.lod = _lod
		_regions = _plants
		_regions.name = "SurvivalLandscape"
		_collision = StaticBody3D.new()
		_collision.collision_layer = PhysicsLayers.SOLID_WORLD
		_collision.name = "PropCollision"
		_regions.add_child(_collision)
	var center := Vector2(environment.palm_xz[0], environment.palm_xz[1])
	var samples := BeachPatch.scatter(host.height_at, center, _level, _seed, _recipes)
	# Share tuft meshes, but let the distant coast and the lake choose detail independently.
	var meadow := _meadow(environment, center)
	var shore: Array[Dictionary] = []
	var reef := _reef()
	for sample in _strandline(center, reef):
		if sample.asset == "meadow":
			sample.lod_group = "coast"
			meadow.append(sample)
		else:
			if sample.asset == "palm":
				sample.lod_group = "west" if sample.transform.origin.x < host.ORIGIN.x else "east"
			shore.append(sample)
	var ground: TriangleMesh = host.get_node("SandPoint").mesh.generate_triangle_mesh()
	_seat_shingle(shore, ground)
	var inland := Understory.new()
	inland.scatter(host, environment, ground, _coast_clear, entries.deadwood.shape)
	meadow.append_array(inland.reeds)
	var ready := (not samples.is_empty() and _attach("BeachPatch", samples)
			and _attach("Meadow", meadow)
			and _attach("Deadwood", inland.logs)
			and _attach_groups("Understory", inland.groups())
			and _attach("Strandline", shore)
			and _attach("Wall", _wall())
			and _attach("Reef", reef)
			and _attach("SeabedDetail", _seabed(), true))
	if _regions != host:
		if _plan and not _attach("NaturalPOI", _plan.samples):
			ready = false
		if not ready or not _attach("HabitatEdges", _habitat_edges(layout.habitats)):
			_draw_jobs.clear()
			_regions.free()
			_lod.free()
			return false
		host.add_child(_regions)
	if ready:
		await _publish_props(layout.get("scheduler"))
		var sand := library.get_material("islet_sand")
		BeachPatch.ground_contacts(sand, samples, _recipes)
		BeachPatch.bake_contacts(sand, inland.contacts, "inland")
	else:
		_draw_jobs.clear()
	return ready


func preview_regions(plan: PoiRegions) -> void:
	if not _host.generate_plan(plan, _level):
		return
	if _host.has_method("sync_valley"):
		_host.sync_valley(plan)
	if _preview == null:
		_preview = Node3D.new()
		_preview.name = "RegionPOI"
		_host.add_child(_preview)
		_preview_index = _lod.batches.size()
	_lod.reset_preview(_preview_index, plan.masked)
	var previous := _preview.get_node_or_null("NaturalPOI")
	if previous:
		previous.free()
	var changed := plan.buildings != _preview_buildings
	if changed:
		var cover: Array[AABB] = []
		for node in _preview.get_children():
			node.free()
		for site in plan.buildings:
			if site.kind == "kingdom":
				var city := Kingdom.new()
				city.name = "Kingdom%d" % site.region_id
				_preview.add_child(city)
				city.build_site(site, _library, _host.weather.state, false)
				cover.append_array(city.weather_cover)
				continue
			var village := PoiRegions.Outpost.new()
			_preview.add_child(village)
			village.preview(site.gate, site.kind == "city", _library, site.seed)
			cover.append_array(village.weather_cover)
		_preview_buildings = plan.buildings.duplicate()
		_settlement_cover = cover
	var remote: Array[AABB] = []
	if "valley_region" in _host and _host.valley_region:
		remote = _host.valley_region.weather_cover
	if changed or remote != _outer_cover:
		_outer_cover = remote.duplicate()
		preview_cover_changed.emit(_settlement_cover)
	_regions = _preview
	_attach("NaturalPOI", plan.samples)
	_publish_props(null)
	_regions = _host


func _attach(label: String, samples: Array[Dictionary], submerged := false) -> bool:
	# Exclude the deck before batching so visuals, collisions and reef contacts agree.
	if _collision != null:
		samples = samples.filter(func(sample: Dictionary) -> bool:
			var at: Vector3 = sample.transform.origin
			var point := Vector2(at.x, at.z)
			if _plan and label == "NaturalPOI":
				return not _reserved(point) and _host._terrace_distance(at.x, at.z) > 0.15
			return not _plan.masked(point))
	var trees: Array[Dictionary] = []
	if label == "NaturalPOI":
		var other: Array[Dictionary] = []
		for sample in samples:
			if sample.asset in ["oak", "pine", "cypress"]:
				trees.append(sample)
			else:
				other.append(sample)
		samples = other
	var groups := MeshBatch.group_placements(samples, _recipes, _library)
	if groups.is_empty() and not samples.is_empty():
		return false
	if groups.is_empty() and trees.is_empty():
		return true
	if _plants and not submerged:
		for sample in samples:
			var definition: Dictionary = _definitions[sample.asset]
			if definition.kind in ["grass", "palm"]:
				_plants.add_plant(sample.transform, definition.shape, definition.kind == "palm")
	if not _attach_groups(label, groups, submerged):
		return false
	return trees.is_empty() or MeshBatch.attach_trees(_regions.get_node(label), trees, _library,
			_collision != null, SHORE_MASK, _queue_draw)


func _attach_groups(label: String, groups: Array[Dictionary], submerged := false) -> bool:
	var region := Node3D.new()
	region.name = label
	_regions.add_child(region)
	var solid_count := 0
	var reef := PackedVector3Array()
	for group in groups:
		if _plan and label == "Understory":
			group.transforms = group.transforms.filter(func(pose: Transform3D) -> bool:
				return not _plan.masked(Vector2(pose.origin.x, pose.origin.z)))
			if group.transforms.is_empty():
				continue
		# Keep the original placement bounds and rigid contacts independent of render detail.
		var proxy_mesh: ArrayMesh = group.levels.back()
		if label == "Reef" and _host.has_node("Water"):
			var surface_faces := proxy_mesh.get_faces()
			for placement: Transform3D in group.transforms:
				reef.append_array(placement * surface_faces)
		if _collision != null and group.lod_role != "stone":
			group.levels = [group.mesh] as Array[ArrayMesh]
		var interactive: bool = _plants != null and not submerged and group.lod_role in ["grass", "trunk", "crown"]
		if group.lod_role == "grass":
			# Match Plant.show_front() on the first draw, before any water or fire contact.
			for i in group.custom_data.size():
				group.custom_data[i].b = 1.0
			group.has_custom_data = true
		elif interactive:
			group.has_custom_data = true
		_queue_draw(group, _attach_visual.bind(region, submerged, interactive))
		if interactive and group.lod_role == "trunk":
			# Each palm can fall independently. Share the local proxy mesh.
			var trunk := ConcavePolygonShape3D.new()
			trunk.set_faces(proxy_mesh.get_faces())
			for placement: Transform3D in group.transforms:
				var shape_node := CollisionShape3D.new()
				shape_node.shape = trunk
				shape_node.set_meta(&"surface_material", &"wood")
				shape_node.transform = placement
				_collision.add_child(shape_node)
				_plants.plants[placement.origin].collider = shape_node
		elif _collision != null and group.lod_role in ["stone", "deadwood"]:
			# Jolt tests soft vertices against every overlapping shape. Keep empty
			# stretches between props outside the individual collision bounds.
			var proxy := proxy_mesh.get_faces()
			for placement: Transform3D in group.transforms:
				var shape := ConcavePolygonShape3D.new()
				shape.set_faces(placement * proxy)
				var collider := CollisionShape3D.new()
				collider.name = label if solid_count == 0 else "%s_%d" % [label, solid_count]
				collider.shape = shape
				if group.lod_role == "stone":
					collider.set_meta(&"rain_bounds", placement * proxy_mesh.get_aabb())
				collider.set_meta(&"surface_material", &"wood" if group.lod_role == "deadwood" else &"rock")
				_collision.add_child(collider)
				solid_count += 1
	if not reef.is_empty():
		_host.include_reef_bed(reef)
	return true


func _queue_draw(group: Dictionary, draw: Callable) -> void:
	_draw_jobs.append({"group": group, "draw": draw})


func _publish_props(scheduler: Node) -> void:
	var rows: Array[PackedVector2Array] = []
	for job in _draw_jobs:
		var points := PackedVector2Array()
		for pose: Transform3D in job.group.transforms:
			points.append(Vector2(pose.origin.x, pose.origin.z))
		rows.append(points)
	var cells := MeshBatch.PropCells.new()
	if scheduler:
		scheduler.dispatch(&"prop_cells", cells.prepare.bind(rows, _host.ORIGIN, scheduler.cache_folder))
		await scheduler.take(&"prop_cells")
		_lod.cache_hit = cells.hit
	else:
		cells.prepare(rows, _host.ORIGIN, "")
	var start := Time.get_ticks_usec()
	for i in _draw_jobs.size():
		var job := _draw_jobs[i]
		for indices: Array in cells.groups[i]:
			job.draw.call(MeshBatch.PropCells.subset(job.group, indices))
			if scheduler and scheduler.batch_due(start):
				await scheduler.phase(&"prop_cells")
				start = Time.get_ticks_usec()
	_draw_jobs.clear()


func _attach_visual(group: Dictionary, region: Node3D, submerged: bool, interactive: bool) -> void:
	var label := str(region.name)
	var node := MeshBatch.build_group(group)
	if group.lod_role == "understory":
		preload("res://scripts/environment/survival_finish.gd").mark(node, "harvest")
	var shingle: bool = label == "Strandline" and group.lod_role in ["stone", "shell"]
	var cover: bool = shingle or group.lod_role in ["understory", "deadwood"]
	if not submerged and not cover and group.lod_role != "grass":
		node.layers |= SHORE_MASK
	var short_grass: bool = group.lod_role == "grass" and (_collision != null or label in ["Meadow", "NaturalPOI"])
	if cover or short_grass or (submerged and group.lod_group != "shelf"):
		# Small ground cover does not cast shadows. Large shelves still cast shadows.
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	region.add_child(node)
	if submerged:
		node.set_instance_shader_parameter(&"weather_submerged", 1.0)
	elif group.lod_role in ["grass", "trunk", "crown"]:
		node.extra_cull_margin = 0.24
	var batch := _lod.track(node, group)
	if interactive:
		var joint := _plants.bind_batch(batch, group.lod_role, group.material)
		if group.lod_role == "crown":
			node.set_instance_shader_parameter(&"crown_joint", joint)


func _stream(salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed ^ salt
	return rng


func _at(id: String, point: Vector2, yaw: float, scale: Vector3, variant: int,
		offset := -0.015) -> Dictionary:
	var origin := Vector3(point.x, _host.height_at(point.x, point.y) + offset, point.y)
	var basis := Basis(Vector3.UP, yaw).scaled_local(scale)
	return {"asset": id, "seed": variant, "transform": Transform3D(basis, origin)}


func _coastal_point(rng: RandomNumberGenerator, inner: float, outer: float) -> Vector2:
	var angle := rng.randf() * TAU
	var radial: Vector2 = Vector2.from_angle(angle) * _host.RADII * _host._coast_radius(angle)
	return _host._expand(_host.ORIGIN + radial * rng.randf_range(inner, outer))


func _tuft(rng: RandomNumberGenerator, point: Vector2, size: float) -> Dictionary:
	var sample := _at("meadow", point, rng.randf() * TAU, Vector3.ONE * size, rng.randi())
	var tone := rng.randf_range(0.88, 1.10)
	sample["tint"] = Color(tone * 1.03, tone, tone * 0.93)
	return sample


func _grass_patch(samples: Array[Dictionary], rng: RandomNumberGenerator, origin: Vector2,
		radii: Vector2, palm: Vector2, count: int, size: float, clearance: float) -> void:
	# A jittered spiral fills the middle without leaving rows. Vary the outline per patch.
	var phase := rng.randf() * TAU
	for i in count:
		var angle := i * 2.39996 + phase + rng.randf_range(-0.11, 0.11)
		var radius := sqrt((i + rng.randf()) / count)
		var rim := 0.77 + 0.12 * sin(3 * angle + phase) + 0.09 * cos(5 * angle)
		var point := origin + radii * Vector2.from_angle(angle) * radius * rim
		if point.distance_to(palm) <= clearance or _host.height_at(point.x, point.y) <= _level + 0.12:
			continue
		var taper := 1.0 - 0.42 * smoothstep(0.64, 1.0, radius)
		samples.append(_tuft(rng, point, size * taper * rng.randf_range(0.84, 1.19)))


func _meadow(environment: Dictionary, center: Vector2) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var rng := _stream(371)
	for patch: Array in environment.grass_patches:
		var radii := Vector2(patch[2], patch[3])
		_grass_patch(samples, rng, Vector2(patch[0], patch[1]), radii, center,
				int(50 * radii.x * radii.y), 1.12, 0.46)
	rng = _stream(4396)
	for group: Array in environment.flower_groups_xz:
		for i in rng.randi_range(1, 3):
			var pos := Vector2(group[0], group[1]) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.08, 0.38)
			if pos.distance_to(center) > 0.55 and _host.height_at(pos.x, pos.y) > _level:
				samples.append(_at("sedge", pos, rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.64, 1.05), 0))
	for location: Array in environment.land_stones_xz:
		var point := Vector2(location[0], location[1])
		var size := rng.randf_range(0.50, 0.78)
		samples.append(_at("boulder", point, rng.randf() * TAU, Vector3.ONE * size, rng.randi(), -0.045))
	return samples


func _strandline(center: Vector2, reef: Array[Dictionary]) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var rng := _stream(5261)
	var fringe := _stream(5262)
	for i in 105:
		var pos := _coastal_point(rng, 0.46, 0.94)
		if pos.distance_to(center) > 1.65 and _host.height_at(pos.x, pos.y) > _level + 0.07:
			# Keep the original candidate draws for the shells that follow. Only the largest
			# tufts seed a patch, with gaps of bare sand between colonies.
			var size := rng.randf_range(0.51, 0.92)
			var anchor := _tuft(rng, pos, size)
			if size > 0.79:
				samples.append(anchor)
				_grass_patch(samples, fringe, pos, Vector2(0.39, 0.26), center,
						fringe.randi_range(6, 10), size, 1.65)
	var capes: Array[Vector2] = []
	var occupied: Array[Vector3] = []
	for i in 26:
		var group := _coastal_point(rng, 0.77, 0.95)
		for j in rng.randi_range(2, 6):
			var p := group + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.03, 0.33)
			var yaw := rng.randf() * TAU
			var size := rng.randf_range(0.53, 1.28)
			if _claim_space(occupied, p, SHELL_FOOTPRINT * size):
				samples.append(_at("shell", p, yaw, Vector3.ONE * size, j))
		# Separate streams preserve the original candidates for later groups.
		var height: float = _host.height_at(group.x, group.y) - _level
		if height > 0.12 and height < 0.23 and _coast_clear(group, 3.0):
			if capes.any(func(at: Vector2) -> bool: return at.distance_to(group) < 8.0):
				continue
			capes.append(group)
			_headland(reef, group, _stream(9100 + i))
		elif height >= 0.23 and height < 0.38 and _coast_clear(group, 1.5):
			_shingle(samples, occupied, group, _stream(9200 + i))
	# A few palm stands along the dry coast. Keep the inspection palm and its sight lines clear.
	rng = _stream(824)
	var stands := PackedVector2Array()
	for attempt in 48:
		var point := _coastal_point(rng, 0.54, 0.76)
		if point.distance_to(center) < 5.0 or _host.height_at(point.x, point.y) < _level + 0.34:
			continue
		var spaced := true
		for other in stands:
			if point.distance_squared_to(other) < 16.0:
				spaced = false
				break
		if not spaced:
			continue
		stands.append(point)
		var yaw := -point.direction_to(_host.ORIGIN).angle()
		samples.append(_at("palm", point, yaw, Vector3.ONE * rng.randf_range(0.91, 1.24), stands.size(), -0.04))
		_grove(samples, point, center, _stream(9300 + attempt))
		for j in 6:
			var pos := point + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.30, 0.73)
			samples.append(_tuft(rng, pos, rng.randf_range(0.65, 1.05)))
		if stands.size() == 4:
			break
	# Reserve the playable terrace and its approaches without shifting any other RNG stream.
	if _collision == null:
		return samples
	return samples.filter(func(sample: Dictionary) -> bool:
		var at: Vector3 = sample.transform.origin
		return not _reserved(Vector2(at.x, at.z)) and (
				_host._terrace_distance(at.x, at.z) > (0.9 if sample.asset == "palm" else 0.15)))


func _coast_clear(point: Vector2, margin: float) -> bool:
	if _host._terrace_distance(point.x, point.y) < margin:
		return false
	return _collision == null or not (_ramp.grow(margin).has_point(point) or _campfire.grow(margin).has_point(point))


func _seaward(point: Vector2) -> Vector2:
	# The western stretch bends the shoreline, so use the local grade instead of a radial.
	var down := Vector2(
			_host.height_at(point.x - 0.15, point.y) - _host.height_at(point.x + 0.15, point.y),
			_host.height_at(point.x, point.y - 0.15) - _host.height_at(point.x, point.y + 0.15))
	return down.normalized() if not down.is_zero_approx() else _host.ORIGIN.direction_to(point)


func _grove(samples: Array[Dictionary], point: Vector2, center: Vector2, rng: RandomNumberGenerator) -> void:
	var sea := _seaward(point)
	var along := sea.orthogonal() * (-1.0 if rng.randf() < 0.5 else 1.0)
	# Stagger two generations along the slope, leaving the inland approach open.
	var neighbours := 2 if _host.height_at(point.x, point.y) > _level + 0.70 else 1
	for i in neighbours:
		var offset := along * rng.randf_range(1.35, 1.83) + sea * rng.randf_range(0.35, 1.05)
		if i == 1:
			offset = -along * rng.randf_range(0.78, 1.24) - sea * rng.randf_range(0.05, 0.61)
		var pos := point + offset
		if (pos.distance_to(center) < 3.6 or not _coast_clear(pos, 1.35)
				or _host.height_at(pos.x, pos.y) < _level + 0.32):
			continue
		var size := (0.97 - 0.36 * i) * rng.randf_range(0.90, 1.10)
		var yaw := -offset.angle() + rng.randf_range(-0.42, 0.42)
		samples.append(_at("palm", pos, yaw, Vector3.ONE * size, rng.randi(), -0.045))
		# Keep small, partly buried stones between the exposed roots.
		var foot := point + offset * 0.52
		for j in 2:
			var at := foot + sea.rotated(rng.randf_range(-0.7, 0.7)) * (0.36 * j)
			var width := rng.randf_range(0.38, 0.54) * size / (1.0 + j)
			samples.append(_at("boulder", at, yaw + j, Vector3(width, width * 0.76, width), rng.randi()))


func _headland(reef: Array[Dictionary], point: Vector2, rng: RandomNumberGenerator) -> void:
	var strike := _seaward(point).rotated(rng.randf_range(-0.42, 0.42))
	var along := strike.orthogonal()
	var scale := rng.randf_range(0.86, 1.20)
	var yaw := -along.angle()
	var crown := point + strike * 0.42
	# Route the broken ridge through the reef batch so water and collision see the same shelf.
	var rise := rng.randf_range(1.06, 1.86)
	reef.append(_at("fault", crown, yaw, Vector3(1.78, rise, 1.35) * scale, rng.randi(), -0.12))
	reef.append(_at("terrace", crown - strike * (0.52 * scale) - along * 0.39, yaw + 0.16,
			Vector3(1.43, 1.22, 1.18) * scale, rng.randi(), -0.10))
	for i in 3:
		var t := float(i) / 2.0
		var side := (1.0 if i % 2 == 0 else -1.0) * rng.randf_range(0.48, 1.23)
		var pos := crown + (strike * (1.74 * t - 0.12) + along * side) * scale
		var width := rng.randf_range(0.68, 1.15) * scale * (1.0 - 0.58 * t)
		reef.append(_at("boulder", pos, yaw + rng.randf_range(-0.64, 0.64),
				Vector3(1.0, rng.randf_range(0.47, 0.92), 0.82) * width, rng.randi(), -0.09 * width))


func _claim_space(occupied: Array[Vector3], pos: Vector2, width: float) -> bool:
	# Store the footprint diameter in y. Shells from neighbouring groups can overlap.
	for other in occupied:
		if Vector2(other.x, other.z).distance_to(pos) < (other.y + width) * 0.5:
			return false
	occupied.append(Vector3(pos.x, width, pos.y))
	return true


func _shingle(samples: Array[Dictionary], occupied: Array[Vector3], point: Vector2,
		rng: RandomNumberGenerator) -> void:
	var sea := _seaward(point)
	var along := sea.orthogonal()
	var span := rng.randf_range(0.78, 1.20)
	# A bowed strand of shells on the water side of the heavier, half-buried stones.
	for i in 24:
		var u := rng.randf_range(-1.0, 1.0)
		var stone := i < 5
		var cross := rng.randf_range(-0.19, 0.19) + 0.19 * u * u + (0.0 if stone else 0.20)
		var pos := point + along * (u * span) + sea * cross
		if _host.height_at(pos.x, pos.y) < _level + 0.08:
			continue
		var width := (rng.randf_range(0.11, 0.33) * (1.0 - 0.52 * absf(u))
				if stone else rng.randf_range(0.044, 0.13))
		if not _claim_space(occupied, pos, width):
			continue
		if stone:
			samples.append(_at("boulder", pos, -along.angle() + rng.randf_range(-0.7, 0.7),
					Vector3(1.0, 0.56, 0.80) * width, rng.randi()))
		else:
			samples.append(_at("shell", pos, rng.randf() * TAU, Vector3.ONE * (width / SHELL_FOOTPRINT), i))


func _seat_shingle(samples: Array[Dictionary], ground: TriangleMesh) -> void:
	# Sand facets can displace the surface by more than the relief of a shell.
	for sample in samples:
		if sample.asset not in ["shell", "boulder"]:
			continue
		var tr: Transform3D = sample.transform
		var hit := ground.intersect_segment(tr.origin + Vector3.UP, tr.origin + Vector3.DOWN)
		if not hit.is_empty():
			tr.origin = hit.position
			if sample.asset == "boulder":
				tr.origin.y -= 0.10 * tr.basis.x.length()
			tr.basis = Basis(Quaternion(Vector3.UP, hit.normal)) * tr.basis
			sample.transform = tr


func _reserved(point: Vector2) -> bool:
	return _ramp.has_point(point) or _campfire.has_point(point)


func _habitat_edges(habitats: Dictionary) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var origin := Vector2(_host._terrace.x, _host._terrace.z)
	for habitat: Dictionary in habitats.values():
		# Preserve the approach to the crop. Only short vegetation grows inside the route.
		var rng := _stream(habitat.id.hash())
		for anchor: Array in habitat.anchors:
			var root := origin + Vector2(anchor[0], anchor[2])
			var outward := (root - origin).normalized()
			for i in 4:
				var dir := outward.rotated(rng.randf_range(-1.85, 1.85))
				var spot := root + dir * rng.randf_range(0.66, 1.14)
				for j in rng.randi_range(5, 10):
					var at := spot + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.02, 0.26)
					if _reserved(at) or at.distance_to(root) <= 0.55 or _host.height_at(at.x, at.y) <= _level + 0.18:
						continue
					var tuft := _tuft(rng, at, rng.randf_range(0.42, 0.93))
					# Approaching a crop should not promote the grass around all the other plots.
					tuft["lod_group"] = habitat.id
					samples.append(tuft)
	# Plant the east and west lips of the plateau. Keep the gate and den approaches clear.
	for side in [-1, 1]:
		var rng := _stream(719 + side)
		var edge: Vector2 = origin + _host.TERRACE_OFFSET
		edge.x += (_host.TERRACE_HALF.x + 1.0) * side
		var start := samples.size()
		for i in 4:
			var center := edge + Vector2(rng.randf_range(-0.1, 0.5) * side,
					(float(i) - 1.5) * 3.15 + rng.randf_range(-0.65, 0.65))
			if _reserved(center) or _host.height_at(center.x, center.y) < _level + 0.32:
				continue
			var size := rng.randf_range(0.92, 1.34)
			samples.append(_at("palm", center, rng.randf() * TAU, Vector3.ONE * size, rng.randi(), -0.05))
			for j in 13:
				var ring := Vector2.from_angle(rng.randf() * TAU)
				var point := center + ring * rng.randf_range(0.32, 0.85)
				if _reserved(point) or _host.height_at(point.x, point.y) <= _level + 0.10:
					continue
				if j < 2 and _host._terrace_distance(point.x, point.y) > 0.72:
					var width := rng.randf_range(0.54, 1.05)
					samples.append(_at("boulder", point, ring.angle(), Vector3.ONE * width, rng.randi(), -0.08))
				else:
					samples.append(_tuft(rng, point, rng.randf_range(0.72, 1.18)))
		for i in range(start, samples.size()):
			samples[i]["lod_group"] = side
	return samples


func _wall() -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var rng := _stream(226)
	_host.each_wall_stone(rng, func(center: Vector3, yaw: float, size: Vector3) -> void:
		var point := Vector2(center.x, center.z)
		var base: float = center.y - _host.height_at(point.x, point.y) - 0.44 * size.y
		samples.append(_at("stone", point, yaw, size * Vector3(1.10, 1.15, 1.0), rng.randi(), base)))
	return samples


func _reef() -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var rng := _stream(1327)
	for center: Vector2 in _host.REEFS:
		for offset: Vector2 in _host.REEF_OFFSETS:
			var point: Vector2 = _host.scale_point(center) + offset
			var size := rng.randf_range(0.76, 1.14)
			samples.append(_at("boulder", point, rng.randf() * TAU, Vector3.ONE * size, rng.randi(), -0.065))
	for cluster: Vector2 in _host.HEADLANDS:
		for i in 5:
			var point: Vector2 = _host.scale_point(cluster) + Vector2.from_angle(i * 2.4) * sqrt(i) * 0.49
			var height: float = _level - _host.height_at(point.x, point.y) + maxf(0.06, 0.97 - sqrt(i) * 0.43)
			var scale := Vector3(rng.randf_range(0.93, 1.36), maxf(0.4, height * 1.52), rng.randf_range(0.86, 1.3))
			samples.append(_at("fault" if i == 0 else "boulder", point, rng.randf() * TAU, scale, rng.randi(), -0.07))
	return samples


func _seabed() -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var rng := _stream(30319)
	for bed in Seabed.OUTCROPS:
		var center: Vector2 = _host.scale_point(bed[0])
		var radii: Vector2 = bed[1]
		var angle: float = bed[2]
		var scale := Vector3(radii.x * 1.85, rng.randf_range(0.13, 0.24), radii.y * 1.75)
		# Large shelves and loose fragments share a mesh, but need independent LOD cuts.
		var shelf := _at("stone", center, -angle, scale, rng.randi(), -0.045)
		shelf["lod_group"] = "shelf"
		samples.append(shelf)
		var direction := Vector2.from_angle(rng.randf() * TAU)
		for i in rng.randi_range(9, 19):
			var offset := direction + Vector2.from_angle(rng.randf()*TAU) * rng.randf_range(0.15, 0.94)
			var point := center + (offset * radii).rotated(angle)
			if _host.height_at(point.x, point.y) < _level - 0.15:
				var size := rng.randf_range(0.075, 0.26)
				var axes := Vector3(size, size * 0.48, size * rng.randf_range(0.6, 1.1))
				samples.append(_at("stone", point, rng.randf()*TAU, axes, rng.randi(), -0.01))
		for i in rng.randi_range(4, 9):
			var edge := Vector2.from_angle(rng.randf()*TAU) * radii * rng.randf_range(1.12, 1.50)
			var point := center + edge.rotated(angle)
			var depth: float = _level - _host.height_at(point.x, point.y)
			if depth > 0.22:
				var axes := Vector3(0.55, minf(1.16, (depth - 0.09) / 0.31), 0.58)
				var shoot := _at("tuft", point, -angle, axes, rng.randi())
				shoot["tint"] = Color(0.65, 0.79, 0.73)
				samples.append(shoot)
	return samples
