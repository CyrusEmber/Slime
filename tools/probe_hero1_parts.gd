extends SceneTree
## Run via capture.py --script res://tools/probe_hero1_parts.gd -- <shots> <scratch> <trial folder|original> --4k
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(2485)
	var args := OS.get_cmdline_user_args()
	if args[2] != "original":
		# Redirect only the capture process before loading the game scene.
		var files := load("res://addons/hero1_export/files.gd") as GDScript
		var hook := "return select_files(part, folder, derived)"
		if not files.source_code.contains(hook):
			quit(9)
			return
		files.source_code = files.source_code.replace(hook, "var result := select_files(part, folder, derived)\n\tresult.file = OS.get_cmdline_user_args()[2] + '/' + part + '.glb'\n\treturn result")
		if files.reload() != OK:
			quit(9)
			return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(3840,2160)
	var entry := (load("res://scenes/play_test.tscn") as PackedScene).instantiate()
	root.add_child(entry)
	current_scene = entry
	root.size = Vector2i(3840,2160)
	var island := entry.get_node("Islet")
	var knight := island.get_node("WestTerrace/Hero1")
	for frame in 55:
		await process_frame
	if root.size != Vector2i(3840,2160) or not knight.visible:
		quit(4)
		return
	var camera: Camera3D = island.camera
	camera.set_physics_process(false)
	island.set_weather("sunset")

	for ui in entry.find_children("*","CanvasLayer",true,false):
		ui.visible = false
	for ui in entry.find_children("*","Control",true,false):
		ui.visible = false
	for ui in entry.find_children("*","Label3D",true,false):
		ui.visible = false
	root.scaling_3d_scale = 1.0
	var plate := knight.find_child("Pauldron_R",true,false) as MeshInstance3D
	if not plate:
		quit(5)
		return
	if args[2] != "original":
		var reduced := load(args[2]+"/plate.res") as ArrayMesh
		var original := plate.mesh
		var overrides := []
		for slot in original.get_surface_count():
			overrides.append(plate.get_surface_override_material(slot))
			if slot > 0:
				reduced.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,original.surface_get_arrays(slot))
			reduced.surface_set_material(slot,original.surface_get_material(slot))
		plate.mesh = reduced
		for slot in overrides.size():
			plate.set_surface_override_material(slot,overrides[slot])
		var gold := plate.get_active_material(0) as ShaderMaterial
		if not gold or not gold.get_shader_parameter("gold_mask"):
			quit(8)
			return
		if reduced.has_meta("object_normal"):
			var detail := ShaderMaterial.new()
			detail.shader = preload("res://assets/shaders/environment/hero1_inlay_detail.gdshader")
			for param in gold.shader.get_shader_uniform_list():
				var value = gold.get_shader_parameter(param.name)
				if value != null:
					detail.set_shader_parameter(param.name,value)
			for key in ["gold_mask","object_normal"]:
				detail.set_shader_parameter(key,reduced.get_meta(key))
			plate.set_surface_override_material(0,detail)
	print("PARTS plate ",plate.global_position," main ",plate.mesh.surface_get_array_index_len(0)/3)
	if args.has("--cuirass"):
		await _cuirass(knight, camera, args)
		return
	var views := {"front":[0,0.6,1.34,0.04,0.0],"face":[-18,1.05,0.31,0.07,0.0],
		"chest":[12,0.862,0.46,0.0,0.0],"arm":[-74,0.763,0.50,0.10,-0.155],
		"hands":[-24,0.715,0.4,0.26,0.0],"belt":[30,0.615,0.42,0.07,0.0],
		"legs":[-18,0.357,0.55,0.03,0.0],"boots":[35,0.13,0.34,0.14,0.0],
		"back":[165,0.6,1.33,0.04,0.0],"sword":[15,0.9,0.74,0.19,0.12]}
	const INSPECTION_LAYER := 1 << 19
	var scene_mask := camera.cull_mask
	if args.has("--lighting"):
		for piece: GeometryInstance3D in knight.find_children("*", "GeometryInstance3D", true, false):
			piece.layers |= INSPECTION_LAYER
		# Retain the scene lights in the camera mask without changing their receiver masks.
		for light: Light3D in entry.find_children("*", "Light3D", true, false):
			if light.layers & scene_mask:
				light.layers |= INSPECTION_LAYER
		# Use a longer lens for the four design views, keeping the in-game pose.
		views = {
			"front": [0, 0.58, 1.42, 0.0, 0.0, 2.15],
			"back": [180, 0.58, 1.42, 0.0, 0.0, 2.15],
			"left": [90, 0.58, 1.42, 0.0, 0.0, 2.15],
			"right": [-90, 0.58, 1.42, 0.0, 0.0, 2.15],
			"face": [0, 1.045, 0.34, 0.0, 0.0, 1.15],
			"chest": [0, 0.87, 0.54, 0.0, 0.0, 1.45],
			"legs": [0, 0.32, 0.72, 0.0, 0.0, 1.45],
			"play": [0, 0.58, 3.2, 0.22, 0.0, 3.6],
		}
		print("PARTS baked AO ", knight.has_baked_ao)
		if args.has("--shoulders"):
			camera.cull_mask = INSPECTION_LAYER
			await _shoulders(knight, camera, args)
			return
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp,true)
	for view in views:
		var params: Array = views[view]
		var theta := deg_to_rad(float(params[0]))
		var center := Vector3(params[4],params[1],0.0)
		var radius: float = params[5] if params.size() > 5 else 0.85
		if args.has("--lighting"):
			camera.cull_mask = scene_mask if view == "play" else INSPECTION_LAYER
		var offset := Vector3(sin(theta), params[3], cos(theta)) * radius
		camera.look_at_from_position(knight.to_global(center + offset), knight.to_global(center), Vector3.UP)
		camera.fov = rad_to_deg(2.0 * atan(params[2] / (2.0 * radius)))
		var samples := []
		for i in 20:
			await RenderingServer.frame_post_draw
			if i>=6:
				samples.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		samples.sort()
		print("PARTS ",view," gpu ",samples[7]," scale ",root.scaling_3d_scale)
		var shot := root.get_texture().get_image().get_region(Rect2(720,0,2400,2160))
		if shot.save_png(args[0]+"/"+view+".png")!=OK:
			quit(2)
			return
	root.size = Vector2i(1920,1080)
	camera.fov = 41
	if args.has("--lighting"):
		camera.cull_mask = INSPECTION_LAYER
	for i in 156:
		var angle := lerpf(-0.18,-3.32,smoothstep(0.,1.,float(i-12)/143.))
		var center := Vector3(0,0.6,0)
		camera.look_at_from_position(knight.to_global(center+Vector3(sin(angle),0.1,cos(angle))*1.82),knight.to_global(center),Vector3.UP)
		await RenderingServer.frame_post_draw
		if i>=12 and i%2==0:
			if root.get_texture().get_image().save_jpg(args[1]+"/%03d.jpg"%((i-12)/2),0.98)!=OK:
				quit(3)
				return
	entry.queue_free()
	await process_frame
	await process_frame
	quit()


func _shoulders(knight: Node3D, camera: Camera3D, args: PackedStringArray) -> void:
	var focus := Vector3(0, 0.88, 0)
	camera.look_at_from_position(knight.to_global(focus + Vector3(0, 0.06, 1.45)), knight.to_global(focus))
	camera.fov = rad_to_deg(2.0 * atan(0.58 / 2.9))
	var shots := {0: "chest", 75: "wind", 99: "cut", 132: "end", 215: "return"}
	for i in 12:
		await RenderingServer.frame_post_draw
	if not knight.swing_vespers(false):
		quit(14)
		return
	for i in 216:
		await RenderingServer.frame_post_draw
		if i % 2 != 0 and not shots.has(i):
			continue
		var image := root.get_texture().get_image()
		if shots.has(i):
			var still := image.get_region(Rect2i(720, 0, 2400, 2160))
			if still.save_png(args[0].path_join(shots[i] + ".png")) != OK:
				quit(15)
				return
		if i % 2 == 0:
			image.resize(1920, 1080, Image.INTERPOLATE_LANCZOS)
			if image.save_jpg(args[1].path_join("%03d.jpg" % (i / 2)), 0.98) != OK:
				quit(16)
				return
	quit()


func _cuirass(knight: Node3D, camera: Camera3D, args: PackedStringArray) -> void:
	var shell := knight.get_node("Torso/Breast_Shell") as MeshInstance3D
	var path := args[2] + "/cuirass.res"
	if args[2] != "original" and FileAccess.file_exists(path):
		var finish := load(path) as ShaderMaterial
		if not finish or not finish.get_shader_parameter("field") or shell.mesh.get_surface_count() != 1:
			quit(10)
			return
		shell.set_surface_override_material(0, finish)
		print("PARTS baked ", shell.mesh.surface_get_array_index_len(0) / 3)
	elif args.has("--baked"):
		quit(11)
		return
	var views := {
		"worn": [12, .862, .46, .0, .0],
		"front": [0, .84, .315, .0, .0],
		"side": [48, .84, .29, .04, .0],
		"gold": [-25, .847, .145, .03, -.052],
		"wear": [24, .81, .132, -.025, .046],
		"rim": [0, .758, .13, -.09, .0],
	}
	for view in views:
		if view == "front":
			# Isolate the plate and its two original batches for diagnosis only.
			for part: MeshInstance3D in knight.find_children("*", "MeshInstance3D", true, false):
				part.visible = part == shell or part.name == "Back_Branch" or str(part.name).begins_with("09 | Cuirass")
				if part.visible:
					print("PARTS isolate ", part.name)
		var v: Array = views[view]
		_aim(knight, camera, deg_to_rad(v[0]), Vector3(v[4], v[1], 0), v[2], v[3])
		for i in 16:
			await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(args[0]+"/"+view+".png") != OK:
			quit(12)
			return
		print("PARTS ", view)
	root.size = Vector2i(1920,1080)
	for i in 156:
		var angle := lerpf(-1.05, 1.05, smoothstep(0., 1., float(i-12)/143.))
		_aim(knight, camera, angle, Vector3(0,.84,0), .32, .04)
		await RenderingServer.frame_post_draw
		if i >= 12 and i%2 == 0:
			if root.get_texture().get_image().save_jpg(args[1]+"/%03d.jpg"%((i-12)/2), .98) != OK:
				quit(13)
				return
	quit()


func _aim(knight: Node3D, camera: Camera3D, angle: float, center: Vector3, height: float, rise: float) -> void:
	var offset := Vector3(sin(angle), rise, cos(angle)) * .85
	camera.look_at_from_position(knight.to_global(center+offset), knight.to_global(center), Vector3.UP)
	camera.fov = rad_to_deg(2.0*atan(height/1.7))
