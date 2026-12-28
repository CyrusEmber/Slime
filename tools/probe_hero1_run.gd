extends "res://tools/probe_hero1_cloth.gd"

var run_dir: String
const LENGTH := 450
const SIZE := Vector2i(1280, 720)
const HIP := Vector3(0, 0.61, 0)
const KNEE := Vector3(0, 0.372, 0.018)
const ANKLE := Vector3(0, 0.078, -0.021)
const SHOULDER := Vector3(0.162, 0.91, -0.004)
const ELBOW := Vector3(0.218, 0.737, -0.020)
const STRIDE := 1.18
const SPEED := 2.08
const Assembly := preload("res://scripts/hero1/hero1_assembly.gd")
var runner: Assembly
var pace := 0.0
var cycle := 0.0
var height := 0.0
var root_pose := Transform3D.IDENTITY
var peak := 0.0


func _pivot(p: Vector3, r: Basis) -> Transform3D:
	return Transform3D(r, p - r * p)


func _studio_run() -> void:
	view = SubViewport.new()
	view.size = SIZE
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	camera = Camera3D.new()
	view.add_child(camera)
	camera.fov = 31
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("29252b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dfd5e4")
	env.ambient_light_energy = 0.47
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssao_radius = 0.24
	env.ssao_intensity = 2.8
	env.fog_enabled = true
	env.fog_density = 0.029
	env.fog_light_color = Color("594751")
	env.fog_sky_affect = 0
	camera.environment = env
	for data in [[Vector3(-0.8, 1, -0.56), "ffe1b4", 2.35], [Vector3(0.5, 0.35, 0.95), "ffc47d", 1.6], [Vector3(1, 0.55, -0.55), "c2daff", 0.52]]:
		var light := DirectionalLight3D.new()
		root.add_child(light)
		light.look_at(-data[0])
		light.light_color = Color(data[1])
		light.light_energy = data[2]
		light.shadow_enabled = data[2] > 1.0
		light.directional_shadow_max_distance = 7
		light.shadow_bias = 0.016
		light.shadow_normal_bias = 0.45
		# Use filtered shadow maps. Contact hardening stipples the thin double-sided cloth.
		light.light_angular_distance = 0.0
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(90, 90)
	floor_mesh.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """
shader_type spatial;
varying vec2 ground;
void vertex() {ground = VERTEX.xz;}
float hash(vec2 p) {
    vec3 a = fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));
    a += dot(a,a.yzx+33.33);
    return fract((a.x+a.y)*a.z);
}
float noise(vec2 p) {
    vec2 q = floor(p), u = smoothstep(vec2(0.), vec2(1.), fract(p));
    return mix(mix(hash(q),hash(q+vec2(1,0)),u.x),mix(hash(q+vec2(0,1)),hash(q+1.),u.x),u.y);
}
void fragment(){
    vec2 uv = ground / vec2(.72,1.12) + vec2(.5, .28);
    uv.y += .5 * mod(floor(uv.x),2.);
    vec2 seam = abs(fract(uv)-.5);
    vec2 fw = fwidth(uv);
    vec2 joints = smoothstep(.497 - fw, .499 + fw, seam);
    float stone = .84 + hash(floor(uv))*.18 + .16*(noise(ground*5.)-.5)+.14*(noise(ground*70.)-.5);
    vec3 rock = vec3(.062,.054,.059)*stone*(1.-.48*max(joints.x,joints.y));
    float x = abs(abs(ground.x)-1.10);
    float band = 1.-smoothstep(.003,.008+fwidth(x),min(x,abs(x-.032)));
    ALBEDO = mix(rock, vec3(.21,.124,.056),band*.72);
    ROUGHNESS = .88;
}
"""
	floor_mesh.material_override = mat
	root.add_child(floor_mesh)
	RenderingServer.frame_post_draw.connect(_save_run)


func _save_run() -> void:
	if shot < 0:
		return
	var image := view.get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	failed = image.save_png(run_dir + "run_%03d.png" % shot) != OK or failed
	written += 1
	shot = -1


func _limbs(side: int) -> void:
	var sign_x := 1.0 if side == 0 else -1.0
	var flip := Transform3D(Basis.from_scale(Vector3(sign_x, 1, 1)), Vector3.ZERO)
	var suffix := "" if side == 0 else "R"
	var phase := fposmod(cycle + 0.5 * side, 1.0)
	var contact := STRIDE * 0.14
	var ankle_z := contact - STRIDE * phase
	var lift := 0.0
	var toe := 0.0
	if phase > 0.28:
		var u := (phase - 0.28) / 0.72
		ankle_z = lerpf(-contact, contact, smoothstep(0, 1, u)) - 0.128 * sin(TAU * u)
		lift = pow(sin(PI * u), 2) * (0.135 + 0.082 * cos(PI * u))
		toe = 0.88 * sin(PI * u) * (0.74 + 0.55 * cos(PI * u)) - 0.18 * smoothstep(0.60, 0.84, u) * (1.0 - smoothstep(0.86, 1, u))
	var target := Vector2(lerpf(ANKLE.z, ankle_z, pace), ANKLE.y - HIP.y - height + pace * (lift + maxf(0, 0.11 * sin(toe))))
	var a := HIP.distance_to(KNEE)
	var b := KNEE.distance_to(ANKLE)
	var d := minf(target.length(), a + b - 0.00001)
	var hip_angle := atan2(target.x, -target.y) + acos(clampf((a*a + d*d - b*b) / (2*a*d), -1, 1))
	var lower_angle := hip_angle - acos(clampf((d*d - a*a - b*b) / (2*a*b), -1, 1))
	var thigh_angle := atan2(KNEE.z, HIP.y - KNEE.y) - hip_angle
	var shin_angle := atan2(ANKLE.z - KNEE.z, KNEE.y - ANKLE.y) - lower_angle
	var thigh := _pivot(HIP, Basis(Vector3.RIGHT, thigh_angle))
	var shin := thigh * _pivot(KNEE, Basis(Vector3.RIGHT, shin_angle - thigh_angle))
	var knee := thigh * _pivot(KNEE, Basis(Vector3.RIGHT, (shin_angle - thigh_angle) * 0.52))
	var boot := shin * _pivot(ANKLE, Basis(Vector3.RIGHT, toe * pace - shin_angle))
	var stride := _pivot(Vector3(0.084, HIP.y, 0), Basis(Vector3.BACK, -0.10 * pace))
	var base := root_pose * flip * stride
	# Conjugate the pose only. Both sides are already present in the assembly.
	runner.get_node("Thigh" + suffix).transform = base * thigh * flip
	runner.get_node("Knee" + suffix).transform = base * knee * flip
	runner.get_node("Shin" + suffix).transform = base * shin * flip
	runner.get_node("Boot" + suffix).transform = base * boot * flip
	var swing := cos(TAU * (phase + 0.065))
	var upper := _pivot(SHOULDER, Basis(Vector3.RIGHT, (0.26 + 0.59 * swing) * pace))
	var elbow := _pivot(ELBOW, Basis(Vector3.RIGHT, (-1.35 + 0.15 * swing) * pace) * Basis(Vector3.BACK, -0.46 * pace))
	runner.get_node("Upper" + suffix).transform = rig.transform * flip * upper * flip
	runner.get_node("Forearm" + suffix).transform = rig.transform * flip * upper * elbow * flip


func _stride(frame: int) -> void:
	var t := frame / 60.0
	pace = smoothstep(0.22, 1.04, t) * (1.0 - smoothstep(5.95, 6.54, t))
	distance += SPEED * pace / 60.0
	cycle = distance / STRIDE
	var phase := TAU * cycle
	height = pace * (-0.018 - 0.025 * cos(2 * (phase - 0.88)))
	root_pose = Transform3D(Basis.IDENTITY, Vector3(0.012 * cos(phase - 0.85) * pace, height, distance))
	var lean := 0.14 * pace + 0.012 * sin(phase * 2) * pace
	var twist := -0.032 * cos(phase + 0.35) * pace
	rig.transform = root_pose * _pivot(HIP, Basis(Vector3.RIGHT, lean) * Basis(Vector3.UP, twist))
	var sk := rig.skeleton
	var h := sk.find_bone("Head")
	sk.set_bone_pose_rotation(h, Quaternion(Vector3.UP, -twist * 0.78) * Quaternion(Vector3.RIGHT, -lean * 0.76))
	rig.wind(Vector3.ZERO)
	runner.get_node("Torso").transform = rig.transform
	if runner.wearable:
		runner.wearable.advance(1.0 / 60.0)
	runner.get_node("Visor").transform = rig.transform * sk.get_bone_global_pose(h) * sk.get_bone_global_rest(h).affine_inverse()
	for side in 2:
		_limbs(side)
	var angle := 0.54 + 1.02 * smoothstep(0.55, 2.4, t) - 1.62 * smoothstep(3.18, 5.4, t) - 0.73 * smoothstep(5.6, 6.96, t)
	var focus := Vector3(0, 0.565 + height * 0.12, distance - 0.09 * pace)
	var radius := 2.60 - 0.18 * smoothstep(3.6, 5.1, t) + 0.23 * smoothstep(5.62, 6.8, t)
	camera.look_at_from_position(focus + Vector3(sin(angle) * radius, 0.36 + 0.29 * cos(angle), -cos(angle) * radius), focus)
	shot = frame
	view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _fit_runner(bare := false) -> bool:
	if not await _fit():
		return false
	# The cloth fitting provides the spring rig and GPU simulation only.
	for label in ["Hood", "Mantle", "Cape"]:
		rig.find_child(label, true, false).hide()
	runner = Assembly.new()
	root.add_child(runner)
	return runner.load_latest(bare, rig)


func _run() -> void:
	if not await _fit_runner():
		quit(1)
		return
	run_dir = capture_dir + "run/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(run_dir))
	_studio_run()
	for tick in 180:
		await RenderingServer.frame_post_draw
	_sample()
	var hanging_z: float = _measure(0.2)[2]
	var log_file := FileAccess.open(run_dir + "stride.csv", FileAccess.WRITE)
	var poses := FileAccess.open(run_dir + "motion.f32", FileAccess.WRITE)
	poses.store_32(Cloth.COLUMNS)
	poses.store_32(Cloth.ROWS)
	poses.store_buffer(rig.rest.to_byte_array())
	for frame in LENGTH:
		await physics_frame
		_stride(frame)
		await RenderingServer.frame_post_draw
		_sample()
		var m := _measure(0.2)
		m[2] -= hanging_z
		var row := [frame, distance, pace * SPEED] + m
		log_file.store_csv_line(PackedStringArray(row.map(func(x): return str(x))))
		poses.store_buffer(points.to_byte_array())
		for part in ["Thigh", "Knee", "Shin", "Boot", "ThighR", "KneeR", "ShinR", "BootR", "Upper", "Forearm", "UpperR", "ForearmR"]:
			var tr: Transform3D = rig.transform.affine_inverse() * runner.get_node(part).transform
			for column: Vector3 in [tr.basis.x, tr.basis.y, tr.basis.z, tr.origin]:
				poses.store_buffer(PackedFloat32Array([column.x, column.y, column.z]).to_byte_array())
		peak = maxf(peak, m[5])
		if frame % 60 == 0:
			print(frame, "  ", row)
	poses.close()
	log_file.close()
	print("distance ", distance, " stretch ", peak, " written ", written)
	quit(1 if failed or written != LENGTH else 0)
