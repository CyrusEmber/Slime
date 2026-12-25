extends RefCounted
## Before any partitioning, joint slot remapping or scene attachment. Keep
## runtime objects out of user files, including meshes, scripts and materials.
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const Commoners := preload("res://scripts/pcg/ember/commoners_block.gd")
const Motion := Surface.Motion
const House := Surface.House
const Cache := preload("res://scripts/gen/world_cache.gd")
const Furniture := preload("res://scripts/environment/furniture.gd")
const REVISION := 1 # Increment when layout, joinery, placement or motion recipes change.
const MAX_BYTES := 128 * 1024 * 1024

var kit: Surface
var parcel: Commoners.Parcel
var hit := false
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


static func _houses(models: Array) -> Array:
	var result := []
	for home in models:
		var groups := {}
		for name in home.groups:
			var b: House.Batch = home.groups[name]
			groups[name] = [b.vertices, b.normals, b.tangents, b.colors, b.charts, b.indices, b.far, b.distant]
		result.append([home.id, home.pose, home.contacts, groups])
	return result


static func _snapshot(city: Surface) -> Dictionary:
	var groups := {}
	for key: String in city._groups:
		var group: Dictionary = city._groups[key]
		var shape := key.trim_prefix(str(group.family) + "_")
		var record := {"family": group.family, "shape": shape, "poses": group.poses, "tints": group.tints}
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
			"furniture": city.buildings.samples, "samples": city.samples, "occlusion": city._occlusion.faces,
			"cover": city.weather_cover, "lanterns": city.lanterns, "hearths": city.hearths,
			"paving": city.paving, "stairs": city.stairs, "ramps": city.ramps, "forge": city.forge,
			"porches": city.porch_contacts, "labels": city._waypost_labels,
			"landings": city.landings if city is Commoners.Parcel else []}


static func _valid(record: Variant) -> bool:
	if not record is Dictionary or not record.has_all(["groups", "workers", "joints", "trees",
			"buildings", "homes", "furniture", "samples", "occlusion", "cover", "lanterns",
			"hearths", "paving", "stairs", "ramps", "forge", "porches", "labels", "landings"]):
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
	for key in data.groups:
		var group: Dictionary = data.groups[key]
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
