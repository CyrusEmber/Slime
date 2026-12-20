extends SceneTree

## Run one case per process: -- idle, -- jump, -- crawl, or -- move_crawl.
const PAD_TOP := 0.03
const CONTACT_TOLERANCE := 0.025

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	var mode := arguments[0] if not arguments.is_empty() else "idle"
	if mode not in ["idle", "jump", "crawl", "move_crawl"]:
		push_error("Unknown playground folding test: " + mode)
		quit(2)
		return
	var playground: Node3D = preload("res://scripts/gen/preset.gd").build("crawl_playground")
	var slime: SoftBody3D = playground.get_node("Slime")
	root.add_child(playground)
	if mode == "jump":
		var spawn := slime.position
		playground.get_node("HUD/Metrics").free()
		slime.free()
		slime = preload("res://tests/jump_body.gd").spawn(playground, spawn)
		playground.get_node("Camera3D").retarget(slime, spawn)
	var faces: PackedInt32Array = slime.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]

	var ticks := Engine.physics_ticks_per_second
	var action_start := 2 * ticks
	var crawl_end := 4 * ticks
	var charge_end := action_start + ceili(slime.jump_charge_time * ticks) if mode == "jump" else action_start
	var sample_count := 8 * ticks
	var minimum_y := INF
	var minimum_volume := INF
	var peak_folds := 0
	var recovered_folds := 0
	var action_start_position := Vector3.ZERO
	var rise := 0.0
	var travel := 0.0
	var crawling := mode.ends_with("crawl")
	for frame in sample_count:
		await physics_frame
		if frame < 2:
			continue
		var center: Vector3 = slime.body_center()
		if frame == action_start:
			action_start_position = center
			if mode == "jump":
				Input.action_press("jump")
			elif crawling:
				Input.action_press("crawl")
				if mode == "move_crawl":
					Input.action_press("move_right")
		if frame == charge_end and mode == "jump":
			Input.action_release("jump")
		if frame == crawl_end and crawling:
			Input.action_release("crawl")
			Input.action_release("move_right")
			travel = center.x - action_start_position.x
		if frame >= charge_end:
			rise = maxf(rise, center.y - action_start_position.y)

		var points: PackedVector3Array = slime.get("_points")
		for point in points:
			minimum_y = minf(minimum_y, point.y)
		var folds := 0
		var volume := 0.0
		for i in range(0, faces.size(), 3):
			var a := points[faces[i]] - center
			var b := points[faces[i + 1]] - center
			var c := points[faces[i + 2]] - center
			var inward := a.dot(b.cross(c))
			volume -= inward / 6.0
			if inward > 0.0:
				folds += 1
		minimum_volume = minf(minimum_volume, volume)
		peak_folds = maxi(peak_folds, folds)
		if frame >= sample_count - ticks:
			recovered_folds = maxi(recovered_folds, folds)

	print("%s: peak folds=%d, recovered folds=%d, min y=%.3f, min volume=%.3f, rise=%.3f, travel=%.3f" % [
		mode, peak_folds, recovered_folds, minimum_y, minimum_volume, rise, travel,
	])
	var shape_held := peak_folds == 0 and recovered_folds == 0 and minimum_volume >= 0.4
	var stayed_above_pad := minimum_y >= PAD_TOP - CONTACT_TOLERANCE
	var input_worked := (mode != "jump" or rise > 0.35) and (mode != "move_crawl" or travel > 1.0)
	if not shape_held or not stayed_above_pad or not input_worked:
		push_error("Playground folding regression: " + mode)
		quit(1)
		return
	print("PASS_playground_folding_" + mode)
	quit()
