extends "res://tests/batch_case.gd"

const Proxy := preload("res://scripts/pcg/world_occlusion.gd")
const House := preload("res://scripts/pcg/ember/house_mesh.gd")
var _passed := true


func _check(ok: bool, message: String) -> void:
	if not ok:
		_passed = false
		push_error(message)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original := root.use_occlusion_culling
	var expected := "--no-world-occlusion" not in OS.get_cmdline_user_args()
	for initial: bool in [false, true]:
		root.use_occlusion_culling = initial
		var region := preload("res://scripts/pcg/valley_region.gd").new()
		root.add_child(region)
		region._sync_occlusion(false)
		_check(root.use_occlusion_culling == initial, "preview leaves viewport untouched")
		region._sync_occlusion(true)
		region._sync_occlusion(true)
		_check(root.use_occlusion_culling == expected, "play uses requested occlusion mode")
		region.free()
		_check(root.use_occlusion_culling == initial, "unload restores previous viewport setting")
	root.use_occlusion_culling = original

	var skin := preload("res://scripts/slime_forms/gel_skin.gd").new()
	_check(skin.ignore_occlusion_culling, "stair occluders must not discard the player skin")
	skin.free()

	var host_source := FileAccess.get_file_as_string("res://scripts/environment/crest_host.gd")
	_check(not host_source.is_empty() and not host_source.contains("coast_occluder")
			and not host_source.contains("IslandOcclusion"), "water never controls the static island proxy")
	var ground := Proxy.new()
	var points := PackedVector3Array()
	var row := 2 * Proxy.BLOCK + 1
	for z in row:
		for x in row:
			points.append(Vector3(x, 16, z))
	ground.terrain(points, row, 0.0)
	_check(ground.faces.size() == 24, "four two-triangle flat terrain blocks")
	points[3 * row + 5].y = 7.0
	var slope := Proxy.new()
	slope.terrain(points, row, 0.0)
	_check(slope.faces.size() > 24, "local relief refines the affected block")
	_check_bounds(slope.faces, points, row)
	points[3 * row + 5].y = 0.0
	var shore := Proxy.new()
	shore.terrain(points, row, 0.0)
	_check(not shore.faces.is_empty(), "high land survives beside the shore")
	_check_bounds(shore.faces, points, row)
	var ridge := Proxy.new()
	for sample in points.size():
		points[sample].y = 20.0 if absf(points[sample].x - 16.0) <= 5.0 else 5.0
	ridge.terrain(points, row, 0.0)
	_check_bounds(ridge.faces, points, row)
	var peak := 0.0
	for vertex in ridge.faces:
		peak = maxf(peak, vertex.y)
	_check(peak > 19.0, "narrow ridge rises above the original block minimum")
	_districts()
	var wall := Proxy.new()
	for side: int in [-1, 1]:
		wall.panel(Transform3D(Basis.from_scale(Vector3(4, 3, 0.25)), Vector3(3 * side, 1.5, 0)))
	_check(wall.faces.size() == 12, "two wall sections")
	for i in range(0, wall.faces.size(), 3):
		var sign_x := signf(wall.faces[i].x)
		for p in wall.faces.slice(i, i + 3):
			_check(p.x * sign_x >= 1.0, "open gate stays clear")
	var roof := Proxy.new()
	roof.panel(Transform3D(Basis(Vector3.RIGHT, 0.45).scaled_local(Vector3(6, 0.1, 3)), Vector3.UP * 4))
	_check(roof.faces.size() == 6, "sloping roof")
	var house := House.new()
	house.pose.origin = Vector3.RIGHT * 10
	var batch := House.Batch.new()
	batch.vertices = PackedVector3Array([Vector3.ZERO, Vector3.UP * 2, Vector3.RIGHT * 3,
			Vector3.LEFT * 5])
	batch.indices = PackedInt32Array([0, 1, 2, 0, 1, 3])
	batch.far = PackedInt32Array([0, 1, 2])
	house.groups = {House.GLASS: batch, House.STONE: batch}
	var proxy := Proxy.new()
	proxy.houses([house])
	_check(proxy.faces.size() == 3 and proxy.faces[0].x == 10, "no glazing or near-only detail")
	var host := Node3D.new()
	proxy.attach(host, "BuildingOcclusion")
	var child := host.get_child(0) as OccluderInstance3D
	_check(child and child.occluder.vertices == proxy.faces and child.occluder.indices.size() == 3,
			"array occluder attached in owner space")
	host.free()
	print("PASS_world_occlusion=", _passed)
	_case_done(0 if _passed else 1)


func _check_bounds(faces: PackedVector3Array, points: PackedVector3Array, row: int) -> void:
	for i in range(0, faces.size(), 6):
		var a := faces[i]
		var d := faces[i + 5]
		var low := INF
		for z in range(int(a.z), int(d.z) + 1):
			for x in range(int(a.x), int(d.x) + 1):
				low = minf(low, points[z * row + x].y)
		for p in faces.slice(i, i + 6):
			_check(p.y <= low - 0.099 and p.y > 2.0, "safe at all ground resolutions")


func _districts() -> void:
	var kit := preload("res://scripts/gen/kingdom_parts.gd").new()
	kit.playable = true
	for i in 400:
		if i == 317:
			kit._moving = kit.motion.pivot(kit.Action.SAILS, Transform3D.IDENTITY, Vector3.ZERO)
		kit._box(Vector3(i % 40, 0, i / 40), Vector3.ONE, Color(i / 400.0, 0.1, 0.2))
		kit._moving = null
	kit._box(Vector3.ZERO, Vector3(40, 1, 30), Color.WHITE)
	var key := kit.MASONRY + "_box"
	var source: Dictionary = kit._groups[key]
	var groups := kit._draw_groups()
	_check(groups.size() == 3 and groups.has(key + "__span"), "two districts and one foundation")
	var seen := {}
	for group: Dictionary in groups.values():
		for i in group.poses.size():
			var pose: Transform3D = group.poses[i]
			_check(not seen.has(pose), "unique placement")
			seen[pose] = group.tints[i]
	for i in source.poses.size():
		_check(seen.get(source.poses[i]) == source.tints[i], "matching transform and tint")
	var piece := kit.motion.joints[0].pieces[0]
	_check(groups[piece.group].poses[piece.index] == source.poses[317], "joint follows its original piece")
