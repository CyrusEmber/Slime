extends RefCounted

const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const Reflection = preload("res://scripts/environment/water_reflection.gd")
const CONFIG := "res://data/beach_props.json"


static func build(host: Node3D, environment: Dictionary, library: MaterialLibrary) -> bool:
	var recipes := PropRecipes.new()
	if not recipes.load_config(library, CONFIG):
		return false
	var level := float(environment.water.level)
	var rock := library.get_material("beach_stone")
	rock.set_shader_parameter("water_clip_y", level)
	var center := Vector2(environment.palm_xz[0], environment.palm_xz[1])
	var samples := scatter(host.height_at, center, level, environment.get("beach_seed", 2485))
	var groups := MeshBatch.group_placements(samples, recipes, library)
	if groups.is_empty():
		return false
	var sand := library.get_material("islet_sand")
	var contacts: PackedVector3Array = sand.get_shader_parameter("stones")
	var count := int(sand.get_shader_parameter("stone_count"))
	for sample in samples:
		if count >= contacts.size():
			break
		if sample.asset == "sedge" or sample.transform.basis.x.length() < 0.9:
			continue
		var foot: Vector3 = sample.transform.origin
		contacts[count] = Vector3(foot.x, foot.z, 0.36 if sample.asset == "wind_palm" else 0.53)
		count += 1
	sand.set_shader_parameter("stones", contacts)
	sand.set_shader_parameter("stone_count", count)
	var patch := Node3D.new()
	patch.name = "BeachPatch"
	host.add_child(patch)
	for group in groups:
		var node := MeshBatch.build_group(group)
		if group.material != library.get_material("grass"):
			node.layers |= Reflection.SHORE_MASK
		patch.add_child(node)
	return true


static func scatter(height: Callable, center: Vector2, level: float, world_seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var samples: Array[Dictionary] = []
	var uphill := Vector2(
		height.call(center.x + 0.1, center.y) - height.call(center.x - 0.1, center.y),
		height.call(center.x, center.y + 0.1) - height.call(center.x, center.y - 0.1)
	).normalized()
	if uphill.is_zero_approx():
		uphill = Vector2.DOWN
	var along := Vector2(uphill.y, -uphill.x)
	_place(samples, height, "wind_palm", center, -along.angle(), 1.0, world_seed, 0.04)
	# Flank the root fan with rock outcrops. Follow the falling grade to the wash zone.
	var bank := center
	for i in 27:
		if height.call(bank.x, bank.y) <= level - 0.025:
			break
		bank += (along * 1.42 - uphill) * 0.08
	var sides := ["fault", "terrace"]
	for i in 3:
		var axis := along * (-1.0 if i == 0 else 1.0)
		var point := center + axis * rng.randf_range(0.72, 0.95) + uphill * rng.randf_range(-0.2, 0.2)
		var id: String = sides[i] if i < 2 else "boulder"
		if i == 2:
			point = bank
		var yaw := -along.angle() + rng.randf_range(-0.24, 0.24)
		_place(samples, height, id, point, yaw, 1.0, world_seed, 0.055)
		# Spalls use the second variant, with smaller worn stones at the toe.
		for j in 5:
			var radial := axis.rotated(rng.randf_range(-1.35, 1.35))
			var offset := radial * rng.randf_range(0.38, 0.73)
			var size := 0.46 if j == 0 else rng.randf_range(0.08, 0.28)
			_place(samples, height, id if j == 0 else "boulder", point + offset,
					yaw + rng.randf_range(-1, 1), size, world_seed + max(j, 1), 0.075 * size)
		if i == 2:
			continue
		for j in 24:
			var radial := Vector2.from_angle(rng.randf() * TAU)
			var pos := point + radial * rng.randf_range(0.34, 0.67)
			if pos.distance_to(center) < 0.2 or height.call(pos.x, pos.y) < level + 0.18:
				continue
			_place(samples, height, "sedge", pos, rng.randf() * TAU,
					rng.randf_range(0.65, 1.26), j, 0.024)
	return samples


static func _place(samples: Array[Dictionary], height: Callable, id: String, pos: Vector2,
		yaw: float, size: float, variant: int, sink: float) -> void:
	var foot := Vector3(pos.x, height.call(pos.x, pos.y) - sink, pos.y)
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
	samples.append({"asset": id, "seed": variant, "transform": Transform3D(basis, foot)})
