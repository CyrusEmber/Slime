extends MultiMeshInstance3D

## A short spray with a fast stem-first tumble and a slower fluttering descent.
var _age := 0.0


func scatter(point: Vector3, direction: Vector3, strength: float) -> void:
	global_transform = Transform3D(Basis.looking_at(direction), point)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		surface.add_vertex(Vector3(0, 0, -0.09))
		surface.add_vertex(Vector3(0.037 * side, 0.014, 0.017))
		surface.add_vertex(Vector3(0, 0, 0.08))
	surface.generate_normals()
	var tint := StandardMaterial3D.new()
	tint.cull_mode = BaseMaterial3D.CULL_DISABLED
	tint.vertex_color_use_as_albedo = true
	tint.backlight_enabled = true
	tint.backlight = Color("82743b")
	surface.set_material(tint)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = surface.commit()
	multimesh.instance_count = 6 + roundi(9 * strength)
	for i in multimesh.instance_count:
		multimesh.set_instance_color(i, Color("c6b65a").lerp(Color("5d8441"), fmod(i * 0.618, 1.0)))
	_process(0.0)


func _process(delta: float) -> void:
	_age += delta
	if _age > 1.45:
		queue_free()
		return
	for i in multimesh.instance_count:
		var phase := i * 2.4
		var spread := 1.0 - exp(-3.2 * _age)
		var turn := phase + _age * (6.8 + sin(phase) * 2.4)
		var at := Vector3(sin(phase) * (0.22 + spread) + 0.14 * sin(turn),
				1.25 + 0.55 * cos(phase) + 0.5 * spread - 2.25 * _age,
				0.24 + 0.45 * cos(phase) + spread * 0.58)
		var scale_factor := smoothstep(-0.22, 0.12, at.y) * (0.85 + 0.3 * sin(phase))
		var pose := Basis.from_euler(Vector3(sin(turn) * 0.95, turn, turn * 1.35))
		multimesh.set_instance_transform(i, Transform3D(pose.scaled(Vector3.ONE * scale_factor), at))
