extends "res://tools/probe_hero1_run.gd"

## Use tools/capture.py with SLIME_CLOTH_CAPTURE set to an empty output folder.
## Default: latest assembly close-up. --bare removes the candidate. --stride uses
## the articulated run rig. Headless checks the same chest trajectory at 60 Hz.
const Necklace := preload("res://scripts/hero1/hero1_necklace.gd")
const FRAMES := 300
const RATE := 60.0

var wearable: Necklace
var bare := "--bare" in OS.get_cmdline_user_args()
var stride := "--stride" in OS.get_cmdline_user_args()
var render := DisplayServer.get_name() != "headless"
var max_strain := 0.0
var clearance := INF
var excursions := Vector3.ZERO


func _initialize() -> void:
	capture_dir = OS.get_environment("SLIME_CLOTH_CAPTURE").trim_suffix("/") + "/"
	if (render and capture_dir == "/") or (stride and not render):
		push_error("Set SLIME_CLOTH_CAPTURE for GPU captures. The run rig requires a GPU.")
		quit(1)
		return
	_run.call_deferred()


func _dress() -> bool:
	if stride:
		if not await _fit_runner(bare):
			return false
	else:
		rig.free()
		runner = Assembly.new()
		root.add_child(runner)
		if not runner.load_latest(bare, null, false):
			return false
	wearable = runner.wearable
	return true


func _run() -> void:
	if not await _dress():
		quit(1)
		return
	run_dir = capture_dir
	if render:
		_studio_run()
		camera.near = 0.025
		camera.fov = 27.0
		camera.environment.fog_enabled = false
		for light in root.get_children():
			if light is DirectionalLight3D:
				light.directional_shadow_max_distance = 2.5 if stride else 1.4
				light.shadow_normal_bias = 0.1
		for tick in (90 if stride else 1):
			await RenderingServer.frame_post_draw
	var frames := LENGTH if stride else FRAMES
	for frame in frames:
		if stride:
			await physics_frame
			_stride(frame)
			var focus := Vector3(0, 0.89 + height * 0.35, distance)
			var angle := 0.46 * cos(TAU * frame / frames)
			camera.look_at_from_position(focus + Vector3(sin(angle), 0.06, cos(angle)) * 1.6, focus)
		else:
			_motion(frame / RATE)
		if wearable:
			if not stride:
				wearable.advance(1.0 / RATE)
			_check(frame)
		if render and (stride or frame % 2 == 0):
			shot = frame if stride else frame >> 1
			view.render_target_update_mode = SubViewport.UPDATE_ONCE
			await RenderingServer.frame_post_draw
	if wearable:
		var end := _offset().length()
		print("Max link strain ", max_strain, ", lateral swing (m) ", excursions,
				", settled (m) ", end, ", min envelope clearance (m) ", clearance)
		if not stride and excursions[excursions.min_axis_index()] < 0.003:
			failed = true
		if max_strain > 0.04 or end > 0.001 or clearance < 0.0002:
			failed = true
		if not render and not _check_flame():
			push_error("Hero1 necklace emission or light controls failed")
			failed = true
	var expected := frames if stride else frames >> 1
	quit(1 if failed or (render and written != expected) else 0)


func _check_flame() -> bool:
	var fire: ShaderMaterial
	var tongues := 0
	for piece in wearable.pendant.get_children():
		if piece is MeshInstance3D:
			for surface in piece.mesh.get_surface_count():
				var override := piece.get_surface_override_material(surface) as ShaderMaterial
				if not override:
					continue
				if piece.mesh.surface_get_material(surface).resource_name != Necklace.FIRE_SURFACE:
					return false
				if fire and fire != override:
					return false
				fire = override
				tongues += 1
	var spill := wearable.pendant.get_node_or_null("EmberSpill") as OmniLight3D
	var plume := wearable.pendant.get_node_or_null("LivingFlame") as MeshInstance3D
	if tongues != 2 or not spill or not plume or not plume.mesh:
		return false
	var ash := plume.get_node_or_null("PendantAsh") as GPUParticles3D
	if not ash or ash.amount != 24 or ash.local_coords or not ash.emitting or not ash.draw_pass_1:
		return false
	var shell := plume.material_override as ShaderMaterial
	if not shell or shell.shader != Necklace.TwinFlame.FLAME or not shell.get_shader_parameter("fire_noise"):
		return false
	# Both tips are in the same draw, with different phases selected by UV2.x.
	var tips := Vector2.ZERO
	var arrays := plume.mesh.surface_get_arrays(0)
	for i in arrays[Mesh.ARRAY_VERTEX].size():
		var side := int(arrays[Mesh.ARRAY_TEX_UV2][i].x)
		tips[side] = maxf(tips[side], arrays[Mesh.ARRAY_VERTEX][i].y)
	if tips.x <= tips.y or tips.y <= 0.0:
		return false
	wearable.flame_energy = 1.7
	wearable.flame_spill = 1.0
	wearable.flame_flicker = 0.0
	wearable.advance(1.0 / RATE)
	if not spill.visible or not plume.visible or not is_zero_approx(shell.get_shader_parameter("flicker")):
		return false
	wearable.flame_energy = 0.0
	wearable.advance(1.0 / RATE)
	if spill.visible or plume.visible or ash.emitting or not is_zero_approx(fire.get_shader_parameter("energy")):
		return false
	wearable.flame_energy = 1.7
	wearable.flame_color = Color.ORANGE_RED
	wearable.flame_spill = 0.0
	wearable.advance(1.0 / RATE)
	if spill.visible or not is_equal_approx(fire.get_shader_parameter("energy"), 1.7):
		return false
	if not plume.visible or fire.get_shader_parameter("flame_color") != wearable.flame_color:
		return false
	for param in ["phase", "energy", "flame_color", "fire_noise"]:
		if shell.get_shader_parameter(param) != fire.get_shader_parameter(param):
			return false
	var phase: float = fire.get_shader_parameter("phase")
	var lean: Vector2 = shell.get_shader_parameter("lean")
	wearable.flame_speed = 0.0
	wearable.flame_flicker = 0.5
	wearable.skill_heat = 1.0
	wearable.advance(1.0 / RATE)
	if not ash.emitting or not is_zero_approx(ash.speed_scale) or not is_equal_approx(
			ash.process_material.get_shader_parameter("heat"), 1.0):
		return false
	if shell.get_shader_parameter("lean") != lean or not is_equal_approx(shell.get_shader_parameter("phase"), phase):
		return false
	if not is_equal_approx(shell.get_shader_parameter("skill_heat"), 1.0):
		return false
	return is_equal_approx(fire.get_shader_parameter("phase"), phase) and is_equal_approx(
			fire.get_shader_parameter("flicker"), 0.5)


func _offset() -> Vector3:
	var centre := Necklace.EYE + Necklace.DROP
	return wearable.pendant.transform * centre - centre


func _check(frame: int) -> void:
	var joint := wearable.pendant.transform * Necklace.EYE
	if not joint.is_finite() or joint.distance_to(wearable.ring.position) > 0.00001:
		failed = true
	for contact: Vector3 in Necklace.CONTACTS:
		var point := wearable.pendant.transform * contact
		clearance = minf(clearance, point.z - Necklace.chest_depth(point))
	for i in range(1, Necklace.COUNT):
		var length := wearable.points[i].distance_to(wearable.points[i - 1])
		var rest := wearable.rest[i].distance_to(wearable.rest[i - 1])
		max_strain = maxf(max_strain, absf(length / rest - 1.0))
	var phase := 0 if frame < 136 else (1 if frame < 182 else 2)
	excursions[phase] = maxf(excursions[phase], absf(_offset().x))


# The input drives only the chest. Running follows the existing stride probe.
# A turn and a short strike/recovery exercise angular acceleration and braking.
func _motion(t: float) -> void:
	pace = smoothstep(0.32, 0.8, t) * (1.0 - smoothstep(1.88, 2.28, t))
	distance += SPEED * pace / RATE
	var phase := TAU * distance / STRIDE
	height = pace * (-0.018 - 0.025 * cos(2 * (phase - 0.88)))
	var turn := smoothstep(2.26, 2.68, t) - smoothstep(3.68, 4.19, t)
	var strike := smoothstep(3.04, 3.29, t) - smoothstep(3.38, 3.86, t)
	var drift := Vector3(0.012 * cos(phase - 0.85) * pace, height, distance + 0.062 * strike)
	var lean := (0.14 + 0.012 * sin(phase * 2)) * pace + 0.17 * strike
	var twist := -0.032 * cos(phase + 0.35) * pace + 0.76 * turn - 1.16 * strike
	runner.transform = Transform3D(Basis.IDENTITY, drift) * _pivot(HIP, Basis(Vector3.UP, twist) * Basis(Vector3.RIGHT, lean))
	if not render:
		return
	var focus := runner.transform * Vector3(0, 0.861, 0.092)
	var angle := -0.09 + 0.36 * turn
	camera.look_at_from_position(focus + Vector3(sin(angle), 0.105, cos(angle)) * 0.446, focus)
