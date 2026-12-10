extends SceneTree

const WW = preload("res://scripts/environment/water_waves.gd")

func _initialize() -> void:
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	var cfg: Dictionary = environment["water"]
	print("=== TEST: water waves ===")
	var ok := true

	var sum_t0 := 0.0
	var p := Vector2(0.0, 0.0)
	for t in [0.0, 0.37, 11.5]:
		var o := WW.offset(cfg, p, t)
		sum_t0 += o.length()
	var o5 := WW.offset(cfg, Vector2(5.0, 0.0), 0.37)
	sum_t0 += o5.length()
	print("wave_sum=%.6f" % sum_t0)
	ok = ok and sum_t0 > 0.001

	var y_origin := WW.surface_y(cfg, Vector2.ZERO, 0.37)
	var y_east := WW.surface_y(cfg, Vector2(5.0, 0.0), 0.37)
	print("surface_y origin=%.6f east=%.6f" % [y_origin, y_east])
	ok = ok and abs(y_origin) < 1.0 and abs(y_east) < 1.0

	var n := WW.normal(cfg, Vector2(2.0, 1.0), 0.37)
	print("normal=(%.4f,%.4f,%.4f) len=%.4f" % [n.x, n.y, n.z, n.length()])
	ok = ok and abs(n.length() - 1.0) < 0.001 and n.y > 0.0

	var mesh := load("res://assets/models/slime_ball.obj") as Mesh
	var areas := WW.vertex_areas(mesh)
	var area_sum := 0.0
	for a in areas:
		area_sum += a
	var aabb := mesh.get_aabb()
	var aabb_area := (aabb.size.x * aabb.size.y + aabb.size.y * aabb.size.z + aabb.size.x * aabb.size.z) * 2.0
	print("area_sum=%.4f aabb_area=%.4f" % [area_sum, aabb_area])
	ok = ok and area_sum > 0.0 and area_sum < aabb_area * 4.0

	var normals := WW.vertex_normals(mesh)
	print("vertex_normals count=%d verts=%d" % [normals.size(), mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size()])
	ok = ok and normals.size() == (mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	print("PASS_waves=%s (sum>0, normal unit, areas sane)" % str(ok))
	quit(0 if ok else 1)
