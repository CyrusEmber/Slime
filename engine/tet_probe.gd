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
	if ("verify_draw" in args and "gpu" not in args) or ("gpu" in args and (
			RenderingServer.get_rendering_device() == null
			or RenderingServer.get_current_rendering_method() != "forward_plus")):
		printerr("FAIL explicit GPU skin requires Forward+")
		quit(1)
		return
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
	var published := test.mesh
	for bad_point in [Vector3(0.2, 0.2, 0), Vector3(NAN, 0, 1), Vector3(0, INF, 1)]:
		var invalid := vertices.duplicate()
		invalid[3] = bad_point
		check(not test.call("set_tetrahedra", invalid, PackedInt32Array([0,1,2,3])), "flat or non-finite")
	var same_side := vertices.duplicate()
	same_side.append(Vector3(0.1, 0.1, 0.5))
	check(not test.call("set_tetrahedra", same_side, PackedInt32Array([0,1,2,3,0,2,1,4])), "overlapping face")
	check(not test.call("set_tetrahedra", same_side, PackedInt32Array([0,1,2,3])), "unused point")
	# Two solids meet only along edge 0-1. Four exterior triangles share that edge.
	var edge_only := vertices.duplicate()
	edge_only.append_array(PackedVector3Array([Vector3.DOWN, Vector3.FORWARD]))
	check(not test.call("set_tetrahedra", edge_only, PackedInt32Array([0,1,2,3,0,1,4,5])), "non-manifold edge")
	check(test.mesh == published and test.call("get_metrics").cells == 1, "invalid input changed geometry")
	if "inversion" in args:
		# Negative control. Pin the cell so an XPBD correction cannot repair
		# the deliberately flipped apex before the substep monitor sees it.
		root.add_child(test)
		for tick in 6:
			await physics_frame
		var before: Dictionary = test.call("get_metrics")
		for i in 4:
			PhysicsServer3D.soft_body_pin_point(test.get_physics_rid(), i, true)
		PhysicsServer3D.soft_body_move_point(test.get_physics_rid(), before.surface.find(3), Vector3.FORWARD)
		for tick in 4:
			await physics_frame
		var after: Dictionary = test.call("get_metrics")
		check(before.min_volume > 0 and after.steps > before.steps and after.min_volume < 0, "missed inversion")
		root.remove_child(test)
		check(not test.call("set_tetrahedra", vertices, PackedInt32Array()), "invalid replacement")
		check(test.call("get_metrics").steps == after.steps, "failed replacement lost sample")
		var cube := grid(Vector3i.ONE, false)
		check(test.call("set_tetrahedra", cube[0], cube[1]), "replace detached mesh")
		var fresh: Dictionary = test.call("get_metrics")
		check(fresh.cells == 6 and fresh.particles == 8 and fresh.steps == 0
				and fresh.min_volume == 1, "previous topology sample survived replacement")
		test.free()
		print("INVERSION detection valid ", valid)
		quit(0 if valid else 1)
		return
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
	var mesh_rids: Array[RID] = []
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
				var skin = load(get_script().resource_path.get_base_dir().path_join("gpu_skin.gd")).new()
				root.add_child(skin)
				var rest: PackedVector3Array = node.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				if not skin.bind_surface(node, rest, node.mesh):
					printerr("FAIL bind explicit mesh")
					quit(1)
					return
				var boundary: PackedInt32Array = node.call("get_metrics").surface
				check(skin.positions.get_size() == Vector2i(boundary.size(), 1)
						and skin.positions.get_format() == Image.FORMAT_RGBAF, "boundary position stream")
				mesh_rids.append(skin.mesh.get_rid())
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
		# The native mesh draws the completed step. Sample its positions
		# after Jolt advances, before submitting the independent skin.
		if not skins.is_empty():
			await process_frame
		for j in skins.size():
			var skin = skins[j]
			check(skin.upload(), "GPU boundary upload")
			check(mesh_rids[j].is_valid() and skin.mesh.get_rid() == mesh_rids[j], "persistent boundary mesh")
		if "verify_draw" in args:
			await RenderingServer.frame_pre_draw
			for skin in skins:
				if not skin.matches_draw_pose():
					printerr("FAIL stale boundary at draw ", i)
					quit(1)
					return
		if not frames.is_empty() and i % 2 == 0:
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(frames.path_join("%03d.png" % (i / 2))) == OK, "capture")
		if i == 88:
			a.call("set_stretch", 0.85, 1.0)
	if "gpu" in args:
		check(skins.size() == 2, "missing GPU boundary skins")
		for skin in skins:
			check(skin.uploads == 120, "missing GPU boundary uploads")
			print("GPU boundary points ", skin.positions.get_width(), " updates ", skin.uploads)
	for node in [a,b]:
		var state: Dictionary = node.call("get_metrics")
		print("TET ", state)
		check(state.min_volume > 0 and state.min_total_volume > 0 and state.contacts > 0, "external contact and orientation")
	print("TOPOLOGY valid ", valid)
	quit(0 if valid else 1)
