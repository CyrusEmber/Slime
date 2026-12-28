extends RefCounted

const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const CONFIG := "res://data/props/beach_props.tres"
const REQUIRED_RECIPES := ["wind_palm", "fault", "terrace", "boulder", "sedge"]


static func bind_textures(library: MaterialLibrary, level: float) -> void:
	var bark := library.get_material("beach_bark")
	bark.set_shader_parameter("grain", preload("res://assets/textures/palm_grain.png"))
	var rock := library.get_material("beach_stone")
	rock.set_shader_parameter("relief", preload("res://assets/textures/shore_relief.png"))
	rock.set_shader_parameter("water_clip_y", level)


# One local mask for roots, spalls and grass. Bake once per layout, independent of batch order.
static func ground_contacts(sand: ShaderMaterial, samples: Array[Dictionary], recipes: PropRecipes) -> void:
	var stamps: Array[Dictionary] = []
	for sample in samples:
		var tr: Transform3D = sample.transform
		var mesh: Mesh = recipes.get_parts(sample.asset, sample.seed)[0].mesh
		var box := mesh.get_aabb()
		var origin := tr.origin
		var axes := Vector2(box.size.x, box.size.z) * 0.55
		if sample.asset == "sedge":
			axes *= 0.49
		elif sample.asset == "wind_palm":
			axes *= 0.86
		else:
			var middle := box.get_center()
			origin = tr * Vector3(middle.x, 0, middle.z)
		stamps.append(contact_stamp(origin, axes, tr.basis))
	bake_contacts(sand, stamps, "beach")


static func contact_stamp(origin: Vector3, axes: Vector2, basis := Basis.IDENTITY) -> Dictionary:
	var point := Vector2(origin.x, origin.z)
	var span := maxf(axes.x, axes.y) * basis.x.length() * 1.47
	var rect := Rect2(point - Vector2.ONE * span, Vector2.ONE * 2 * span)
	return {"point": point, "axes": axes, "inverse": basis.inverse(), "rect": rect}


static func bake_contacts(sand: ShaderMaterial, stamps: Array[Dictionary], prefix: String) -> void:
	const SIDE := 256
	if stamps.is_empty():
		sand.set_shader_parameter(prefix + "_rect", Vector4.ZERO)
		return
	var area: Rect2 = stamps[0].rect
	for stamp in stamps:
		area = area.merge(stamp.rect)
	var pixels := PackedByteArray()
	pixels.resize(SIDE * SIDE)
	var step := area.size / SIDE
	for stamp in stamps:
		var rect: Rect2 = stamp.rect
		var start := Vector2i(((rect.position - area.position) / step).floor()).maxi(0)
		var end := Vector2i(((rect.end - area.position) / step).ceil()).mini(SIDE)
		for y in range(start.y, end.y):
			for x in range(start.x, end.x):
				var dv: Vector2 = area.position + (Vector2(x, y) + Vector2.ONE * 0.5) * step - stamp.point
				var local: Vector3 = stamp.inverse * Vector3(dv.x, 0, dv.y)
				var distance := (Vector2(local.x, local.z) / Vector2(stamp.axes)).length()
				var strength := 1.0 - smoothstep(0.25, 1.46, distance)
				var index := y * SIDE + x
				pixels[index] = maxi(pixels[index], roundi(255 * strength))
	var mask := Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, pixels)
	mask.generate_mipmaps()
	sand.set_shader_parameter(prefix + "_contacts", ImageTexture.create_from_image(mask))
	sand.set_shader_parameter(prefix + "_rect", Vector4(area.position.x, area.position.y, area.size.x, area.size.y))


static func scatter(height: Callable, center: Vector2, level: float, world_seed: int,
		recipes: PropRecipes) -> Array[Dictionary]:
	for id: String in REQUIRED_RECIPES:
		if not recipes.has_recipe(id):
			push_error("%s: missing recipe '%s'" % [CONFIG, id])
			return []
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
		if height.call(bank.x, bank.y) <= level - 0.09:
			break
		bank += (along * 1.42 - uphill) * 0.08
	var sides := ["fault", "terrace"]
	var tufts := PackedVector2Array()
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
		var stone: Mesh = recipes.get_parts(id, world_seed)[0].mesh
		var bounds := stone.get_aabb()
		var radii := Vector2(bounds.size.x, bounds.size.z) * 0.5
		var middle := bounds.get_center()
		var origin := point + Vector2(middle.x, middle.z).rotated(-yaw)
		for j in (9 if i == 2 else 24):
			var radial := uphill.rotated(rng.randf_range(-1.2, 1.2)) if i == 2 else Vector2.from_angle(rng.randf() * TAU)
			var pos := point + radial * rng.randf_range(0.34, 0.67)
			if i != 2 and (pos.distance_to(center) < 0.2 or height.call(pos.x, pos.y) < level + 0.18):
				continue
			# Keep the placement stream stable when thinning overlapping fans.
			var angle := rng.randf() * TAU
			var scale := rng.randf_range(0.65, 1.26)
			var margin := 0.08 + scale * 0.046
			var edge := 1.0 / (radial.rotated(yaw) / radii).length()
			pos = origin + radial * maxf(edge + margin, point.distance_to(pos))
			if height.call(pos.x, pos.y) < level + (0.02 if i == 2 else 0.18):
				continue
			if pos.distance_to(center) < 0.41 or _overlaps_tuft(tufts, pos):
				continue
			tufts.append(pos)
			_place(samples, height, "sedge", pos, angle, scale * (0.74 if i == 2 else 1.0), j, 0.028)
	return samples


static func _overlaps_tuft(tufts: PackedVector2Array, pos: Vector2) -> bool:
	for other in tufts:
		if other.distance_squared_to(pos) < 0.23 * 0.23:
			return true
	return false


static func _place(samples: Array[Dictionary], height: Callable, id: String, pos: Vector2,
		yaw: float, size: float, variant: int, sink: float) -> void:
	var foot := Vector3(pos.x, height.call(pos.x, pos.y) - sink, pos.y)
	var basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * size)
	samples.append({"asset": id, "seed": variant, "transform": Transform3D(basis, foot)})
