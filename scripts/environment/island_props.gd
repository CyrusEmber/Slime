extends RefCounted

## Inspection and play share rock LODs, placements and materials.
const BeachPatch = preload("res://scripts/environment/beach_patch.gd")
const Seabed = preload("res://scripts/environment/islet_seabed.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const PropLod = preload("res://scripts/environment/prop_lod.gd")
const VegetationContact = preload("res://scripts/environment/vegetation_contact.gd")
const SHORE_MASK := 2

var _host: Node3D
var _regions: Node3D
var _plants: VegetationContact
var _definitions: Dictionary
var _recipes := PropRecipes.new()
var _library: MaterialLibrary
var _seed: int
var _level: float
var _lod: PropLod
var _collision: StaticBody3D
var _outpost: Rect2
var _ramp: Rect2
var _campfire: Rect2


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
	for id: String in ["tuft", "stone", "palm", "shell"]:
		if not entries.has(id):
			push_error("%s: missing recipe '%s'" % [PropRecipes.CONFIG_PATH, id])
			return false
	for id: String in beach:
		if entries.has(id):
			push_error("Duplicate island prop recipe '%s'" % id)
			return false
	entries.merge(beach)
	if not _recipes.configure(entries, library):
		return false
	BeachPatch.bind_textures(library, _level)
	_lod = PropLod.new()
	_lod.name = "PropLod"
	host.add_child(_lod)
	_regions = host
	if not layout.is_empty():
		_outpost = layout.outpost.grow(0.85)
		_ramp = layout.ramp.grow(0.52)
		_campfire = layout.get("campfire", Rect2())
		_definitions = entries
		_plants = VegetationContact.new()
		_plants.lod = _lod
		_regions = _plants
		_regions.name = "SurvivalLandscape"
		_collision = StaticBody3D.new()
		_collision.name = "PropCollision"
		_regions.add_child(_collision)
	var center := Vector2(environment.palm_xz[0], environment.palm_xz[1])
	var samples := BeachPatch.scatter(host.height_at, center, _level, _seed, _recipes)
	# Dry tufts share meshes and tint channels. Batch them after both scatters finish.
	var meadow := _meadow(environment, center)
	var shore: Array[Dictionary] = []
	for sample in _strandline(center):
		if sample.asset == "tuft":
			meadow.append(sample)
		else:
			shore.append(sample)
	var ready := (not samples.is_empty() and _attach("BeachPatch", samples)
			and _attach("Meadow", meadow)
			and _attach("Strandline", shore)
			and _attach("Wall", _wall())
			and _attach("Reef", _reef())
			and _attach("SeabedDetail", _seabed(), true))
	if _regions != host:
		if not ready or not _attach("HabitatEdges", _habitat_edges(layout.habitats)):
			_regions.free()
			_lod.free()
			return false
		host.add_child(_regions)
	if ready:
		BeachPatch.ground_contacts(library.get_material("islet_sand"), samples, _recipes)
	return ready


func _attach(label: String, samples: Array[Dictionary], submerged := false) -> bool:
	# Exclude the deck before batching so visuals, collisions and reef contacts agree.
	if _collision != null:
		samples = samples.filter(func(sample: Dictionary) -> bool:
			var at: Vector3 = sample.transform.origin
			return not _outpost.has_point(Vector2(at.x, at.z)))
	var groups := MeshBatch.group_placements(samples, _recipes, _library)
	if groups.is_empty():
		return samples.is_empty()
	if _plants and not submerged:
		for sample in samples:
			var definition: Dictionary = _definitions[sample.asset]
			if definition.kind in ["grass", "palm"]:
				_plants.add_plant(sample.transform, definition.shape, definition.kind == "palm")
	var region := Node3D.new()
	region.name = label
	_regions.add_child(region)
	var faces := PackedVector3Array()
	var reef := PackedVector3Array()
	for group in groups:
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
		var node := MeshBatch.build_group(group)
		if not submerged and group.lod_role not in ["grass", "shell"]:
			node.layers |= SHORE_MASK
		if _collision != null and group.lod_role == "grass":
			# Short ground cover receives shadows but contributes to neither secondary pass.
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		region.add_child(node)
		var batch := _lod.track(node.multimesh, group, node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		if interactive:
			var joint := _plants.bind_batch(batch, group.lod_role, group.material)
			if group.lod_role == "crown":
				node.set_instance_shader_parameter(&"crown_joint", joint)
		if interactive and group.lod_role == "trunk":
			# Each palm can fall independently. Share the local proxy mesh.
			var trunk := ConcavePolygonShape3D.new()
			trunk.set_faces(proxy_mesh.get_faces())
			for placement: Transform3D in group.transforms:
				var shape_node := CollisionShape3D.new()
				shape_node.shape = trunk
				shape_node.transform = placement
				_collision.add_child(shape_node)
				_plants.plants[placement.origin].collider = shape_node
		elif _collision != null and group.lod_role == "stone":
			# Keep rigid geometry fixed even when the camera culls or reorders a batch.
			var proxy := proxy_mesh.get_faces()
			for placement: Transform3D in group.transforms:
				faces.append_array(placement * proxy)
	if not reef.is_empty():
		_host.include_reef_bed(reef)
	if not faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var collider := CollisionShape3D.new()
		collider.name = label
		collider.shape = shape
		_collision.add_child(collider)
	return true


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
	var sample := _at("tuft", point, rng.randf() * TAU, Vector3.ONE * size, rng.randi())
	var tone := rng.randf_range(0.88, 1.10)
	sample["tint"] = Color(tone * 1.03, tone, tone * 0.93)
	return sample


func _meadow(environment: Dictionary, center: Vector2) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var rng := _stream(371)
	for patch: Array in environment.grass_patches:
		var radii := Vector2(patch[2], patch[3])
		for i in int(48 * radii.x * radii.y):
			var angle := rng.randf() * TAU
			var radius := sqrt(rng.randf()) * (1 + 0.16 * sin(3 * angle + 0.6) + 0.10 * cos(5 * angle))
			var point := Vector2(patch[0], patch[1]) + radii * Vector2.from_angle(angle) * radius
			if point.distance_to(center) > 0.46 and _host.height_at(point.x, point.y) > _level + 0.12:
				samples.append(_tuft(rng, point, rng.randf_range(0.66, 1.28)))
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


func _strandline(center: Vector2) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var rng := _stream(5261)
	for i in 105:
		var pos := _coastal_point(rng, 0.46, 0.94)
		if pos.distance_to(center) > 1.65 and _host.height_at(pos.x, pos.y) > _level + 0.07:
			samples.append(_tuft(rng, pos, rng.randf_range(0.51, 0.92)))
	for i in 26:
		var group := _coastal_point(rng, 0.77, 0.95)
		for j in rng.randi_range(2, 6):
			var p := group + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.03, 0.33)
			samples.append(_at("shell", p, rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.53, 1.28), j, 0.002))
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


func _reserved(point: Vector2) -> bool:
	return _outpost.has_point(point) or _ramp.has_point(point) or _campfire.has_point(point)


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
