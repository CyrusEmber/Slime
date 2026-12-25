extends RefCounted
## Snapshot only value data. Mesh resources and moving pieces always come
## from the current recipe. Bump the revision for changes to partition rules.
const Cache := preload("res://scripts/gen/world_cache.gd")
const LIMIT := 32 * 1024 * 1024
const REVISION := 1
var folder: String
var city_seed: int
var collision_hit := false
var batch_hit := false


func _init(directory: String, seed_value: int) -> void:
	folder = directory
	city_seed = seed_value


func colliders(groups: Dictionary, build: Callable) -> Array[PackedVector3Array]:
	var inputs := [REVISION, city_seed]
	for key: String in groups:
		if key.ends_with("_box") or key.ends_with("_shaft"):
			var group: Dictionary = groups[key]
			inputs.append([key, group.poses, group.mesh.get_faces()])
	var cache := Cache.new(folder, "capital-solids", inputs)
	var bytes := cache.read(-1, LIMIT)
	if not bytes.is_empty():
		var saved = bytes_to_var(bytes)
		if saved is Array and not saved.is_empty() and saved.all(_valid_chunk):
			var result: Array[PackedVector3Array] = []
			result.assign(saved)
			collision_hit = true
			return result
	var chunks: Array[PackedVector3Array] = build.call()
	cache.store(var_to_bytes(chunks))
	return chunks


static func _valid_chunk(chunk: Variant) -> bool:
	return chunk is PackedVector3Array and not chunk.is_empty() and chunk.size() % 3 == 0


func batches(groups: Dictionary, build: Callable) -> Dictionary:
	var inputs := [REVISION, city_seed]
	for key: String in groups:
		var group: Dictionary = groups[key]
		inputs.append([key, group.mesh.get_aabb(), group.family, group.poses, group.tints,
				group.get("custom_data"), group.get("joints", {}).keys()])
	var cache := Cache.new(folder, "capital-draw", inputs)
	var bytes := cache.read(-1, LIMIT)
	if not bytes.is_empty():
		var restored := _restore(groups, bytes_to_var(bytes))
		if not restored.is_empty():
			batch_hit = true
			return restored
	var result: Dictionary = build.call()
	var split := {}
	for id: String in result:
		if groups.has(id):
			split[id] = null
		else:
			var batch: Dictionary = result[id]
			split[id] = [batch.poses, batch.tints, batch.custom_data]
	var joints := []
	for key: String in groups:
		for piece in groups[key].get("joints", {}).values():
			joints.append([piece.group, piece.index])
	cache.store(var_to_bytes([split, joints]))
	return result


static func _restore(groups: Dictionary, saved: Variant) -> Dictionary:
	if not saved is Array or saved.size() != 2 or not saved[0] is Dictionary or not saved[1] is Array:
		return {}
	var result := {}
	for id in saved[0]:
		if not id is String:
			return {}
		if groups.has(id):
			result[id] = groups[id]
			continue
		var key: String = id.get_slice("__", 0)
		var data = saved[0][id]
		if not groups.has(key) or not data is Array or data.size() != 3 or not data[0] is Array \
				or not data[1] is PackedColorArray or not data[2] is PackedColorArray \
				or data[0].size() != data[1].size() or (not data[2].is_empty() and data[2].size() != data[0].size()):
			return {}
		var poses: Array[Transform3D] = []
		poses.assign(data[0])
		result[id] = {"mesh": groups[key].mesh, "family": groups[key].family,
				"poses": poses, "tints": data[1], "custom_data": data[2]}
	var pieces := []
	for group in groups.values():
		pieces.append_array(group.get("joints", {}).values())
	if pieces.size() != saved[1].size():
		return {}
	for slot in saved[1]:
		if not slot is Array or slot.size() != 2 or not result.has(slot[0]) or not slot[1] is int \
				or slot[1] < 0 or slot[1] >= result[slot[0]].poses.size():
			return {}
	for i in pieces.size():
		pieces[i].group = saved[1][i][0]
		pieces[i].index = saved[1][i][1]
	return result
