extends SceneTree

const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Plan := Cover.Plan

var failed := false


func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		failed = true


func _check_patches() -> void:
	var side := Cover.PATCH_SIDE
	var counts := Cover._patch_counts()
	_check(counts == Cover._patch_counts(), "stable meadow patches")
	var blocks := side * side
	var occupied := blocks - counts.count(0)
	_check(occupied == roundi(blocks * 0.40) and counts.count(3) == roundi(blocks * 0.26),
			"open ground and dense interiors on Low")
	var variants := {}
	for tile in Cover.PATCH_TILES * Cover.PATCH_TILES:
		var mask := PackedByteArray()
		for y in Cover.BLOCK_SIDE:
			var row := (tile / Cover.PATCH_TILES) * Cover.BLOCK_SIDE + y
			var start := row * side + tile % Cover.PATCH_TILES * Cover.BLOCK_SIDE
			mask.append_array(counts.slice(start, start + Cover.BLOCK_SIDE))
		variants[hash(mask)] = true
	_check(variants.size() == Cover.PATCH_TILES * Cover.PATCH_TILES, "distinct adjacent meadow tiles")
	for axis: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
		var connected := 0
		var seams := PackedInt32Array()
		seams.resize(Cover.PATCH_TILES)
		var crossings := seams.duplicate()
		for y in side:
			for x in side:
				if not counts[y * side + x]:
					continue
				var next := (Vector2i(x, y) + axis) % side
				var joined := int(counts[next.y * side + next.x] > 0)
				connected += joined
				var along: int = x if axis == Vector2i.RIGHT else y
				if (along + 1) % Cover.BLOCK_SIDE == 0:
					seams[along / Cover.BLOCK_SIDE] += 1
					crossings[along / Cover.BLOCK_SIDE] += joined
		_check(connected > occupied * 0.70 and connected < occupied * 0.99,
				"continuous patches without stripes " + str(axis))
		for i in seams.size():
			_check(crossings[i] > seams[i] * 0.70, "connected seam %s %d" % [axis, i])


func _initialize() -> void:
	_check_patches()
	var blades := Cover.Flora.meadow_floor()
	var shadow := Cover.Flora.meadow_floor(true)
	_check(blades.surface_get_array_index_len(0) == 15 and shadow.surface_get_array_index_len(0) == 3,
			"five visible triangles and one shadow triangle per blade")
	var visible := blades.surface_get_arrays(0)
	var caster := shadow.surface_get_arrays(0)
	for i in [0, 1, -1]:
		_check(caster[Mesh.ARRAY_VERTEX][i] == visible[Mesh.ARRAY_VERTEX][i] and
				caster[Mesh.ARRAY_TEX_UV][i] == visible[Mesh.ARRAY_TEX_UV][i],
				"shadow base and tip retain visible blade positions and wind weights")
	for mesh in [visible, caster]:
		for i in mesh[Mesh.ARRAY_VERTEX].size():
			_check(is_equal_approx(mesh[Mesh.ARRAY_VERTEX][i].y,
					(1.0 - mesh[Mesh.ARRAY_TEX_UV][i].y) * 0.75), "wind follows blade height")
	var roots := PackedByteArray()
	var size := Cover.ROOT_SIZE
	roots.resize(size * size)
	Cover._stamp_root(roots, Vector2.ZERO)
	_check(roots[0] > 0 and roots[0] == roots[size - 1]
			and roots[0] == roots[size * (size - 1)] and roots[0] == roots[-1],
			"root contact wraps across all four tile corners")
	_check(roots[1] < roots[0] and roots[2] == 0, "root contact fades locally")
	Cover._stamp_root(roots, Vector2.ONE * (0.5 * Cover.MEADOW_TILE / size))
	_check(roots[0] == 255, "overlap keeps the strongest contact at a root")
	var map := Cover.Clearance.new()
	var edge := Plan.cell_bounds(Vector2i(2, 3)).position
	var box := PackedVector3Array([
		Vector3(-1, 0, -0.4), Vector3(1, 0, -0.4),
		Vector3(1, 0, 0.4), Vector3(-1, 0, 0.4)])
	var origin := Vector3(edge.x, 0, edge.y)
	var pose := Transform3D(Basis(Vector3.UP, PI * 0.5).scaled(Vector3.ONE * 2.0), origin)
	map.stamp(box, pose)
	for sign_value: float in [-1.0, 1.0]:
		_check(map.clearance(edge + Vector2(0.5, sign_value * 1.75)) == 0.0,
				"scaled and rotated footprint crosses cell boundaries")
		_check(map.clearance(edge + Vector2(sign_value * 1.5, 0)) > 0.5,
				"narrow side follows the rock rather than a bounding circle")
	var before := map.clearance(edge + Vector2(1.25, 0))
	map.stamp(box, Transform3D(Basis.IDENTITY, origin + Vector3.RIGHT * 1.5))
	_check(before > 0.0 and map.clearance(edge + Vector2(1.25, 0)) == 0.0
			and map.clearance(edge) == 0.0, "overlap keeps both rocks clear")
	var cover := Cover.new()
	cover._clearance = map
	var world := Plan.new(71)
	world.field = Plan.Field.new()
	world.field.heights.resize(Plan.Field.SIDE * Plan.Field.SIDE)
	world.field.track.resize(world.field.heights.size())
	var open := edge + Vector2(6.5, 6.5)
	world.field.heights.fill(2.0)
	_check(cover._replace_grass(world, open, 1.0, []), "continuous meadow replaces plain tufts")
	world.field.heights.fill(0.4)
	_check(not cover._replace_grass(world, open, 1.0, []), "retain sparse shore grass")
	_check(cover._replace_grass(world, edge, 1.0, []), "sparse grass also avoids rocks")
	print("PASS_meadow_clearance=", not failed)
	quit(int(failed))
