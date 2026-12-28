extends "res://tests/batch_case.gd"
const Cluster := preload("res://scripts/render/building_hlod.gd")
const House := preload("res://scripts/pcg/ember/house_mesh.gd")
var _ok := true


func _check(label: String, good: bool) -> void:
	print("PASS_", label, "=", good)
	_ok = _ok and good


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ClassDB.class_exists(&"SlimeProxyMesh"):
		_check("script_fallback", Cluster.prepare([]).is_empty())
		_case_done(1 if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1" else 0)
		return
	var models: Array[House] = []
	var host := Node3D.new()
	root.add_child(host)
	var glass := House.glazing()
	for i in 4:
		var lot := House.new()
		lot.id = "fixture_%d" % i
		lot.pose = Transform3D(Basis(Vector3.UP, i * 0.5), Vector3(2 * i, 0.0, 0.0))
		var batch := House.Batch.new()
		var face := {"indices": [0, 2, 1], "points": PackedVector3Array([Vector3.ZERO, Vector3.RIGHT,
				Vector3.UP]), "normal": Vector3.BACK, "axis": Vector3.RIGHT,
				"uv": PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])}
		batch.append_face(face, Transform3D.IDENTITY, Color.RED, false, false)
		batch.append_face(face, Transform3D.IDENTITY.translated(Vector3.BACK), Color.BLUE, false, true)
		lot.groups[House.GLASS] = batch
		lot.attach(host, null, glass)
		models.append(lot)
	var records := Cluster.prepare(models)
	_check("baked", records.size() == 1 and records[0].lots.size() == 4)
	if not _ok:
		host.free()
		_case_done(1)
		return
	var data: Array = records[0].surfaces[House.GLASS]
	var exact: bool = data[Mesh.ARRAY_INDEX].size() == 12 and data[Mesh.ARRAY_VERTEX].size() == 12
	for i in 4:
		var lot := models[i]
		var index := i * 3 + 2
		var tangent := Vector3(data[Mesh.ARRAY_TANGENT][index * 4], data[Mesh.ARRAY_TANGENT][index * 4 + 1],
				data[Mesh.ARRAY_TANGENT][index * 4 + 2])
		exact = exact and data[Mesh.ARRAY_VERTEX][index].is_equal_approx(lot.pose * Vector3.RIGHT) \
				and data[Mesh.ARRAY_COLOR][index] == Color.RED and data[Mesh.ARRAY_TEX_UV][index] == Vector2.RIGHT \
				and tangent.is_equal_approx(lot.pose.basis.x) and data[Mesh.ARRAY_NORMAL][index].is_equal_approx(lot.pose.basis.z)
	_check("packed_seams", exact)
	var broken := records.duplicate(true)
	broken[0].surfaces.clear()
	Cluster.attach(host, broken)
	_check("missing", host.get_child_count() == 4 and host.get_child(0).visibility_parent.is_empty())
	Cluster.attach(host, records)
	var cluster := get_first_node_in_group(Cluster.GROUP) as Cluster
	_check("parent", cluster and cluster.triangles == 4 and cluster.detail.size() == 4
			and cluster.detail[2].get_node(cluster.detail[2].visibility_parent) == cluster)
	if cluster:
		cluster.enable(false)
		_check("disable", not cluster.visible and cluster.detail[1].visibility_parent.is_empty())
		cluster.enable(true)
		cluster.retire()
		cluster.enable(true)
		_check("unavailable", not cluster.visible and cluster.detail[2].visibility_parent.is_empty())
	models[0].groups[House.GLASS].far = PackedInt32Array([3, 4, 998])
	_check("bad_indices", Cluster.prepare(models).is_empty())
	host.free()
	_check("building_hlod", _ok)
	_case_done(0 if _ok else 1)
