extends "res://tests/batch_case.gd"

const Cards := preload("res://scripts/render/crown_impostors.gd")
var _ok := true


func _check(label: String, good: bool) -> void:
	print("PASS_", label, "=", good)
	_ok = _ok and good


func _initialize() -> void:
	if not ClassDB.class_exists(&"SlimeProxyMesh"):
		_check("missing_native", not Cards.new().bake(ArrayMesh.new(), null))
		_case_done(1 if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1" else 0)
		return
	var native: RefCounted = ClassDB.instantiate(&"SlimeProxyMesh")
	var box := AABB(Vector3(-1.0, -0.5, -0.5), Vector3(2.0, 1.0, 1.0))
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -0.5, 0), Vector3(0, 0.5, 0),
			Vector3(1, -0.5, 0), Vector3(0, 0, 0.5)])
	data[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.UP])
	data[Mesh.ARRAY_COLOR] = PackedColorArray([Color.RED, Color.BLUE, Color.GREEN, Color.WHITE])
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 1, 3, 1, 2, 3, 0, 2, 3])
	var raw: PackedByteArray = native.crown_atlas(data, box, 24, 8)
	_check("layout", raw.size() == 24 * 24 * 8 * 7 * 8)
	var counts := PackedInt32Array()
	var padded := true
	for row in 7:
		for column in 8:
			var count := 0
			for y in 24:
				for x in 24:
					var i := (row * 24 + y) * 192 + column * 24 + x
					if raw[i * 4 + 3]:
						count += 1
						padded = padded and x > 0 and y > 0 and x < 23 and y < 23
			counts.append(count)
	_check("directions", counts.count(0) == 0 and counts[24] > counts[26] and padded)
	_check("stable", raw == native.crown_atlas(data, box, 24, 8))
	_check_batch(data)
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([7, 0, 1])
	_check("fallback", native.crown_atlas(data, box, 24, 8).is_empty()
			and native.crown_atlas(data, AABB(), 24, 8).is_empty())
	_check("crown_impostor", _ok)
	_case_done(0 if _ok else 1)


func _check_batch(data: Array) -> void:
	var source := ArrayMesh.new()
	source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	var bank := Cards.new()
	var foliage := ShaderMaterial.new()
	foliage.shader = Cards.SHADER
	foliage.set_shader_parameter(&"weather_history", Vector3(0.65, 0.25, 0.1))
	var prepared := bank.bake(source, foliage)
	_check("baked", prepared and bank.bytes > 0)
	if not prepared:
		return
	var previous := bank.bytes
	var card: Cards.Card = bank.cards[source]
	_check("shared", bank.bake(source, foliage) and previous == bank.bytes
			and card.material.get_shader_parameter(&"weather_history") == Vector3(0.65, 0.25, 0.1))
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = MultiMesh.new()
	batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	batch.multimesh.instance_count = 7
	batch.multimesh.visible_instance_count = 5
	_check("distant", bank.apply(batch, source, foliage, true) and batch.multimesh.mesh == card.mesh
			and batch.material_override == card.material and card.mesh.custom_aabb == source.get_aabb())
	var other := BoxMesh.new()
	_check("recycled", not bank.apply(batch, other, foliage, false) and batch.multimesh.mesh == other
			and batch.material_override == foliage and batch.multimesh.visible_instance_count == 5)
	bank.apply(batch, source, foliage, true)
	bank.uniform(&"shore_mirror_plane", Vector2(1, -1))
	_check("mirror", card.material.get_shader_parameter(&"shore_mirror_plane") == Vector2(1, -1))
	card.material.set_shader_parameter(&"directions", null)
	_check("missing_map", not bank.apply(batch, source, foliage, true)
			and batch.multimesh.mesh == source and batch.material_override == foliage)
	batch.free()
