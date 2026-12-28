extends SceneTree

const Cloth = preload("res://scripts/hero1/hero1_cloth.gd")
const Hero := preload("res://scripts/hero1/hero1.gd")
const SOURCE := "res://production/.local/hero1/cloth/v3/"
const PORTABLE := "res://production/models/hero1/parts/cloth/latest/"
var capture_dir: String
const END := 420
var rig := Cloth.new()
var nape_peak := 0.0
var nape_offset := 0.0
var still_air := "--still-air" in OS.get_cmdline_user_args()
var armor: Node3D
var view: SubViewport
var camera: Camera3D
var shot := -1
var written := 0
var failed := false
var heading := 0.0
var distance := 0.0
var points := PackedVector3Array()


func _initialize() -> void:
	if OS.get_environment("SLIME_CLOTH_CAPTURE").is_empty():
		push_error("Set SLIME_CLOTH_CAPTURE to the scratch output directory")
		quit(1)
		return
	capture_dir = OS.get_environment("SLIME_CLOTH_CAPTURE").trim_suffix("/") + "/"
	if not RenderingServer.get_rendering_device():
		push_error("Hero1 cloth checks require a GPU. Use tools/capture.py.")
		quit(1)
		return
	_run.call_deferred()


func _load_glb(file: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if not file.begins_with("res://"):
		var folder := SOURCE
		if not FileAccess.file_exists(SOURCE + file):
			var marker: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PORTABLE + "revision.json"))
			if marker.get("version") != "v3":
				push_error("The fitting probe requires Hero1 cloth V3.")
				quit(1)
				return null
			folder = PORTABLE
		file = folder + file
	if doc.append_from_file(file, state) != OK:
		quit(1)
		return null
	return doc.generate_scene(state)


func _fit() -> bool:
	root.add_child(rig)
	rig.fit(_load_glb("Cloth.glb"))
	await RenderingServer.frame_post_draw
	if not rig.cape._gpu_init_done or rig.cape._particle_count != rig.rest.size() or not rig.cape._has_anchors:
		push_error("GPU cape initialization failed")
		quit(1)
		return false
	for part in ["Hood", "Mantle"]:
		var mesh := rig.find_child(part, true, false) as MeshInstance3D
		var fabric := mesh.get_active_material(0) as ShaderMaterial
		if not fabric or not fabric.get_shader_parameter("upper") \
				or not fabric.get_shader_parameter("simulate") \
				or fabric.get_shader_parameter("hood") != (part == "Hood") \
				or fabric.get_shader_parameter("positions") != rig.cape._positions_tex:
			push_error("Missing GPU shoulder motion on " + part)
			quit(1)
			return false
	return true


func _snapshot() -> void:
	var sk := rig.skeleton
	var head := sk.find_bone("Head")
	var tail := sk.find_bone("Nape2")
	var rigid := sk.get_bone_global_pose(head) * sk.get_bone_global_rest(head).affine_inverse()
	nape_offset = sk.get_bone_global_pose(tail).origin.distance_to(rigid * sk.get_bone_global_rest(tail).origin)
	nape_peak = maxf(nape_peak, nape_offset)


func _studio() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("282329")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("efd9ca")
	env.ambient_light_energy = 0.54
	armor = _load_glb("Fitting.glb")
	rig.add_child(armor)
	Hero.light_visor(armor.get_node("Visor"))
	var mirror := armor.find_child("Leg", true, false).duplicate() as Node3D
	armor.add_child(mirror)
	mirror.scale.x = -1
	mirror.name = "Mirror"
	view = SubViewport.new()
	view.size = Vector2i(480, 800)
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	camera = Camera3D.new()
	view.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 1.32
	camera.environment = env
	camera.current = true
	for direction in [Vector3(0.65, 0.8, -1), Vector3(-1, 0.55, 0.55)]:
		var light := DirectionalLight3D.new()
		root.add_child(light)
		light.look_at(-direction)
		light.light_energy = 1.65
		light.light_color = Color("ffe0cb")
		light.shadow_enabled = true
		light.directional_shadow_max_distance = 4
	RenderingServer.frame_post_draw.connect(_save_frame)


func _save_frame() -> void:
	if shot < 0:
		return
	var image := view.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	failed = image.save_png(capture_dir + "take_%03d.png" % shot) != OK or failed
	written += 1
	shot = -1


func _shoot(frame: int) -> void:
	shot = frame
	var angle := -0.78 * smoothstep(0.1, 1.25, frame / 60.0)
	angle += 2.08 * smoothstep(2.3, 4.0, frame / 60.0)
	angle += PI * smoothstep(5.45, 6.75, frame / 60.0)
	var focus := Vector3(0, 0.58, distance) + Basis(Vector3.UP, heading) * Vector3(0, 0, -0.048)
	camera.look_at_from_position(focus + Vector3(-sin(angle), 0.05, -cos(angle)) * 2, focus)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _pose(frame: int) -> void:
	var t := frame / 60.0
	var gait := smoothstep(0.5, 0.7, t) * (1 - smoothstep(1.95, 2.12, t))
	distance += (0.69 / 60.0) * smoothstep(0.5, 0.72, t) * float(t < 2.0)
	heading = 1.3 * smoothstep(2.9, 3.58, t)
	var wind := Vector3(1.4, 0.25, -0.8) * smoothstep(4.15, 4.52, t) * (1 - smoothstep(5.05, 5.42, t))
	var head := smoothstep(2.6, 3.04, t) - smoothstep(3.14, 3.78, t)
	rig.position = Vector3(0.015 * gait * sin(5.5 * t), 0.009 * gait * sin(11 * t), distance)
	rig.rotation.y = heading + 0.046 * gait * sin(11 * t)
	var sk := rig.skeleton
	sk.set_bone_pose_rotation(sk.find_bone("Neck"), Quaternion(Vector3.UP, 0.12 * head))
	sk.set_bone_pose_rotation(sk.find_bone("Head"), Quaternion(Vector3.UP, 0.27 * head) * Quaternion(Vector3.RIGHT, -0.12 * head))
	rig.wind(Vector3.ZERO if still_air else wind * (1 + 0.25 * cos(11 * t)))
	var h := sk.find_bone("Head")
	armor.get_node("Visor").transform = sk.get_bone_global_pose(h) * sk.get_bone_global_rest(h).affine_inverse()
	for i in 2:
		var leg := armor.get_node("Leg" if i == 0 else "Mirror") as Node3D
		var pivot := Vector3(0, 0.57, 0)
		var step := Basis(Vector3.RIGHT, (1 - 2 * i) * gait * sin(5.5 * t) * 0.19)
		leg.transform = Transform3D(step.scaled(Vector3(1 - 2 * i, 1, 1)), pivot - step * pivot)


func _sample() -> void:
	var ready := Semaphore.new()
	RenderingServer.call_on_render_thread(func():
		_read_particles()
		ready.post()
	)
	ready.wait()


func _read_particles() -> void:
	var data := RenderingServer.get_rendering_device().buffer_get_data(rig.cape._positions_buffer).to_float32_array()
	points.resize(data.size() / 4)
	for i in points.size():
		points[i] = Vector3(data[4 * i], data[4 * i + 1], data[4 * i + 2])


func _measure(max_distortion: float) -> Array:
	var tip := Vector3.ZERO
	var gap := 1.0
	var stretch := 0.0
	var pin := 0.0
	var rest := rig.rest
	for k in points.size():
		var p := points[k]
		if not p.is_finite():
			failed = true
		if k >= points.size() - Cloth.COLUMNS:
			tip += (p - rest[k]) / float(Cloth.COLUMNS)
		if k < Cloth.COLUMNS:
			pin = maxf(pin, p.distance_to(rest[k]))
		if k % Cloth.COLUMNS != 0:
			stretch = maxf(stretch, absf(p.distance_to(points[k - 1]) / rest[k].distance_to(rest[k - 1]) - 1))
		for guard in Cloth.GUARDS:
			var offset: Vector3 = p - guard[0]
			offset.y = maxf(0, absf(offset.y) - (guard[2] * 0.5 - guard[1]))
			gap = minf(gap, offset.length() - guard[1])
	if points.size() != rest.size() or pin > 0.001 or gap < 0 or stretch > max_distortion:
		if not failed:
			push_error("Cape pin, guard gap, lateral distortion: %s" % [[pin, gap, stretch]])
		failed = true
	return [tip.x, tip.y, tip.z, pin, gap, stretch]


func _run() -> void:
	if not await _fit():
		return
	rig.skeleton.skeleton_updated.connect(_snapshot)
	_studio()
	var frames := []
	var table := FileAccess.open(capture_dir + ("still.csv" if still_air else "motion.csv"), FileAccess.WRITE)
	table.store_line("frame,x,y,z,pin,gap,stretch")
	for frame in END:
		await physics_frame
		_pose(frame)
		if not still_air and frame % 4 == 0:
			_shoot(frame)
		await RenderingServer.frame_post_draw
		_sample()
		var row := [frame] + _measure(0.05)
		frames.append(row)
		table.store_csv_line(PackedStringArray(row.map(func(n): return str(n))))
	table.close()
	print("Nape peak and residual (mm) ", nape_peak * 1000, " / ", nape_offset * 1000)
	if not is_finite(nape_peak) or nape_peak < 0.0005 or nape_peak > 0.012 or nape_offset > 0.001:
		push_error("Expected a small, damped nape response")
		failed = true
	if not still_air and written != END / 4:
		push_error("Incomplete capture: %d frames" % written)
		failed = true
	if frames[60][3] > -0.05 or absf(frames[195][1]) < 0.025:
		push_error("Expected inertia during gait and turn")
		failed = true
	if frames[128][3] < 0.02 or frames[132][3] < 0.03:
		push_error("Expected forward swing after braking")
		failed = true
	var gust_delta := absf(frames[300][1] - frames[240][1])
	if (gust_delta > 0.005 if still_air else gust_delta < 0.02) or absf(frames[419][1]) > 0.005:
		push_error("Expected gust response and recovery")
		failed = true
	quit(1 if failed else 0)
