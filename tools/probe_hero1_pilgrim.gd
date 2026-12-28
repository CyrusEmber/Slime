extends "res://tools/probe_hero1_run.gd"

## First encounter. The camera stays at slime height while the pilgrim passes.
## Distances are metres in the assembled armor's +Z forward frame.
const Vespers := preload("res://scripts/hero1/hero1_vespers.gd")
const RATE := 60.0
const FRAMES := 600
const STEP := 0.27
const BEAT := 0.60
const PALM := Vespers.PALM
const GRIP := Vector3(0.0, 0.925, 0.0)

var sword: Node3D
var hand: Node3D
var reach_error := 0.0
var slip := 0.0
var grip_error := 0.0


# Solve a rigid two-link chain, retaining the lengths of the fitted plates.
func _bend(start: Vector3, end: Vector3, a: float, b: float, pole: Vector3) -> Vector3:
	var axis := (end - start).normalized()
	var d := start.distance_to(end)
	var x := (a * a + d * d - b * b) / (2.0 * d)
	return start + axis * x + pole.slide(axis).normalized() * sqrt(maxf(0.0, a * a - x * x))


func _align(start: Vector3, end: Vector3, target: Vector3, tip: Vector3) -> Transform3D:
	var turn := Basis(Quaternion((end - start).normalized(), (tip - target).normalized()))
	return Transform3D(turn, target - turn * start)


func _shoulder_sword() -> bool:
	sword = Vespers.load_latest()
	if not sword:
		return false
	runner.get_node("Torso").add_child(sword)
	Vespers.light_guard(sword, runner.wearable)
	hand = Vespers.grasp(runner, 1)
	# The blade runs from +Y at the pommel to zero at the point.
	var carry := Basis(Vector3.UP, 0.21) * Basis(Vector3.RIGHT, -PI + 0.60)
	# Roll the flat outwards, resting the lower bevel on the pauldron ridge.
	var grip := Vector3(0.165, 1.004, 0.0) - carry.z * 0.266
	var blade := Basis(carry.x, -carry.z, carry.y) * Basis(Vector3.UP, -0.80)
	sword.transform = Transform3D(blade, grip - blade * GRIP)
	var palm := carry * Basis(Vector3.BACK, -0.65) * Basis(Vector3.RIGHT, 0.30)
	hand.transform = Transform3D(palm, grip - palm * PALM)
	# Keep the elbow tucked under the weight of the blade during travel.
	reach_error = Vespers.fit_arm(runner.get_node("Torso"), hand, 1, Vector3(0.5, -1, -0.15))
	return true


# Count heel strikes. Brake into the short ninth step, leave both feet
# planted through the look, then transfer weight onto the leading foot.
func _steps(t: float) -> float:
	var walk := t / BEAT
	if walk < 8.5:
		return walk
	var stop := clampf(9.5 - walk, 0.0, 1.0)
	var depart := maxf(0.0, (t - 8.25) / BEAT)
	return 9.0 - 0.5 * stop * stop + (0.5 * depart * depart if depart < 1.0 else depart - 0.5)


func _footfall(index: int) -> float:
	return (index + 0.5) * STEP - (0.14 if index >= 9 else 0.0)


func _leg(side: int, steps: float) -> void:
	var suffix := "" if side == 0 else "R"
	var sign_x := 1.0 if side == 0 else -1.0
	var index := 2 * floori((steps - side) / 2.0) + side
	var phase := steps - index
	var swing := smoothstep(1.16, 2.0, phase)
	var z := lerpf(_footfall(index), _footfall(index + 2), swing)
	var toe := 0.32 * (smoothstep(0.86, 1.21, phase) - smoothstep(1.21, 1.67, phase))
	toe -= 0.115 * (1.0 - smoothstep(0, 0.145, phase) + smoothstep(1.56, 1.94, phase))
	toe *= 1.0 - smoothstep(8.78, 9.0, steps) + smoothstep(9.0, 9.23, steps)
	# Roll about the sole's loaded edge. The planted foot stays in world space.
	var edge := Vector3(0, 0, 0.135 if toe > 0.0 else -0.061)
	var boot := _pivot(edge, Basis(Vector3.RIGHT, toe))
	boot.origin += Vector3(-0.036 * sign_x, 0.043 * sin(PI * swing), z - ANKLE.z)
	var hip := HIP + Vector3(0.09 * sign_x, 0, 0)
	var knee := KNEE + Vector3(0.10 * sign_x, 0, 0)
	var ankle := ANKLE + Vector3(0.13 * sign_x, 0, 0)
	var top := root_pose * hip
	var foot := boot * ankle
	var bend := _bend(top, foot, hip.distance_to(knee), knee.distance_to(ankle), Vector3.BACK)
	var thigh := _align(hip, knee, top, bend)
	var shin := _align(knee, ankle, bend, foot)
	var cap := thigh.basis.slerp(shin.basis, 0.52)
	runner.get_node("Thigh" + suffix).transform = thigh
	runner.get_node("Knee" + suffix).transform = Transform3D(cap, bend - cap * knee)
	runner.get_node("Shin" + suffix).transform = shin
	runner.get_node("Boot" + suffix).transform = boot
	reach_error = maxf(reach_error, maxf((thigh * knee).distance_to(bend), (shin * ankle).distance_to(foot)))
	if phase <= 1.16:
		var contact: Vector3 = runner.get_node("Boot" + suffix).global_transform * edge
		var planted := Vector3(-0.036 * sign_x, 0, _footfall(index) - ANKLE.z) + edge
		slip = maxf(slip, contact.distance_to(planted))


func _pilgrim(t: float) -> void:
	var steps := _steps(t)
	var phase := PI * steps
	pace = 1.0 - smoothstep(5.1, 5.78, t) + smoothstep(8.18, 8.86, t)
	distance = STEP * steps - 0.07 * (smoothstep(8, 9, steps) + smoothstep(9, 10, steps))
	height = -0.009 - pace * (0.008 + 0.008 * cos(2.0 * phase - 0.52))
	var sway := 0.021 * sin(phase + 0.18) * pace
	root_pose = Transform3D(Basis.IDENTITY, Vector3(sway, height, distance))
	var breath := 0.006 * sin(1.94 * t)
	var look := smoothstep(6.04, 6.96, t) - smoothstep(8.02, 8.94, t)
	var lean := 0.053 * pace + 0.014 + breath - 0.045 * look
	var twist := 0.053 * cos(phase) * pace
	rig.transform = root_pose * _pivot(HIP, Basis(Vector3.RIGHT, lean) * Basis(Vector3.UP, twist))
	runner.get_node("Torso").transform = rig.transform
	var sk := rig.skeleton
	var h := sk.find_bone("Head")
	var pitch := -0.47 * look - 0.68 * lean + 0.025
	sk.set_bone_pose_rotation(sk.find_bone("Neck"), Quaternion(Vector3.RIGHT, pitch * 0.32))
	var turn := Quaternion(Vector3.UP, -twist - 0.16 * look)
	sk.set_bone_pose_rotation(h, turn * Quaternion(Vector3.RIGHT, pitch * 0.68))
	var visor := rig.transform * sk.get_bone_global_pose(h) * sk.get_bone_global_rest(h).affine_inverse()
	runner.get_node("Visor").transform = visor
	rig.wind(Vector3.ZERO)
	runner.wearable.advance(1.0 / RATE)
	for side in 2:
		_leg(side, steps)
	var swing := 0.28 * cos(phase - 0.20) * pace
	var upper := _pivot(SHOULDER, Basis(Vector3.RIGHT, 0.08 - swing) * Basis(Vector3.BACK, -0.11))
	var elbow := _pivot(ELBOW, Basis(Vector3.RIGHT, -0.21 - 0.25 * swing))
	var mirror := Transform3D(Basis.FLIP_X, Vector3.ZERO)
	runner.get_node("UpperR").transform = rig.transform * mirror * upper * mirror
	runner.get_node("ForearmR").transform = rig.transform * mirror * upper * elbow * mirror
	grip_error = maxf(grip_error, (sword.global_transform * GRIP).distance_to(hand.global_transform * PALM))


func _run() -> void:
	if not await _fit_runner() or not _shoulder_sword():
		quit(1)
		return
	run_dir = capture_dir
	_studio_run()
	camera.fov = 37.0
	camera.look_at_from_position(Vector3(2.18, 0.2, 3.44), Vector3(0, 0.73, 1.84))
	for tick in 180:
		await RenderingServer.frame_post_draw
	var hem := []
	var halt := 0.0
	for frame in FRAMES:
		await physics_frame
		_pilgrim(frame / RATE)
		shot = frame
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		_sample()
		var m := _measure(0.2)
		peak = maxf(peak, m[5])
		if frame % 15 == 0 and frame >= 300 and frame <= 495:
			hem.append(snappedf(m[2], 0.001))
		if frame == 342:
			halt = distance
		if frame >= 342 and frame <= 495:
			failed = failed or not is_equal_approx(distance, halt)
		if frame in [360, 444, 564]:
			var direction: Vector3 = runner.get_node("Visor").basis.z
			print(frame, " distance ", distance, " gaze ", direction)
			if frame == 444:
				failed = failed or direction.y < 0.35 or direction.z < 0.8
			else:
				failed = failed or absf(direction.y) > 0.1
	if halt < 2.0 or distance - halt < 0.5:
		push_error("Missing approach or departure.")
		failed = true
	print("Hem Z (m) from 5s by 0.25s ", hem)
	print("Reach error ", reach_error, ", slip ", slip, ", grip error ", grip_error,
			", stretch ", peak, ", frames ", written)
	quit(1 if failed or reach_error > 0.001 or slip > 0.0001 or grip_error > 0.0001 or written != FRAMES else 0)
