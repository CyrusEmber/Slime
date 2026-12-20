extends SceneTree
## Run tools/capture.py --fixed-fps 60 --script res://tools/probe_slime_swim.gd -- OUTPUT_DIR
## Still lake, straight stroke driven by the player controller.

const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := OS.get_cmdline_user_args()[0]
	seed(2485)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(960, 540)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var island: Variant = entry.get_node("Islet")
	var state: Variant = island.course.player_state
	var camera: Variant = island.course.camera
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	for i in 24:
		await process_frame
	state.water_learned = true
	state.spawn("water", Vector3(island.ORIGIN.x - 1.9, 0.08, island.ORIGIN.y))
	var body: Variant = state.body.get_node("Slime")
	camera.set_physics_process(false)
	camera.set_process_input(false)
	camera.reset_orbit()
	body.face_yaw = PI * 0.5
	var previous: Vector3 = body.body_center()
	var start := 0.0
	var release := 0.0
	var rest_center := Vector3.ZERO
	var rest_points := PackedVector3Array()
	var upper_motion := 0.0
	var belly := 0
	var reach := 0.0
	var sweep := 0.0
	var last_shift := 0.0
	var kick_speed := 0.0
	var return_speed := 0.0
	var low := INF
	var rebound := -INF
	var next_dip := INF
	var peak := 0.0
	var retreat := 0.0
	var afloat := true
	for i in range(-90, 192):
		await physics_frame
		var center: Vector3 = body.body_center()
		if i == 0:
			rest_center = center
			# The controller reuses the sampled point buffers every other tick.
			rest_points = body.body_surface_points().duplicate()
			for n in rest_points.size():
				if rest_points[n].y < rest_points[belly].y:
					belly = n
		if i == 24:
			start = center.x
			Input.action_press("move_right")
		if i == 104:
			release = center.x
			Input.action_release("move_right")
		if i >= 0:
			afloat = afloat and body.touches_water() and not body.is_grounded()
			var contacts: Node = body.water_sampler.contacts
			var level: float = contacts.level + contacts.lift
			var points: PackedVector3Array = body.body_surface_points()
			for n in points.size():
				if points[n].y >= level:
					var offset := points[n] - center
					upper_motion = maxf(upper_motion, offset.distance_to(rest_points[n] - rest_center))
			var shift := (points[belly].x - center.x) - (rest_points[belly].x - rest_center.x)
			reach = maxf(reach, shift)
			sweep = minf(sweep, shift)
			# Measure the first kick and its full recovery, excluding startup and release.
			if i >= 35 and i < 94:
				kick_speed = maxf(kick_speed, (last_shift - shift) / DT)
				return_speed = maxf(return_speed, (shift - last_shift) / DT)
			last_shift = shift
		previous = center
		if i >= 24 and i < 104:
			peak = maxf(peak, body.body_velocity().x)
			if i < 70:
				low = minf(low, center.y)
			elif i < 90:
				rebound = maxf(rebound, center.y)
			else:
				next_dip = minf(next_dip, center.y)
			retreat = maxf(retreat, start - center.x)
		await process_frame
		camera.offset = Vector3(0, 1, 3)
		camera.fov = 33.0
		var aim := Vector3(center.x, 0.085, center.z)
		camera.look_at_from_position(aim + Vector3(1.55, 0.90, 2.08), aim)
		if i < 0:
			continue
		if i % 12 == 0:
			print("AT ", i, " ", center, " vx %.3f" % body.body_velocity().x)
		await RenderingServer.frame_post_draw
		if i % 2 == 0:
			var path := output.path_join("%03d.png" % (i / 2))
			if root.get_texture().get_image().save_png(path) != OK:
				quit(1)
				return
	var stats: Dictionary = body.get_metrics()
	print("SWIM dx ", release - start, " glide ", previous.x - release, " dip ", rest_center.y - low,
			" speed ", peak, " retreat ", retreat, " rest ", rest_center.y, " final ", previous,
			" afloat ", afloat, " cell ", stats.min_volume, " vol ", stats.min_total_volume,
			" bob ", rebound - low, " second dip ", rebound - next_dip,
			" upper motion ", upper_motion, " belly travel ", reach - sweep,
			" back m/s ", kick_speed, " forward m/s ", return_speed)
	var round_body := upper_motion < 0.025 and reach > 0.09 and sweep < -0.09
	# The same belly point travels 0.322 m during a running stride on level ground.
	var wide_stroke := reach - sweep > 0.322 and kick_speed > 3.35 and return_speed < 1.03
	var paddles := rebound - low > 0.07 and rebound - next_dip > 0.04
	var stable: bool = afloat and stats.min_volume > 0.0 and stats.min_total_volume > 0.85
	var advances := release - start > 0.5 and previous.x > release and retreat < 0.02
	var resurfaces := rest_center.y - low > 0.02 and absf(previous.y - rest_center.y) < 0.02
	entry.queue_free()
	for i in 6:
		await process_frame
	quit(0 if stable and advances and resurfaces and round_body and paddles and wide_stroke else 1)
