extends RefCounted
## Before any partitioning, joint slot remapping or scene attachment. Keep
## runtime objects out of user files, including meshes, scripts and materials.
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const Commoners := preload("res://scripts/pcg/ember/commoners_block.gd")
const Motion := Surface.Motion
const House := Surface.House
const Cache := preload("res://scripts/gen/world_cache.gd")
const Furniture := preload("res://scripts/environment/furniture.gd")
const REVISION := 8 # Cache local room volumes and openings alongside house geometry.
const PLANTING_REVISION := 2 # Bump for changes to tree meshes or clearance rules.
const MAX_BYTES := 128 * 1024 * 1024

var kit: Surface
var parcel: Commoners.Parcel
var hit := false
var planting_cache: Cache
var elapsed_usec := 0
var courtyard_usec := 0
var surface_usec := 0
var save_usec := 0


func prepare(generator: Commoners, folder: String, seed_value: int, court: bool, drop: float) -> void:
	var start := Time.get_ticks_usec()
	var inputs := [REVISION, seed_value, court, drop]
	for path in [House.SOURCE, Furniture.CONFIG, Furniture.Recipes.FurnitureParts.SOURCE]:
		inputs.append(FileAccess.get_sha256(path))
	var cache := Cache.new(folder, "capital-recipe", inputs)
	planting_cache = Cache.new(folder, "capital-trees", inputs + [
			PLANTING_REVISION, FileAccess.get_sha256(Surface.TreeSpacing.Batch.TREES)])
	var bytes := cache.read(-1, MAX_BYTES)
	kit = Surface.new()
	kit.pool = generator.furniture_pool()
	kit.bridge_drop = drop
	kit.populate_people = true
	kit.courtyard_enabled = court
	if not bytes.is_empty():
		var saved: Variant = bytes_to_var(bytes)
		if saved is Array and saved.size() == (2 if court else 1) and saved.all(_valid):
			# Recreate the three carved sign meshes from their source. Re-uploading
			# decoded surface arrays would quantize normals and tangents twice.
			kit._gate_waypost(seed_value)
			kit._groups.clear()
			_restore(kit, saved[0])
			if court:
				parcel = Commoners.Parcel.new(kit.pool)
				_restore(parcel, saved[1])
			hit = true
			elapsed_usec = Time.get_ticks_usec() - start
			return
	var tick := Time.get_ticks_usec()
	if court:
		parcel = generator.generate(seed_value)
		if not parcel:
			push_error(generator.error)
			return
		courtyard_usec = Time.get_ticks_usec() - tick
	tick = Time.get_ticks_usec()
	kit.build(seed_value, true)
	surface_usec = Time.get_ticks_usec() - tick
	tick = Time.get_ticks_usec()
	var data := [_snapshot(kit)]
	if parcel:
		data.append(_snapshot(parcel))
	var encoded := var_to_bytes(data)
	if encoded.size() <= MAX_BYTES:
		cache.store(encoded)
	save_usec = Time.get_ticks_usec() - tick
	elapsed_usec = Time.get_ticks_usec() - start


## The worker prepares the unmodified city. Resolve trees once the shared
## mesh library is ready, before splitting either district into batches.
static func plant(city: Surface, court: Commoners.Parcel, library: RefCounted, cache: Cache = null) -> bool:
	var districts := [city, court] if court else [city]
	if cache:
		var data := cache.read(-1, 64 * 1024)
		if not data.is_empty() and _restore_trees(districts, bytes_to_var(data)):
			return true
	var streets: Array[Rect2] = []
	for path in [Surface.APPROACH, Surface.MILL_PATH, Surface.CAMP_PATH]:
		for j in range(1, path.size()):
			streets.append(Rect2(path[j - 1], path[j] - path[j - 1]).abs().grow(1.1))
	for pose in city.paving:
		var stone := pose * AABB(-Vector3.ONE * 0.5, Vector3.ONE)
		streets.append(Rect2(stone.position.x, stone.position.z, stone.size.x, stone.size.z))
	var sites := [Surface.TreeSpacing.new().place(city, library, streets)]
	if court:
		sites.append(Surface.TreeSpacing.new().place(court, library, court.lanes.values()))
	if cache:
		cache.store(var_to_bytes(sites))
	return false


static func _restore_trees(districts: Array, sites: Variant) -> bool:
	if not sites is Array or sites.size() != districts.size():
		return false
	# Null records an exhausted search. A missing row means a broken cache.
	for i in districts.size():
		var trees: Array = districts[i].trees
		if not sites[i] is Array or sites[i].size() != trees.size():
			return false
		for j in trees.size():
			var point: Variant = sites[i][j]
			if point == null:
				continue
			var origin: Vector3 = trees[j].transform.origin
			if not point is Vector3 or not point.is_finite() or point.y != origin.y \
					or origin.distance_to(point) > Surface.TreeSpacing.RINGS * Surface.TreeSpacing.STEP:
				return false
	for i in districts.size():
		Surface.TreeSpacing.apply_sites(districts[i], sites[i])
	return true


static func _houses(models: Array) -> Array:
	var result := []
	for home in models:
		var groups := {}
		for name in home.groups:
			var b: House.Batch = home.groups[name]
			groups[name] = [b.vertices, b.normals, b.tangents, b.colors, b.charts, b.indices, b.far, b.distant]
		result.append([home.id, home.pose, home.contacts, groups, home._room_size, home._passages])
	return result


static func _snapshot(city: Surface) -> Dictionary:
	var groups := {}
	for key: String in city._groups:
		var group: Dictionary = city._groups[key]
		var shape := key.trim_prefix(str(group.family) + "_")
		var record := {"family": group.family, "shape": shape, "poses": group.poses, "tints": group.tints}
		if group.mesh.has_meta("cut_surface"):
			record.cut_surface = group.mesh.get_meta("cut_surface")
		if group.has("custom_data"):
			record.custom_data = group.custom_data
		groups[key] = record
	var workers := []
	var joints := []
	for worker in city.motion.workers:
		workers.append([worker.frame, worker.role])
	for joint in city.motion.joints:
		var pieces := []
		for piece in joint.pieces:
			pieces.append([piece.group, piece.index, piece.local])
		joints.append([city.motion.workers.find(joint.worker), city.motion.joints.find(joint.parent),
				joint.action, joint.offset, joint.rest, joint.inverse, joint.pose, pieces])
	return {"groups": groups, "workers": workers, "joints": joints, "trees": city.trees,
			"buildings": _houses(city.buildings.models), "homes": _houses(city.houses),
			"indoor_bunks": city.indoor_bunks,
			"furniture": city.buildings.samples, "samples": city.samples, "occlusion": city._occlusion.faces,
			"cover": city.weather_cover, "lanterns": city.lanterns, "hearths": city.hearths,
			"paving": city.paving, "stairs": city.stairs, "ramps": city.ramps, "forge": city.forge,
			"porches": city.porch_contacts, "labels": city._waypost_labels,
			"lanes": city.lanes if city is Commoners.Parcel else {},
			"landings": city.landings if city is Commoners.Parcel else []}


static func _valid_houses(rows: Variant) -> bool:
	if not rows is Array:
		return false
	for row in rows:
		if not row is Array or row.size() != 6 or not row[0] is String \
				or not row[1] is Transform3D or not row[1].is_finite() \
				or not row[2] is PackedVector3Array or not row[3] is Dictionary \
				or not row[4] is Vector3 or not row[5] is Array:
			return false
		# Open sheds and round shells deliberately have no closed volume.
		var size: Vector3 = row[4]
		if not size.is_finite() or (size != Vector3.ZERO and size[size.min_axis_index()] <= 0.0):
			return false
		for passage in row[5]:
			if not passage is AABB or not passage.is_finite() or not passage.has_volume():
				return false
	return true


static func _valid(record: Variant) -> bool:
	if not record is Dictionary or not record.has_all(["groups", "workers", "joints", "trees",
			"buildings", "homes", "furniture", "samples", "occlusion", "cover", "lanterns",
			"hearths", "paving", "stairs", "ramps", "forge", "porches", "labels", "lanes", "landings", "indoor_bunks"]):
		return false
	if not _valid_houses(record.buildings) or not _valid_houses(record.homes):
		return false
	if not record.indoor_bunks is Dictionary or not record.lanes is Dictionary:
		return false
	for pose in record.indoor_bunks:
		if not pose is Transform3D or not pose.is_finite() or record.indoor_bunks[pose] not in [0.0, 1.16]:
			return false
	if not record.groups is Dictionary or record.groups.is_empty():
		return false
	for group in record.groups.values():
		if not group is Dictionary or not group.has_all(["family", "shape", "poses", "tints"]) \
				or not group.poses is Array or not group.tints is PackedColorArray or group.poses.size() != group.tints.size():
			return false
	return true


static func _restore_houses(rows: Array, models: Array, settlement: bool) -> void:
	for row in rows:
		var home: House = Surface.Buildings.House.new() if settlement else House.new()
		home.id = row[0]
		home.pose = row[1]
		home.contacts = row[2]
		home._room_size = row[4]
		home._passages.assign(row[5])
		for key in row[3]:
			var values: Array = row[3][key]
			var batch := House.Batch.new()
			batch.vertices = values[0]
			batch.normals = values[1]
			batch.tangents = values[2]
			batch.colors = values[3]
			batch.charts = values[4]
			batch.indices = values[5]
			batch.far = values[6]
			batch.distant = values[7]
			home.groups[key] = batch
		models.append(home)


static func _restore(city: Surface, data: Dictionary) -> void:
	city.playable = true
	city.buildings.pool = city.pool
	_restore_houses(data.buildings, city.buildings.models, true)
	_restore_houses(data.homes, city.houses, false)
	city.buildings.samples.assign(data.furniture)
	city.samples.assign(data.samples)
	city.indoor_bunks = data.indoor_bunks
	city._occlusion.faces = data.occlusion
	city.weather_cover.assign(data.cover)
	city.trees.assign(data.trees)
	city.lanterns = data.lanterns
	city.hearths = data.hearths
	city.paving.assign(data.paving)
	city.stairs = data.stairs
	city.ramps = data.ramps
	city.forge = data.forge
	city.porch_contacts.assign(data.porches)
	city._waypost_labels.assign(data.labels)
	if city is Commoners.Parcel:
		city.landings.assign(data.landings)
		city.lanes = data.lanes
	for key in data.groups:
		var group: Dictionary = data.groups[key]
		if group.has("cut_surface"):
			city._shapes[group.shape] = Surface.RoadCut.from_arrays(group.cut_surface)
			group.erase("cut_surface")
		group.mesh = city._shapes[group.shape]
		group.erase("shape")
		var poses: Array[Transform3D] = []
		poses.assign(group.poses)
		group.poses = poses
		city._groups[key] = group
	for worker in data.workers:
		city.motion.begin_worker(worker[0], worker[1])
	for row in data.joints:
		var joint := Motion.Joint.new()
		if row[0] >= 0:
			joint.worker = city.motion.workers[row[0]]
		if row[1] >= 0:
			joint.parent = city.motion.joints[row[1]]
		joint.action = row[2]
		joint.offset = row[3]
		joint.rest = row[4]
		joint.inverse = row[5]
		joint.pose = row[6]
		for part in row[7]:
			var piece := Motion.Piece.new()
			piece.group = part[0]
			piece.index = part[1]
			piece.local = part[2]
			joint.pieces.append(piece)
			city._groups[piece.group].get_or_add("joints", {})[piece.index] = piece
		city.motion.joints.append(joint)
	# Generation inserts pieces in instance order. Restoring by parent joint
	# interleaves those slots, which would change the batch key and remapping.
	for group in city._groups.values():
		if group.has("joints"):
			group.joints.sort()
