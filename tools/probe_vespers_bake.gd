extends SceneTree
## capture.py --script res://tools/probe_vespers_bake.gd -- <output> <scratch> <original|trial>

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var args := OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(3840, 2160)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	entry.get_node("Islet").pilgrim_armor = true
	root.add_child(entry)
	current_scene = entry
	root.size = Vector2i(3840, 2160)
	var island := entry.get_node("Islet")
	var knight := island.get_node("WestTerrace/Hero1")
	var sword: Node3D = knight.sword
	var blade := sword.get_node("01 · Blade | Folded steel, ash and cinders") as MeshInstance3D
	var ash := sword.get_node("01b · Cinders | 碎炭与余星") as MeshInstance3D
	if args[2] != "original":
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(args[2] + "/vespers.glb", state) != OK:
			quit(1)
			return
		var trial := doc.generate_scene(state)
		var low := trial.get_node(NodePath(blade.name)) as MeshInstance3D
		if trial.get_child_count() != 14 or low.transform != blade.transform:
			quit(2)
			return
		var total := 0
		for part: MeshInstance3D in trial.get_children():
			var live := sword.get_node(NodePath(part.name)) as MeshInstance3D
			if not live or live.transform != part.transform:
				quit(2)
				return
			var overrides := {}
			for slot in live.mesh.get_surface_count():
				if live.get_surface_override_material(slot):
					overrides[live.mesh.surface_get_material(slot).resource_name] = live.get_surface_override_material(slot)
					live.set_surface_override_material(slot, null)
			live.mesh = part.mesh
			for slot in live.mesh.get_surface_count():
				total += live.mesh.surface_get_array_index_len(slot) / 3
				var label := live.mesh.surface_get_material(slot).resource_name
				if overrides.has(label):
					live.set_surface_override_material(slot, overrides[label])
		var report = JSON.parse_string(FileAccess.get_file_as_string(args[2] + "/report.json"))
		if total != int(report.candidate):
			quit(2)
			return
		print("BLADE total ", total)
		blade.set_surface_override_material(0, load(args[2] + "/finish.res"))
		if not blade.get_active_material(0) is ShaderMaterial:
			quit(2)
			return
		ash.free()
		trial.free()
		state = null
		doc = null
	for frame in 55:
		await process_frame
	if root.size != Vector2i(3840, 2160) or not knight.visible:
		quit(4)
		return
	var camera: Camera3D = island.camera
	camera.set_physics_process(false)
	island.set_weather("sunset")
	for ui in entry.find_children("*", "CanvasLayer", true, false):
		ui.visible = false
	for ui in entry.find_children("*", "Control", true, false):
		ui.visible = false
	for ui in entry.find_children("*", "Label3D", true, false):
		ui.visible = false
	root.scaling_3d_scale = 1.0
	print("BLADE surfaces ", blade.mesh.get_surface_count(), " first ", blade.mesh.surface_get_array_index_len(0) / 3)
	var views := {"worn": [], "whole": [0.545, 1.22, 0], "tip": [0.108, 0.26, 3],
			"steel": [0.40, 0.225, 0], "reverse": [0.40, 0.225, 180],
			"ridge": [0.54, 0.29, 62], "guard": [0.727, 0.285, -8], "heat": [0.40, 0.225, 0],
			"hilt": [0.968, 0.32, 12], "cross": [0.814, 0.495, 10]}
	var show := []
	for view in views:
		if view == "worn":
			camera.look_at_from_position(knight.to_global(Vector3(0.32, 0.65, 1.7)), knight.to_global(Vector3(0, 0.59, 0.19)), Vector3.UP)
			camera.fov = 49
		else:
			if view == "hilt":
				knight.sunset._burn(0.0)
			if view == "whole":
				for piece in knight.find_children("*", "GeometryInstance3D", true, false):
					if piece.visible and not sword.is_ancestor_of(piece):
						show.append(piece)
						piece.visible = false
			if view == "heat":
				knight.set_physics_process(false)
				if not knight.swing_vespers(true):
					quit(6)
					return
				knight.sunset._burn(1.56)
				if args[2] != "original" and blade.get_active_material(0).get_shader_parameter("phase").x < 0.9:
					quit(6)
					return
			var settings: Array = views[view]
			var center := Vector3(0, settings[0], 0)
			var angle := deg_to_rad(float(settings[2]))
			var offset := Vector3(sin(angle), 0, cos(angle)) * 0.42
			camera.look_at_from_position(sword.to_global(center + offset), sword.to_global(center),
					sword.global_basis * (Vector3.RIGHT if view == "reverse" else Vector3.LEFT))
			camera.fov = rad_to_deg(2.0 * atan(settings[1] * 9.0 / 16.0 / 0.84))
		for i in 12:
			await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(args[0] + "/" + view + ".png") != OK:
			quit(3)
			return
		print("BLADE ", view)
	for piece in show:
		piece.visible = true
	root.size = Vector2i(1920, 1080)
	camera.look_at_from_position(knight.to_global(Vector3(0.46, 0.82, 1.94)), knight.to_global(Vector3(0, 0.63, 0.20)), Vector3.UP)
	camera.fov = 48
	for i in 210:
		if knight.sunset and knight.sunset.advance(1.0 / 60.0):
			knight.sunset = null
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			if root.get_texture().get_image().save_jpg(args[1] + "/%03d.jpg" % (i / 2), 0.98) != OK:
				quit(5)
				return
	if knight.sunset or (args[2] != "original" and blade.get_active_material(0).get_shader_parameter("phase") != Vector2.ZERO):
		quit(7)
		return
	entry.queue_free()
	await process_frame
	await process_frame
	quit()
