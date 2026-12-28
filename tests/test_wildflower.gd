extends "res://tests/batch_case.gd"

const Wildflower := preload("res://scripts/pcg/wildflower.gd")
const Shrub := preload("res://scripts/pcg/valley_shrub.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")

var failed := false


func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		failed = true


func _check_thicket() -> void:
	var shrub := Shrub.new()
	var mesh: ArrayMesh = shrub.build(true).mesh
	_check(mesh.get_surface_count() == 1, "batch blossoms with the crown")
	var arrays := mesh.surface_get_arrays(0)
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var custom: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	for level: PackedInt32Array in shrub._indices:
		var cards: Array[Vector3] = []
		var sockets: Dictionary[int, Vector3] = {}
		for i in level:
			var p := Vector3(custom[4 * i], custom[4 * i + 1], custom[4 * i + 2])
			if uv2[i].x > 4.5 and not cards.has(p):
				cards.append(p)
			if uv2[i].x < -0.5 and shrub._tips.has(points[i]):
				var bit := int(custom[4 * i + 3])
				sockets[bit] = points[i]
				sockets[-bit] = points[i] + p
		_check(cards.size() == 10, "ten persistent socket cards, got %d" % cards.size())
		_check(sockets.size() == 10, "two locations per blossom")
		for point: Vector3 in sockets.values():
			_check(cards.any(func(card: Vector3) -> bool: return card.is_equal_approx(point)),
					"both flower positions match moving card centers")
		for i in 5:
			_check(sockets.has(1 << i) and sockets.has(-(1 << i)), "independent flower bits")
		for a in cards.size():
			for b in a:
				_check(cards[a].distance_to(cards[b]) >= 0.21, "separate every socket pair")
	var low := Shrub.new()
	low.build(false)
	_check(low._tips.is_empty(), "low shrub does not collect bloom sockets")


func _initialize() -> void:
	_check_thicket()
	var blooming := 0
	var layouts := {}
	for x in range(-32, 32):
		for z in range(-32, 32):
			var at := Vector2(x, z) * 1.3
			var layout := Cover._thicket_layout(at)
			_check((layout >= 0) == (hash(Vector2i((at * 10.0).round())) % 4 == 0),
					"preserve original flowering locations")
			if layout >= 0:
				blooming += 1
				layouts[layout] = true
			_check(layout == Cover._thicket_layout(at + Vector2(0.001, 0.001)),
					"stable inside the same decimetre bin")
	_check(layouts.size() == 32, "all five flowers can change sockets")
	_check(blooming >= 4096 * 0.20 and blooming <= 4096 * 0.30, "sparse flowering thickets")
	var flowers := Wildflower.new()
	var pose := Transform3D(Basis(Vector3.FORWARD, 1.1).scaled(Vector3.ONE * 0.7),
			Vector3(0.4, 0.6, -0.2))
	flowers.append_blossom(Transform3D.IDENTITY, Color.WHITE)
	flowers.append_blossom(pose, Color.YELLOW)
	var mesh := flowers.finish()
	_check(mesh.get_surface_count() == 1, "batch blossoms together")
	var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var split := points.size() >> 1
	for i in split:
		_check(points[i].length() < 0.1, "a branch blossom carries no ground stalk")
		_check((pose * points[i]).is_equal_approx(points[split + i]), "respect branch pose")
	var previous := 1000
	for indices: PackedInt32Array in flowers._indices:
		_check(indices.size() < previous, "simplify each level")
		previous = indices.size()
		var used := [0, 0]
		for i in range(0, indices.size(), 3):
			var a := points[indices[i]]
			var b := points[indices[i + 1]]
			var c := points[indices[i + 2]]
			_check((b - a).cross(c - a).length() > 0.000001, "nondegenerate face")
			used[int(indices[i] >= split)] += 1
		_check(used[0] == used[1] and used[0] >= 6, "keep both blossoms at every level")
		_check(indices.has(points.find(Vector3.ZERO)) and indices.has(points.find(pose.origin)),
				"calyx stays attached to both sockets")
	var patch := Wildflower.patch()
	_check(patch.get_surface_count() == 1 and patch.get_aabb().size.y > 0.45,
			"ground patch includes stalks in the same batch")
	print("PASS_wildflower=", not failed)
	_case_done(int(failed))
