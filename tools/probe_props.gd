extends SceneTree

## Forward+ fixture for per-instance grass data and live material wetness.
const MaterialLibrary = preload("res://scripts/materials/material_library.gd")
const MeshBatch = preload("res://scripts/environment/mesh_batch.gd")
const PropRecipes = preload("res://scripts/environment/prop_recipes.gd")
const FRAME := Vector2i(1280, 720)

var _directory: String
var _viewport: SubViewport
var _props: Node3D
var _grass: MultiMesh


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		push_error("Supply a filename-safe capture label.")
		quit(1)
		return
	_directory = ProjectSettings.globalize_path("res://screenshots/islet/" + args[0])
	if DirAccess.dir_exists_absolute(_directory) or DirAccess.make_dir_recursive_absolute(_directory) != OK:
		push_error("Choose a fresh capture directory.")
		quit(1)
		return
	_setup_view()
	var state := root.get_node("WetnessState")
	state.set_wetness(0.0)
	if not _build_props():
		quit(1)
		return

	var ok: bool = await _capture("dry")
	_grass.set_instance_color(0, Color(0.72, 0.72, 0.72))
	ok = await _capture("tint") and ok
	_grass.set_instance_color(0, Color.WHITE)
	_grass.set_instance_custom_data(0, Color(1.0, 0.0, 0.0, 0.0))
	ok = await _capture("custom") and ok
	_grass.set_instance_custom_data(0, Color(0.0, 0.0, 0.0, 0.0))
	state.set_wetness(1.0)
	ok = await _capture("wet") and ok
	state.set_wetness(0.7)
	ok = await _capture("wet_07") and ok
	_props.free()
	if not _build_props():
		quit(1)
		return
	ok = await _capture("rebuilt_07") and ok
	print("PROP_CAPTURE ", _directory)
	quit(0 if ok else 1)


func _setup_view() -> void:
	_viewport = SubViewport.new()
	_viewport.size = FRAME
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	var lights := WorldEnvironment.new()
	lights.environment = Environment.new()
	lights.environment.background_mode = Environment.BG_COLOR
	lights.environment.background_color = Color.BLACK
	lights.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	lights.environment.ambient_light_color = Color.WHITE
	lights.environment.ambient_light_energy = 0.55
	_viewport.add_child(lights)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44.0, -22.0, 0.0)
	sun.light_energy = 0.85
	_viewport.add_child(sun)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.5
	_viewport.add_child(camera)
	camera.position = Vector3(0.0, 1.4, 3.3)
	camera.look_at(Vector3(0.0, 0.18, 0.0))
	camera.make_current()


func _build_props() -> bool:
	var library := MaterialLibrary.new()
	var recipes := PropRecipes.new()
	if not library.load_config() or not recipes.load_config(library):
		return false
	preload("res://scripts/environment/beach_patch.gd").bind_textures(library, 0.0)
	var groups := MeshBatch.group_placements([
		{"asset": "tuft", "seed": 0, "transform": Transform3D(Basis.IDENTITY, Vector3(-0.62, 0, 0)),
			"tint": Color.WHITE, "custom_data": Color(0, 0, 0, 0)},
		{"asset": "stone", "seed": 1, "transform": Transform3D(Basis.IDENTITY, Vector3(0.55, 0, 0))},
	], recipes, library)
	if groups.size() != 2:
		return false
	_props = Node3D.new()
	var grass := MeshBatch.build_group(groups[0])
	_grass = grass.multimesh
	_props.add_child(grass)
	_props.add_child(MeshBatch.build_group(groups[1]))
	_viewport.add_child(_props)
	return true


func _capture(label: String) -> bool:
	await RenderingServer.frame_post_draw
	var image := _viewport.get_texture().get_image()
	return image != null and image.save_png(_directory.path_join(label + ".png")) == OK
