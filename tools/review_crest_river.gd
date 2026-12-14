extends SceneTree
## Local River review. Run tools/crest_river.py first. No project scene changes.
const WIDTH := 70.0
var camera := Camera3D.new()
var focus := Vector3(0, 10, 13)
var yaw := 0.0
var pitch := 1.25
var distance := 54.0
var check := false


func _initialize() -> void:
	_run.call_deferred()


func _aim() -> void:
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	camera.look_at_from_position(focus + offset * distance, focus)


func _window_input(event: InputEvent) -> void:
	if check or not camera.is_inside_tree():
		return
	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			yaw -= event.relative.x * 0.005
			pitch = clampf(pitch + event.relative.y * 0.005, 0.08, 1.55)
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			focus += (camera.basis.y * event.relative.y - camera.basis.x * event.relative.x) * distance / 700
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance *= 0.9
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance *= 1.1
		distance = clampf(distance, 2, 100)
	if event.is_action_pressed("ui_cancel"):
		quit()
	_aim()


func _terrain(texture: Texture2D, history: Texture2D) -> MeshInstance3D:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * WIDTH
	plane.subdivide_width = 511
	plane.subdivide_depth = 511
	ground.mesh = plane
	ground.extra_cull_margin = 40
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """
shader_type spatial;
uniform sampler2D bed : filter_linear, repeat_disable;
uniform sampler2D history : filter_linear, repeat_disable;
varying vec2 coord;
void vertex(){
	coord = VERTEX.xz / 70.0 + 0.5;
	VERTEX.y = textureLod(bed,coord,0.0).r;
	vec2 d = vec2(1.0/512.0,0.0);
	NORMAL = normalize(vec3(textureLod(bed,coord-d,0.0).r-textureLod(bed,coord+d,0.0).r,
		140.0/512.0,textureLod(bed,coord-d.yx,0.0).r-textureLod(bed,coord+d.yx,0.0).r));
}
void fragment(){
	float mark = texture(history,coord).z;
	vec3 n = (INV_VIEW_MATRIX*vec4(NORMAL,0.0)).xyz;
	ALBEDO=mix(vec3(0.29,0.22,0.15),vec3(0.24,0.32,0.13),smoothstep(0.72,0.95,n.y))*(1.0-0.48*mark);
	ROUGHNESS=1.0-0.55*mark;
}
"""
	material.set_shader_parameter("bed", texture)
	material.set_shader_parameter("history", history)
	ground.material_override = material
	return ground


func _rocks(stage: Node3D, bed: ImageTexture) -> bool:
	var fbx := FBXDocument.new()
	var state := FBXState.new()
	if fbx.append_from_file("res://.godot/river-rocks.fbx", state) != OK:
		return false
	var root_model := fbx.generate_scene(state)
	var models := {}
	for child in root_model.find_children("*", "MeshInstance3D", true, false):
		models[child.name] = child
	var placements = JSON.parse_string(FileAccess.get_file_as_string("res://.godot/river-rocks.json"))
	var faces := PackedVector3Array()
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("857666")
	for item in placements:
		if not models.has(StringName(item.mesh)):
			push_error("Unexpected rock model names " + str(models.keys()))
			root_model.free()
			return false
		var model: MeshInstance3D = models[StringName(item.mesh)]
		var instance := MeshInstance3D.new()
		instance.mesh = model.mesh
		instance.material_override = stone
		var rot: Array = item.rotation
		var pos: Array = item.position
		var size: Array = item.scale
		# The height raster keeps Unity XZ. Reflect the imported right-handed
		# mesh into the same local coordinates before applying prefab rotation.
		var basis := Basis(Quaternion(rot[0],rot[1],rot[2],rot[3]).normalized())
		basis *= Basis.from_scale(Vector3(-size[0],size[1],size[2]))
		instance.transform = Transform3D(basis * model.basis, Vector3(pos[0],pos[1],pos[2]))
		stage.add_child(instance)
		faces.append_array(instance.transform * instance.mesh.get_faces())
	root_model.free()
	preload("res://scripts/environment/islet_graybox.gd").rasterize_bed(bed, faces, WIDTH)
	print("RIVER_ROCKS ", placements.size(), " faces=", faces.size()/3)
	return not faces.is_empty()


func _run() -> void:
	check = OS.get_cmdline_user_args().has("--check")
	root.window_input.connect(_window_input)
	var data := FileAccess.get_file_as_bytes("res://.godot/river-bed.raw")
	var levels := FileAccess.get_file_as_bytes("res://.godot/river-levels.raw").to_float32_array()
	if data.size() != 1024 * 1024 * 4 or levels.size() != 768 * 768:
		push_error("Prepare the local River inputs with tools/crest_river.py")
		quit(1)
		return
	var stage := Node3D.new()
	root.add_child(stage)
	current_scene = stage
	stage.add_child(camera)
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	camera.far = 300
	camera.fov = 48
	_aim()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -40, 0)
	sun.light_energy = 1.6
	stage.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("aecedd")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("deebff")
	env.ambient_light_energy = 0.55
	camera.environment = env
	var bed := ImageTexture.create_from_image(Image.create_from_data(1024, 1024, false, Image.FORMAT_RF, data))
	var probe := ImageTexture.create_from_image(bed.get_image())
	if not _rocks(stage, probe):
		push_error("Could not prepare River rocks")
		quit(1)
		return
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://assets/shaders/environment/crest_surface.gdshader")
	surface.set_shader_parameter("bed_height", probe)
	surface.set_shader_parameter("water_extent", WIDTH)
	surface.set_shader_parameter("water_level", 0.0)
	var water := MeshInstance3D.new()
	water.material_override = surface
	water.visible = false
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.add_child(water)
	var host := preload("res://scripts/environment/crest_host.gd").new()
	host.river_levels = levels
	host.contacts = preload("res://scripts/environment/crest_contacts.gd").new()
	stage.add_child(host.contacts)
	host.contacts.sea = host
	water.add_child(host)
	var preview = host.crest_preview
	for i in 180:
		await process_frame
		if preview.ready:
			break
	if not preview.ready:
		quit(1)
		return
	stage.add_child(_terrain(bed, preview.shore_history))
	if not check:
		return
	var stations := [Vector2(22, 26), Vector2(18, 15), Vector2(7, 6), Vector2(-5, 3), Vector2(-23, 27)]
	var peak := 0.0
	var readings := 0
	for frame in 1201:
		await process_frame
		var trace := []
		for i in stations.size():
			var sample: Dictionary = preview.sample_fields(stage, stations[i], 0.15, i)
			if sample.is_empty():
				continue
			var q: Vector2 = sample.shallow_discharge
			if not q.is_finite() or sample.shallow_depth < 0.0:
				quit(1)
				return
			if i > 0 and i < 4:
				peak = maxf(peak, q.length())
			readings += 1
			if frame % 300 == 0:
				trace.append(Vector4(sample.LevelLod.x, sample.shallow_depth, q.x, q.y))
		if frame % 300 == 0:
			print("RIVER ", frame, " ", trace)
			var picture := root.get_texture().get_image()
			picture.resize(960, 540, Image.INTERPOLATE_LANCZOS)
			picture.save_png("res://.godot/river-%d.png" % frame)
	print("RIVER_READINGS ", readings, " peak_m2_s=", peak)
	quit(int(readings == 0 or peak <= 0.0))
