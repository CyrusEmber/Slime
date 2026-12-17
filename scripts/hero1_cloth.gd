extends Node3D

const COLUMNS := 17
const ROWS := 25
const TOP := 0.952
const DROP := TOP - 0.024
const GUARDS := [
	[Vector3(0, 0.777, 0), 0.106, 0.335],
	[Vector3(0, 0.595, 0), 0.111, 0.245],
	[Vector3(0.105, 0.334, -0.016), 0.086, 0.605],
	[Vector3(-0.105, 0.334, -0.016), 0.086, 0.605],
]

var skeleton: Skeleton3D
var cape: GPUClothSolver
var nape: SpringBoneSimulator3D
var rest := PackedVector3Array()
var _last_position: Vector3
var _velocity := Vector3.ZERO
var _wind := Vector3.ZERO


func fit(model: Node3D) -> void:
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	nape = SpringBoneSimulator3D.new()
	skeleton.add_child(nape)
	nape.setting_count = 1
	nape.set_root_bone_name(0, "Nape0")
	nape.set_end_bone_name(0, "Nape2")
	nape.set_center_from(0, SpringBoneSimulator3D.CENTER_FROM_BONE)
	nape.set_center_bone_name(0, "Neck")
	nape.set_stiffness(0, 5.5)
	nape.set_drag(0, 0.53)
	nape.reset()
	_fit_cape(model)


func _fit_cape(model: Node3D) -> void:
	cape = GPUClothSolver.new()
	_last_position = global_position
	cape.substeps = 3
	cape.solver_iterations = 6
	cape.stiffness = 1.0
	cape.bend_stiffness = 0.75
	cape.damping = 0.971
	cape.inertia_scale = Vector3.ZERO
	cape.rotational_inertia_scale = 0.028
	cape.max_travel_distance = 0.55
	cape.wind_turbulence = 0.0
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.FORWARD)
	surface.set_tangent(Plane(Vector3.RIGHT, 1.0))
	for row in ROWS:
		var t := float(row) / (ROWS - 1)
		for col in COLUMNS:
			var u := 2.0 * col / (COLUMNS - 1) - 1.0
			var p := Vector3(u * (0.14 + 0.17 * t), TOP - DROP * t,
					-0.126 - 0.13 * t * t + (0.012 + 0.105 * t * t) * u * u)
			var i := rest.size()
			rest.append(p)
			surface.set_color(Color(smoothstep(0.0, 0.16, t), 0, 0))
			surface.set_uv(Vector2(u * 0.5 + 0.5, t))
			surface.add_vertex(p)
			if row == 0:
				var pin := Marker3D.new()
				pin.position = p
				cape.add_child(pin)
				cape.pin_targets.append(cape.get_path_to(pin))
			elif col > 0:
				for index in [i - COLUMNS - 1, i - COLUMNS, i, i - COLUMNS - 1, i, i - 1]:
					surface.add_index(index)
	var proxy := MeshInstance3D.new()
	proxy.mesh = surface.commit()
	proxy.hide()
	cape.add_child(proxy)
	cape.target_mesh = cape.get_path_to(proxy)
	for guard in GUARDS:
		var capsule := GPUClothCollider.new()
		capsule.position = guard[0]
		capsule.radius = guard[1] + 0.016
		capsule.height = guard[2] + 0.032
		cape.add_child(capsule)
		cape.collider_targets.append(cape.get_path_to(capsule))
	add_child(cape)
	var image := Image.create_from_data(COLUMNS, ROWS, false, Image.FORMAT_RGBF, rest.to_byte_array())
	var rest_pose := ImageTexture.create_from_image(image)
	var positions: Texture2D = proxy.get_active_material(0).get_shader_parameter("positions_tex")
	for part in ["Cape", "Mantle", "Hood"]:
		var mesh := model.find_child(part, true, false) as MeshInstance3D
		var wool := mesh.get_active_material(0) as StandardMaterial3D
		var fabric := ShaderMaterial.new()
		fabric.shader = preload("res://scripts/hero1_cape.gdshader")
		fabric.set_shader_parameter("albedo", wool.albedo_texture)
		fabric.set_shader_parameter("roughness", wool.roughness)
		fabric.set_shader_parameter("grid", Vector2i(COLUMNS, ROWS))
		fabric.set_shader_parameter("top", TOP)
		fabric.set_shader_parameter("drop", DROP)
		fabric.set_shader_parameter("positions", positions)
		fabric.set_shader_parameter("rest_pose", rest_pose)
		fabric.set_shader_parameter("upper", part != "Cape")
		mesh.material_override = fabric
		mesh.extra_cull_margin = cape.max_travel_distance


func wind(world_force: Vector3) -> void:
	_wind = world_force


func _process(delta: float) -> void:
	if not cape or delta <= 0.0:
		return
	var velocity := (global_position - _last_position) / delta
	var acceleration := (velocity - _velocity) / delta
	_last_position = global_position
	_velocity = velocity
	cape.wind = _wind * 1.6 - velocity * (1.8 + velocity.length()) - acceleration.limit_length(65.0)
	nape.external_force = (cape.wind * 0.008).limit_length(0.09)
