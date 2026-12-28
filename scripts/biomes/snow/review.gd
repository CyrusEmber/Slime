extends SceneTree

## Hidden fixture review with the play camera. Arguments: evidence directory, frame directory.
const Fixture := preload("res://scripts/biomes/snow/profile_fixture.gd")
const Survey := preload("res://scripts/biomes/snow/survey.gd")
const Follow := preload("res://scripts/camera/camera_follow.gd")
const REGION := "res://scripts/biomes/snow/region.gd"
var field := Fixture.new(2485)
var camera := Follow.new()
var view := SubViewport.new()
var region
var output: String


class Probe extends CharacterBody3D:
	func body_rid() -> RID:
		return get_rid()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 1 and OS.has_environment("SNOW_PROFILE_SEED"):
		field = Fixture.new(OS.get_environment("SNOW_PROFILE_SEED").to_int())
	output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		quit(1)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	view.own_world_3d = true
	view.size = Vector2i(1280, 720)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	_landscape()
	var probe := Probe.new()
	view.add_child(probe)
	camera.configure_play()
	var water: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/slime_forms/water.json"))
	camera.follow_form(probe, water.camera)
	view.add_child(camera)
	camera.set_physics_process(false)
	if ResourceLoader.exists(REGION):
		region = load(REGION).new()
		view.add_child(region)
		region.populate(field.terrain_seed, field.routes, field.samples, field.height, field.query, true)
	await physics_frame
	if args.size() == 1:
		await _detail()
		quit()
		return
	for site in field.samples:
		var id: String = Survey.HABITATS.get(site.habitat, "")
		if id in ["ibex", "arctic_fox", "snow_wolf", "snowball_spirit"]:
			_frame(site.at, Vector3.FORWARD)
			await _save(output.path_join(id + ".png"))
	view.size = Vector2i(3840, 2160)
	view.msaa_3d = Viewport.MSAA_4X
	for band in ["edge", "bench", "windward"]:
		for site in field.samples:
			if site.band == band:
				_frame(site.at + Vector3.RIGHT * 6, Vector3.LEFT)
				await _save(output.path_join(band + ".png"))
				break
	view.size = Vector2i(640, 360)
	view.msaa_3d = Viewport.MSAA_DISABLED
	if region:
		region.actors.snowball_spirit.start_roll()
	for i in 150:
		if region:
			for tick in 2:
				region.advance(1.0 / 60.0)
		var t := clampf((i / 30.0 - 0.45) * 0.8, 0, 3.5)
		var at: Vector3 = field.routes.chute.front().at + Vector3.BACK * (2 * t + 1.1 * t * t)
		at.y = field.height(Vector2(at.x, at.z))
		_frame(at, Vector3(0.55, 0, 1))
		await _save(args[1].path_join("%04d.png" % i))
	quit()


func _detail() -> void:
	var seen := {}
	view.size = Vector2i(3840, 2160)
	view.msaa_3d = Viewport.MSAA_4X
	for tree in region.trees:
		var label: String = tree.variant_name
		if seen.has(label):
			continue
		seen[label] = true
		var inward: Vector3 = (field.origin - tree.position) * Vector3(1, 0, 1)
		var h: float = tree.get_child(0).mesh.get_aabb().size.y
		var offset := inward.normalized() * maxf(1, h * 0.85)
		_frame(tree.position + offset + Vector3.UP * (h * 0.45), -inward)
		await _save(output.path_join(label + ".png"))
	for route in ["ascent", "bypass"]:
		var path: Array = field.routes[route]
		var step := 1 if route == "ascent" else -1
		for i in range(5, path.size() - 2, 7):
			var p: Vector3 = path[i].at
			_frame(p, path[i + step].at - p)
			await _save(output.path_join("%s_%02d.png" % [route, i]))


func _frame(at: Vector3, facing: Vector3) -> void:
	var center := at + Vector3.UP * 0.5
	camera.arrive(center, center + facing)
	camera.prepare_entry(center)


func _save(path: String) -> void:
	await RenderingServer.frame_post_draw
	if view.get_texture().get_image().save_png(path) != OK:
		push_error(path)
		quit(1)


func _landscape() -> void:
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("a6cfe2")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("c2d9fa")
	sky.ambient_light_energy = 0.47
	camera.environment = sky
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-34, -48, 0)
	sun.light_color = Color("fff0dd")
	sun.light_energy = 0.62
	sun.shadow_enabled = true
	view.add_child(sun)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in range(-42, 42):
		for h in range(-20, 50):
			var site := field.sample(x, h)
			var color := Color("dceaf3")
			if site.surface == "ice":
				color = Color("93bccf")
			elif site.surface == "rock" or abs(x) > 28:
				color = Color("797e82")
			mesh.set_color(color)
			for d in [Vector2i.ZERO, Vector2i.DOWN, Vector2i.ONE, Vector2i.ZERO, Vector2i.ONE, Vector2i.RIGHT]:
				mesh.add_vertex(field.sample(x + d.x, h + d.y).at)
	mesh.generate_normals()
	var land := MeshInstance3D.new()
	land.mesh = mesh.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	land.material_override = mat
	view.add_child(land)
