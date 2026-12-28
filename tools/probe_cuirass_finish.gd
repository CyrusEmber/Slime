extends SceneTree
## Capture with the live play-test lighting. No weather, exposure or light overrides.

func _initialize() -> void:
	_run.call_deferred()


func _role(label: String) -> int:
	match label:
		"Inlay": return 1
		"Rolled gold", "Bevel": return 2
		"Old brass", "Rubbed brass": return 3
		"Steel": return 4
		"Line cut", "Joint shadow", "Oxidised inset", "Cut steel", "Brushed groove": return 5
		"Exposed steel", "Burnished joint", "Honed lip": return 6
	return 0


func _materials(hero: Node3D, folder: String, stage: int) -> bool:
	var roles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/roles.json"))
	var shared := {}
	var body := FileAccess.get_file_as_string("res://assets/shaders/environment/weather_solid.gdshaderinc")
	var library := FileAccess.get_file_as_string("res://tools/cuirass_finish.gdshaderinc")
	var marker := "ALBEDO = tint *"
	if not body.contains(marker):
		return false
	body = body.replace("void vertex()", library + "\nvoid vertex()")
	body = body.replace(marker, "chest_finish(rest, UV, tint, dry, METALLIC, NORMAL);\n" + marker)
	for key: String in roles:
		var part := hero.get_node("Torso/" + key.validate_node_name()) as MeshInstance3D
		if not part:
			return false
		for slot: String in roles[key]:
			var index := int(slot)
			var source := part.get_active_material(index) as ShaderMaterial
			if not source or not (part.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_TEX_UV):
				return false
			var path := source.shader.resource_path
			if not shared.has(path):
				var shader := Shader.new()
				shader.code = source.shader.code.replace('#include "res://assets/shaders/environment/weather_solid.gdshaderinc"', body)
				if not shader.code.contains("chest_finish"):
					return false
				shared[path] = shader
			var mat := ShaderMaterial.new()
			mat.shader = shared[path]
			for item in source.shader.get_shader_uniform_list():
				var value = source.get_shader_parameter(item.name)
				if value != null:
					mat.set_shader_parameter(item.name, value)
			mat.set_shader_parameter("finish_stage", stage)
			mat.set_shader_parameter("chest_role", _role(roles[key][slot]))
			part.set_surface_override_material(index, mat)
	return true


func _aim(hero: Node3D, camera: Camera3D, yaw: float, height: float, rise: float, center: Vector3) -> void:
	var offset := Vector3(sin(yaw), rise, cos(yaw))*.85
	camera.look_at_from_position(hero.to_global(center+offset), hero.to_global(center), Vector3.UP)
	camera.fov = rad_to_deg(2.*atan(height/1.7))


func _run() -> void:
	seed(2485)
	var args := OS.get_cmdline_user_args()
	var stage := "ABCDE".find(args[3])
	if stage < 0:
		quit(2)
		return
	if stage > 0:
		var files := load("res://addons/hero1_export/files.gd") as GDScript
		var hook := "return select_files(part, folder, derived)"
		files.source_code = files.source_code.replace(hook, "var result := select_files(part, folder, derived)\n\tif part == 'assembly': result.file = OS.get_cmdline_user_args()[2] + '/assembly.glb'\n\treturn result")
		if files.reload() != OK:
			quit(3)
			return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(3840,2160)
	var entry := (load("res://scenes/play_test.tscn") as PackedScene).instantiate()
	entry.get_node("Islet").pilgrim_armor = true
	root.add_child(entry)
	current_scene = entry
	root.size = Vector2i(3840,2160)
	var island := entry.get_node("Islet")
	var hero := island.get_node("WestTerrace/Hero1") as Node3D
	for i in 55:
		await process_frame
	var camera: Camera3D = island.camera
	camera.set_physics_process(false)
	if not hero.visible or (stage > 0 and not _materials(hero, args[2], stage)):
		push_error("Missing chest material or geometry")
		quit(4)
		return
	for kind in ["CanvasLayer", "Control", "Label3D"]:
		for ui in entry.find_children("*", kind, true, false):
			ui.visible = false
	root.scaling_3d_scale = 1.0
	var follow: Vector3 = camera.get("offset")
	print("FINISH ", args[3], " distance ", follow, " FOV ",camera.fov," fill ",hero.get_node("ArmorBounce").light_energy)
	var views := {
		"play": [],
		"body": [6, .625, 1.395, .38, 0.],
		"worn": [12, .862, .46, 0., 0.],
		"front": [0, .84, .315, 0., 0.],
		"glint": [41, .848, .245, .05, .016],
		"grain": [-25, .847, .145, .03, -.052],
		"edge": [0, .758, .13, -.09, 0.],
	}
	for view in views:
		if view == "front":
			for part: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
				part.visible = part.name in [&"Back_Branch", &"Breast_Shell"] or str(part.name).begins_with("09 | Cuirass")
		if view == "play":
			var focus := hero.to_global(Vector3(0,.63,0))
			camera.look_at_from_position(focus + hero.global_basis.orthonormalized() * follow, focus, Vector3.UP)
		else:
			var v: Array = views[view]
			_aim(hero, camera, deg_to_rad(v[0]), v[2], v[3], Vector3(v[4], v[1], 0))
		for i in 14:
			await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(args[0]+"/"+view+".png") != OK:
			quit(5)
			return
	root.size = Vector2i(1920,1080)
	for i in 156:
		_aim(hero, camera, lerpf(-1., 1., smoothstep(0.,1.,float(i-12)/143.)), .32, .04, Vector3(0,.84,0))
		await RenderingServer.frame_post_draw
		if i >= 12 and i%2 == 0:
			if root.get_texture().get_image().save_jpg(args[1]+"/%03d.jpg"%((i-12)/2), .98) != OK:
				quit(6)
				return
	print("FINISH complete ",args[3])
	quit()
