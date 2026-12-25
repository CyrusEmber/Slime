extends SceneTree

const Profile := preload("res://scripts/slime_forms/profile.gd")
const RigidSlime := preload("res://scripts/slime_forms/stone.gd")
const RockSurface := preload("res://scripts/slime_forms/rock_surface.gd")
const FRAME_SIZE := Vector2i(840, 680)

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _directory: String


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].is_valid_filename() or args[1] not in ["stone", "rock"]:
		push_error("Usage: -- <capture_label> <stone|rock>")
		quit(1)
		return
	var profile := Profile.load_form(args[1])
	if profile.is_empty():
		quit(1)
		return
	_directory = ProjectSettings.globalize_path("res://screenshots/rock_slime/" + args[0])
	if DirAccess.make_dir_recursive_absolute(_directory) != OK:
		quit(1)
		return
	_setup_view()
	var slime := RigidSlime.new()
	var radius: float = profile.body.radius_m
	slime.setup(profile, Vector3.UP * radius, Vector3.ZERO, 1.0, {})
	slime.freeze = true
	_view.add_child(slime)
	var views := {"front": 0.0, "oblique": 56.0, "back": 180.0}
	var rock := slime.get_node_or_null("RockSurface") as RockSurface.Surface
	var silhouettes := {}
	for label: String in views:
		var target := slime.position + Vector3.DOWN * 0.07
		var offset := Vector3(0.0, 0.15, 2.55).rotated(Vector3.UP, deg_to_rad(views[label]))
		_aim(target + offset, target)
		if not await _save(_directory.path_join(label + ".png")):
			quit(1)
			return
		if rock != null:
			silhouettes[label] = _measure_silhouette(rock.stone)
	if not silhouettes.is_empty() and not _write_json("silhouettes.json", silhouettes):
		quit(1)
		return
	# Bury the leading edge so the sphere rolls up the slope without striking a step.
	_add_ground(Vector3(0.9, 0.074, 0.0), Vector3(1.4, 0.16, 2.7), 15.0, Color("796b5b"))
	slime.freeze = false
	Input.action_press("move_right")
	var measurements: Array[Dictionary] = []
	for i in 32:
		for tick in 3:
			await physics_frame
		var center := slime.position
		_aim(center + Vector3(0.34, 0.64, 3.5), center + Vector3(0.18, -0.06, 0.0))
		if not await _save(_directory.path_join("roll_%02d.png" % i)):
			Input.action_release("move_right")
			quit(1)
			return
		measurements.append({"frame": get_frame(), "x_m": center.x, "y_m": center.y,
				"angular_rad_s": slime.angular_velocity.length(), "speed_mps": slime.linear_velocity.length()})
	Input.action_release("move_right")
	if not _write_json("motion.json", measurements):
		quit(1)
		return
	print("Rock slime review saved to ", _directory)
	quit()


func _setup_view() -> void:
	_view.size = FRAME_SIZE
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("343234")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("e2e2ee")
	environment.ambient_light_energy = 0.57
	_view.find_world_3d().environment = environment
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-36.0, 43.0, 0.0)
	sun.light_color = Color("ffe3c3")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	_view.add_child(sun)
	_view.add_child(_camera)
	_camera.fov = 27.0
	_camera.make_current()
	_add_ground(Vector3.DOWN * 0.3, Vector3(20.0, 0.6, 10.0), 0.0, Color("625b52"))


func _add_ground(center: Vector3, size: Vector3, tilt: float, color: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.position = center
	body.rotation_degrees.z = tilt
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	instance.material_override = material
	body.add_child(instance)
	_view.add_child(body)


func _aim(eye: Vector3, target: Vector3) -> void:
	_camera.position = eye
	_camera.look_at(target)


func _save(path: String) -> bool:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	return image.save_png(path) == OK


func _measure_silhouette(rock: MeshInstance3D) -> Dictionary:
	var vertices: PackedVector3Array = rock.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var projected := PackedVector2Array()
	var bounds := Rect2(_camera.unproject_position(rock.to_global(vertices[0])), Vector2.ZERO)
	for vertex in vertices:
		var point := _camera.unproject_position(rock.to_global(vertex))
		projected.append(point)
		bounds = bounds.expand(point)
	var lower_edge := Rect2(Vector2(bounds.get_center().x, bounds.end.y), Vector2.ZERO)
	for point in projected:
		if point.y >= bounds.end.y - 0.05 * bounds.size.y:
			lower_edge = lower_edge.expand(point)
	return {"width_px": bounds.size.x, "height_px": bounds.size.y,
			"aspect": bounds.size.aspect(), "sole_width_ratio": lower_edge.size.x / bounds.size.x}


func _write_json(filename: String, data: Variant) -> bool:
	var output := FileAccess.open(_directory.path_join(filename), FileAccess.WRITE)
	if output == null:
		return false
	output.store_string(JSON.stringify(data, "  "))
	return output.get_error() == OK
