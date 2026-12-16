extends SceneTree

const Optics := preload("res://scripts/environment/optical_layers.gd")
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	_passed = _passed and ok


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	var optics := Optics.new()
	var lenses := _spawn_lenses(false)
	var count := optics.bind(camera, [])
	_check("overflow", count == Optics.CAPACITY + 1 and optics.overflow == 1)
	var first := optics._data.duplicate()
	_check("closest", first[0].z == -2 and first[12].z == -5 and first[16].z == -6)
	for lens in lenses:
		root.move_child(lens, 0)
	optics.bind(camera, [])
	_check("reorder", optics._data == first)
	lenses.front().position.x = 2.0
	_check("isolated_fifth", optics.bind(camera, []) == 5 and optics.overflow == 0 and optics._data[16].x == 2.0)
	lenses.front().position.x = 0.0
	lenses.back().hide()
	optics.bind(camera, [])
	_check("visibility", optics.overflow == 0 and optics._data[0].z == -3)
	camera.rotate_y(PI)
	_check("camera_change", optics.bind(camera, []) == 0)
	camera.rotate_y(-PI)
	for lens in lenses:
		lens.free()
	_check("release", optics.bind(camera, []) == 0)
	lenses = _spawn_lenses(true)
	optics.bind(camera, [])
	_check("creation_order", optics._data == first)
	for lens in lenses:
		lens.free()
	lenses = _spawn_lenses(true, Optics.MAX_INPUTS + 1)
	_check("mesh_fallback", optics.bind(camera, []) == Optics.MAX_INPUTS and lenses.back().layers == 1)
	lenses.front().hide()
	optics.bind(camera, [])
	_check("mesh_recovered", lenses.back().layers == 0)
	for lens in lenses:
		lens.free()
	quit(0 if _passed else 1)


func _spawn_lenses(reverse: bool, count := Optics.CAPACITY + 1) -> Array[MeshInstance3D]:
	var lenses: Array[MeshInstance3D] = []
	for i in count:
		var lens := MeshInstance3D.new()
		if i == 0 and not reverse:
			_check("missing_coverage", Optics.lens_error(lens).contains("coverage"))
		lens.mesh = QuadMesh.new()
		var material := ShaderMaterial.new()
		material.shader = preload("res://assets/shaders/space_slime.gdshader")
		lens.material_override = material
		if i == 0 and not reverse:
			_check("missing_radius", Optics.lens_error(lens).contains("radius"))
		material.set_shader_parameter("radius", 0.15)
		lens.position = Vector3(0, 0, -2 - i if reverse else -6 + i)
		root.add_child(lens)
		_check("register_%d_%d" % [int(reverse), i], Optics.register_lens(lens))
		lenses.append(lens)
	return lenses
