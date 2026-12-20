extends RefCounted

## Static inland dressing reuses the foliage and fungi meshes without creating harvest sites.
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const BeachPatch = preload("res://scripts/environment/beach_patch.gd")
const BUSH = preload("res://assets/models/harvest/plant_berry_bush.res")
const FUNGI = preload("res://assets/models/harvest/plant_fungi.res")

var shrubs: Array[Transform3D] = []
var logs: Array[Dictionary] = []
var mushrooms: Array[Transform3D] = []
var moss: Array[Transform3D] = []
var reeds: Array[Dictionary] = []
var contacts: Array[Dictionary] = []
var _ground: TriangleMesh


func scatter(island: Node3D, environment: Dictionary, ground: TriangleMesh, clear: Callable,
		wood: Dictionary) -> void:
	_ground = ground
	var seed_value := int(environment.beach_seed)
	var water := float(environment.water.level)
	var rng := RandomNumberGenerator.new()
	var beds: Array[Vector2] = []
	# Wood lies along the contours beside existing field stones, on gentle dry ground.
	for i in environment.land_stones_xz.size():
		var anchor: Array = environment.land_stones_xz[i]
		var stone := Vector2(anchor[0], anchor[1])
		var out: Vector2 = island.ORIGIN.direction_to(stone)
		var point := stone + out * 0.94
		if not clear.call(point, 1.8) or island.height_at(point.x, point.y) < water + 0.36:
			continue
		rng.seed = seed_value ^ (5200 + i)
		if _fallen_tree(point, out, water, rng, wood):
			beds.append(point)

	# Low companions break up the edge of the taller shrub facing the open ground.
	for i in environment.grass_patches.size():
		var patch: Array = environment.grass_patches[i]
		var center := Vector2(patch[0], patch[1])
		var out: Vector2 = island.ORIGIN.direction_to(center)
		var point := center + out * (0.52 + Vector2(patch[2], patch[3]).dot(out.abs()) * 0.58)
		if not clear.call(point, 1.6) or island.height_at(point.x, point.y) < water + 0.64:
			continue
		if beds.any(func(p: Vector2) -> bool: return p.distance_to(point) < 2.25):
			continue
		rng.seed = seed_value ^ (5300 + i)
		var along := out.orthogonal()
		var size := rng.randf_range(0.34, 0.48)
		for side in [0, -1, 1]:
			if side == 1 and rng.randf() < 0.46:
				continue
			var pos := point + along * (float(side) * size * 1.56) + out * rng.randf_range(-0.24, 0.24)
			var foot := _surface(pos)
			if not foot.is_finite() or foot.y < water + 0.50:
				continue
			var scale := size if side == 0 else size * rng.randf_range(0.43, 0.73)
			var axes := Vector3(1.0, rng.randf_range(0.69, 1.00), 1.0) * scale
			var yaw := -along.angle() + rng.randf_range(-0.64, 0.64)
			shrubs.append(Transform3D(Basis(Vector3.UP, yaw).scaled_local(axes), foot - Vector3.UP * 0.049))
			contacts.append(BeachPatch.contact_stamp(foot, Vector2.ONE * scale * 1.03))
		beds.append(point)

	# Use the basin ellipse, independent of the stretch on the outer coast.
	rng.seed = seed_value ^ 1427
	for i in 6:
		var angle := TAU * i / 6.0 + rng.randf_range(-0.22, 0.22)
		var fringe := RandomNumberGenerator.new()
		fringe.seed = seed_value ^ (5400 + i)
		var span := fringe.randf_range(0.16, 0.30)
		for j in 14:
			var t := (j + fringe.randf()) / 7.0 - 1.0
			var radius := fringe.randf_range(1.005, 1.096)
			var pos: Vector2 = island.ORIGIN + island.LAKE_RADII * Vector2.from_angle(angle + span * t) * radius
			var foot := _surface(pos)
			if foot.y < water + 0.01 or foot.y > water + 0.32 or not clear.call(pos, 0.4):
				continue
			var size := (1.0 - t * t * 0.48) * fringe.randf_range(0.76, 1.22)
			var basis := Basis(Vector3.UP, fringe.randf() * TAU).scaled(Vector3.ONE * size)
			reeds.append({"asset": "reed", "seed": fringe.randi(),
					"transform": Transform3D(basis, foot - Vector3.UP * 0.04)})
			contacts.append(BeachPatch.contact_stamp(foot, Vector2.ONE * size * 0.16))


func _surface(pos: Vector2) -> Vector3:
	var at := Vector3(pos.x, 0, pos.y)
	var hit := _ground.intersect_segment(at + Vector3.UP * 2.0, at - Vector3.UP * 2.0)
	return hit.get("position", Vector3.INF)


func _fallen_tree(point: Vector2, out: Vector2, water: float, rng: RandomNumberGenerator,
		wood: Dictionary) -> bool:
	var axis := out.orthogonal().rotated(rng.randf_range(-0.18, 0.18))
	var half := rng.randf_range(0.78, 1.06)
	var from := _surface(point - axis * half)
	var to := _surface(point + axis * half)
	var middle := _surface(point)
	if (not from.is_finite() or not to.is_finite() or minf(from.y, to.y) < water + 0.32
			or absf(middle.y - (from.y + to.y) * 0.5) > 0.065):
		return false
	var width := rng.randf_range(1.18, 1.47)
	from.y += float(wood.radius) * width * 0.62
	to.y += float(wood.radius) * width * 0.48
	var y := from.direction_to(to)
	var x := Vector3(axis.y, 0, -axis.x)
	var basis := Basis(x, y, x.cross(y))
	var length := from.distance_to(to) / float(wood.height)
	_log(basis, from, width, length)
	for j in 11:
		var t := j / 10.0
		var stem := from.lerp(to, t) + x * float(wood.radius) * sin(PI * t) * 0.6
		contacts.append(BeachPatch.contact_stamp(stem, Vector2.ONE * width * float(wood.radius) * 1.44))
	for side in [-1.0, 1.0]:
		var root := from.lerp(to, rng.randf_range(0.32, 0.71)) + x * float(wood.radius) * 0.52
		var twig := basis * Basis(Vector3.BACK, float(side) * rng.randf_range(0.58, 1.14))
		twig = Basis(y, -float(side) * (0.18 if side > 0.0 else 0.65)) * twig
		_log(twig, root, 0.38, length * (0.44 if side > 0.0 else 0.24))

	# Offset the two fruiting clusters so they follow the same log, with clear stems.
	for side in [1.0, -1.0]:
		var bed := point + out * (0.40 * float(side)) + axis * rng.randf_range(-0.38, 0.38)
		var size := rng.randf_range(0.10, 0.135) * (1.0 if side > 0.0 else 0.70)
		var base := _surface(bed)
		if not base.is_finite() or base.y < water + 0.18:
			continue
		var yaw := Basis(Vector3.UP, rng.randf() * TAU)
		contacts.append(BeachPatch.contact_stamp(base, Vector2.ONE * size * 2.54))
		moss.append(Transform3D(yaw.scaled(Vector3(2.05, 1.15, 2.05) * size), base - Vector3.UP * 0.012))
		for anchor: Transform3D in FUNGI.anchors:
			var delta := yaw * anchor.origin * size * 1.80
			var foot := _surface(bed + Vector2(delta.x, delta.z))
			var cap := (yaw * anchor.basis).scaled(Vector3.ONE * size)
			if foot.is_finite():
				mushrooms.append(Transform3D(cap, foot - Vector3.UP * 0.012))
	return true


func _log(basis: Basis, root: Vector3, width: float, length: float) -> void:
	var tr := Transform3D(basis.scaled_local(Vector3(width, length, width)), root)
	logs.append({"asset": "deadwood", "seed": 0, "transform": tr})


func groups() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not shrubs.is_empty():
		result.append(MeshBatch.fixed_group(BUSH.bases[1], shrubs, "understory"))
	if not mushrooms.is_empty():
		result.append(MeshBatch.fixed_group(FUNGI.bases[1], moss, "understory"))
		result.append(MeshBatch.fixed_group(FUNGI.items[1], mushrooms, "understory"))
	return result
