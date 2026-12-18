extends SceneTree

var valid := true


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		valid = false


# Split each voxel into six conforming tets along its body diagonal.
func grid(size: Vector3i, notch: bool) -> Array:
	var points := PackedVector3Array()
	var cells := PackedInt32Array()
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for x in size.x:
		for y in size.y:
			if notch and x == 1 and y == 1:
				continue
			for z in size.z:
				var o := Vector3(x, y, z)
				for a in 3:
					for b in 3:
						if a == b:
							continue
						for corner in [o, o + axes[a], o + axes[a] + axes[b], o + Vector3.ONE]:
							var p := (Vector3(corner) - Vector3(size) / 2) * 0.3
							if not points.has(p):
								points.append(p)
							cells.append(points.find(p))
	return [points, cells]


func _initialize() -> void:
	call_deferred("run")


func make(data: Array, x: float) -> SoftBody3D:
	var body: SoftBody3D = ClassDB.instantiate("SlimeCage3D")
	check(body.call("set_tetrahedra", data[0], data[1]), "valid mesh")
	body.simulation_precision = 5
	body.linear_stiffness = 0.6
	body.total_mass = 1
	body.damping_coefficient = 0
	body.position.x = x
	root.add_child(body)
	return body


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var frames := ""
	for arg in args:
		if arg.begins_with("frames="):
			frames = arg.trim_prefix("frames=")
	PhysicsServer3D.area_set_param(root.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	var test: SoftBody3D = ClassDB.instantiate("SlimeCage3D")
	var vertices := PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP, Vector3.BACK])
	for bad in [[], [0,1,2], [0,1,2,2], [0,1,2,4], [-1,1,2,3], [0,1,2,3,0,1,3,2]]:
		check(not test.call("set_tetrahedra", vertices, PackedInt32Array(bad)), "invalid cell")
	check(test.call("set_tetrahedra", vertices, PackedInt32Array([0,2,1,3])), "reverse orientation")
	check(test.call("get_metrics").faces == 4, "single tetrahedron")
	test.free()
	var data := grid(Vector3i(3,2,2), false)
	var notch := grid(Vector3i(2,2,1), true)
	var a := make(data, -0.85)
	var b := make(notch, 0.85)
	var ma: Dictionary = a.call("get_metrics")
	var mb: Dictionary = b.call("get_metrics")
	check(ma.cells == 72 and ma.faces == 64 and ma.surface.size() == 34 and ma.particles == 36, "two interior nodes")
	check(mb.cells == 18 and mb.faces == 28 and mb.surface.size() == 16, "concave boundary")
	check(not a.call("set_tetrahedra", data[0], data[1]), "live mutation")
	var skins := []
	if DisplayServer.get_name() != "headless":
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 1.75
		camera.position = Vector3(1.8, 1.7, 6)
		root.add_child(camera)
		camera.look_at(Vector3.ZERO)
		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-40, -35, 0)
		root.add_child(light)
		for node in [a, b]:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color("41bdf4") if node == a else Color("ff915d")
			node.material_override = mat
			if "gpu" in args:
				var skin = load("res://engine/gpu_skin.gd").new()
				root.add_child(skin)
				var rest: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				check(skin.bind_surface(node, rest, node.mesh), "bind explicit mesh")
				skins.append(skin)
	for i in 6:
		await physics_frame
	for node in [a,b]:
		var state: Dictionary = node.call("get_metrics")
		for i in state.surface.size():
			var rest: Vector3 = (data if node == a else notch)[0][state.surface[i]]
			check(node.get_point_transform(i).distance_to(rest + Vector3.RIGHT * (-0.85 if node == a else 0.85)) < 0.001, "remap")
	a.apply_central_impulse(Vector3.RIGHT * 0.7)
	b.apply_central_impulse(Vector3.LEFT * 0.7)
	for i in 120:
		await physics_frame
		for skin in skins:
			check(skin.upload(), "GPU boundary upload")
		if not frames.is_empty() and i % 2 == 0:
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(frames.path_join("%03d.png" % (i / 2))) == OK, "capture")
		if i == 88:
			a.call("set_stretch", 0.85, 1.0)
	for node in [a,b]:
		var state: Dictionary = node.call("get_metrics")
		print("TET ", state)
		check(state.min_volume > 0 and state.contacts > 0, "external contact and orientation")
	print("TOPOLOGY valid ", valid)
	quit(0 if valid else 1)
