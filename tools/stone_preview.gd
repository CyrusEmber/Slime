extends SceneTree

## Writes one review strip: reference detail, single stone, side profile, group at play scale.
const ReviewGroup = preload("res://tools/stone_review_group.gd")
const TILE := Vector2i(384, 288)
const CENTER := Vector3(0, 0.12, 0)

func _initialize() -> void:
	_capture.call_deferred()

func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	var label := "latest" if args.is_empty() else args[0]
	if not label.is_valid_filename():
		push_error("Supply a filename-safe capture label.")
		quit(1)
		return
	var reference := Image.load_from_file(ProjectSettings.globalize_path("res://ref/models/rock_slime/artwork/ref.png"))
	if reference == null or reference.is_empty():
		push_error("Missing reference image.")
		quit(1)
		return
	var crop := reference.get_region(Rect2(910, 390, 296, 222))
	crop.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
	crop.convert(Image.FORMAT_RGB8)
	var sheet := Image.create_empty(TILE.x * 4, TILE.y, false, Image.FORMAT_RGB8)
	sheet.blit_rect(crop, Rect2i(Vector2i.ZERO, TILE), Vector2i.ZERO)

	var viewport := SubViewport.new()
	viewport.size = TILE
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("53575a")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.45
	viewport.find_world_3d().environment = environment

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color("a79e8b")
	ground.material_override = ground_material
	viewport.add_child(ground)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, -38, 0)
	light.shadow_enabled = true
	viewport.add_child(light)
	var camera := Camera3D.new()
	camera.fov = 28
	viewport.add_child(camera)
	camera.make_current()

	var stones := ReviewGroup.build()
	for i in stones.size():
		var stone := stones[i]
		stone.visible = i == 0
		viewport.add_child(stone)
	var eyes := [Vector3(0.9, 1.25, 1.6), Vector3(0.4, 0.45, 1.9),
		Vector3(0, sin(deg_to_rad(50)), cos(deg_to_rad(50))) * 9.0]
	for i in eyes.size():
		if i == 2:
			viewport.size = Vector2i(1280, 720)
			for stone in stones:
				stone.visible = true
		camera.position = CENTER + Vector3(eyes[i])
		camera.look_at(CENTER)
		await process_frame
		await RenderingServer.frame_post_draw
		var shot := viewport.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		# Native pixels in the play-scale tile keep the apparent size truthful.
		var origin := Vector2i((shot.get_width() - TILE.x) / 2, (shot.get_height() - TILE.y) / 2)
		sheet.blit_rect(shot, Rect2i(origin, TILE), Vector2i((i + 1) * TILE.x, 0))
	var directory := ProjectSettings.globalize_path("res://screenshots/stones")
	var path := directory.path_join(label + ".png")
	if DirAccess.make_dir_recursive_absolute(directory) != OK or sheet.save_png(path) != OK:
		push_error("Could not write " + path)
		quit(1)
		return
	print("STONE_PREVIEW ", path)
	quit()
