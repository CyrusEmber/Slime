extends "res://tests/batch_case.gd"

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
	_air_lifetime(camera)
	_air_warmup(camera)
	_case_done(0 if _passed else 1)


func _air_warmup(camera: Camera3D) -> void:
	var optics := Optics.new()
	var surface := ShaderMaterial.new()
	surface.shader = Shader.new()
	surface.shader.code = "shader_type spatial; uniform bool air_active; uniform sampler2D air_color;"
	_check("empty room skips warmup", not optics.warm_air(root, camera, surface))
	var field := MultiMeshInstance3D.new()
	field.multimesh = MultiMesh.new()
	field.multimesh.mesh = QuadMesh.new()
	field.multimesh.instance_count = 2
	field.multimesh.visible_instance_count = 0
	field.position = Vector3.FORWARD * 2.0
	Optics.register_air(field, true)
	root.add_child(field)
	optics.prepare_air(root, camera, surface, true)
	_check("no zero-count submission", not optics._air_view and not surface.get_shader_parameter("air_active"))
	var enabled := OS.get_environment("SLIME_AIR_WARMUP") != "0"
	_check("warmup switch", optics.warm_air(root, camera, surface) == enabled)
	var view := optics._air_view
	if enabled:
		_check("warmup never sampled", view and view.size == Optics.WARM_SIZE
				and not surface.get_shader_parameter("air_active"))
	field.multimesh.visible_instance_count = -1
	optics.prepare_air(root, camera, surface, true)
	_check("restore full target before use", optics._air_view and (not enabled or view == optics._air_view)
			and optics._air_view.size == Vector2i(root.get_visible_rect().size)
			and surface.get_shader_parameter("air_active") and not optics.warm_air(root, camera, surface))
	field.free()
	optics.prepare_air(root, camera, surface, false)


func _air_lifetime(camera: Camera3D) -> void:
	var optics := Optics.new()
	var effect := MeshInstance3D.new()
	effect.position = Vector3.FORWARD * 2.0
	Optics.register_air(effect, true)
	root.add_child(effect)
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = "shader_type spatial; uniform bool air_active; uniform sampler2D air_color;"
	optics.prepare_air(root, camera, material, true)
	var expected := Vector2i(root.get_visible_rect().size)
	var view := optics._air_view
	_check("air_created", view != null and view.size == expected)
	if not view:
		effect.free()
		return
	optics.prepare_air(root, camera, material, false)
	_check("air_crossing", optics._air_view == view and view.size == expected)
	optics._release_idle = true
	optics._keep_waterline = true
	optics._air_last_use -= Optics.AIR_AWAY_MS
	camera.position.x += 64.0
	optics.prepare_air(root, camera, material, false)
	_check("air_near_boundary", view.size == expected)
	camera.position.x += 0.01
	optics.prepare_air(root, camera, material, false, true)
	_check("air_long_cut", view.size == Optics.IDLE_SIZE)
	camera.position.x = 0.0
	optics.prepare_air(root, camera, material, true)
	optics._release_idle = false
	optics._air_last_use -= Optics.AIR_IDLE_MS
	optics.prepare_air(root, camera, material, false)
	_check("air_fallback", view.size == expected)
	optics._release_idle = true
	var last_use := optics._air_last_use
	for tick in 5:
		optics.prepare_air(root, camera, material, false, true)
	_check("air_waterline", view.size == expected and not material.get_shader_parameter("air_active")
			and optics._air_last_use == last_use)
	optics.prepare_air(root, camera, material, false)
	_check("air_leaves_waterline", view.size == Optics.IDLE_SIZE)
	optics.prepare_air(root, camera, material, true)
	optics._air_last_use -= Optics.AIR_IDLE_MS
	optics._air_last_use -= Optics.AIR_WATERLINE_MS
	optics.prepare_air(root, camera, material, false, true)
	_check("air_waterline_expires", view.size == Optics.IDLE_SIZE)
	optics.prepare_air(root, camera, material, false, true)
	_check("air_waterline_stays_idle", view.size == Optics.IDLE_SIZE)
	optics.prepare_air(root, camera, material, true)
	optics._air_last_use -= Optics.AIR_IDLE_MS
	optics.prepare_air(root, camera, material, false)
	_check("air_idle", optics._air_view == view and view.size == Optics.IDLE_SIZE
			and view.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	optics.prepare_air(root, camera, material, true)
	_check("air_resume", optics._air_view == view and view.size == expected
			and view.render_target_update_mode == SubViewport.UPDATE_ONCE)
	effect.free()
	optics.prepare_air(root, camera, material, false)
	_check("air_release", not optics._air_view and not optics._air_camera and not optics._air_depth
			and view.is_queued_for_deletion())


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
