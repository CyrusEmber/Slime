extends SceneTree

## GPU regression for transparent forms on both sides of the moving ocean.
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_valid_filename() or args[0] in [".", ".."]:
		quit(1)
		return
	var folder := "res://screenshots/islet/" + args[0]
	if DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var course: Node3D = entry.get_node("Islet").course
	var player: Node3D = course.player_state
	var camera: Camera3D = course.camera
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.visible = false
	for i in 55:
		await RenderingServer.frame_post_draw
	camera.set_process(false)
	camera.set_physics_process(false)
	var companion: Node3D = course.get_node("SpaceSlime")
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	var failed := false
	for shot in ["air", "below", "split", "deep", "above", "crossing", "front", "back", "window", "heat", "grazing", "window_gap"]:
		var y := -1.65 if shot in ["deep", "above"] else 0.72
		if shot == "window_gap":
			# Keep a clear air gap for the displacement control. At contact
			# the transmitted path approaches zero near the centre of the body.
			y = 1.65
		if shot == "heat":
			y = -2.8
		if shot in ["split", "crossing"]:
			y = 0.0
		if shot in ["front", "back"]:
			y = -2.8 if shot == "front" else -1.65
		player.spawn("fire", Vector3(22, y, -24))
		player.burn_intensity = 1.0
		for i in (100 if shot == "heat" else 9):
			if shot == "heat" and i == 6:
				# Hold the physics pose while the attached heat and particle clocks run.
				player.body.get_node("Flames").process_mode = Node.PROCESS_MODE_ALWAYS
				player.body.get_node("Flames")._boiling.process_mode = Node.PROCESS_MODE_ALWAYS
				paused = true
			var center: Vector3 = player.body.body_center()
			var aim := center.lerp(companion.global_position, 0.42)
			var eye := aim + Vector3(0.0, 0.28, 2.6)
			if shot == "heat":
				eye = aim + Vector3(0.0, 0.9, 2.6)
			elif shot in ["window", "window_gap"]:
				eye = aim + Vector3(0.0, -2.9, 0.65)
			elif shot == "grazing":
				eye = aim + Vector3(0, 0, 6.0)
				eye.y = -0.55
			elif shot in ["below", "split"]:
				eye.y = -0.85
			elif shot == "above":
				eye.y = 1.8
			elif shot == "crossing":
				eye.y = 0.0
			elif shot in ["front", "back"]:
				var axis := center.direction_to(companion.global_position)
				eye = aim + axis * (2.4 if shot == "front" else -2.4)
			camera.look_at_from_position(eye, aim)
			await RenderingServer.frame_post_draw
			if shot == "heat" and i in [12, 36, 60, 84]:
				print("thermal ", i, " ", center, " ", player.body.get_node("Flames")._submerged)
				if root.get_texture().get_image().save_png(folder.path_join("rise_%d.png" % i)) != OK:
					quit(1)
					return
		if shot == "heat":
			player.body.get_node("Flames").process_mode = Node.PROCESS_MODE_INHERIT
			player.body.get_node("Flames")._boiling.process_mode = Node.PROCESS_MODE_INHERIT
		var overlap: bool = shot in ["front", "back"]
		if overlap:
			paused = true
			await RenderingServer.frame_post_draw
		if shot in ["air", "front", "heat", "window"]:
			paused = true
			var timings := PackedFloat32Array()
			var air_timings := PackedFloat32Array()
			var capture: SubViewport
			if shot == "window":
				capture = entry.get_node("Islet/Water/Sea")._camera.optics._air_view
				RenderingServer.viewport_set_measure_render_time(capture.get_viewport_rid(), true)
			for frame in 36:
				if capture:
					capture.render_target_update_mode = SubViewport.UPDATE_ONCE
				await RenderingServer.frame_post_draw
				if capture and frame >= 12:
					air_timings.append(RenderingServer.viewport_get_measured_render_time_gpu(capture.get_viewport_rid()))
				if frame >= 12:
					timings.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
			if capture:
				air_timings.sort()
				print("Attachment gpu ms median=", air_timings[12], " p95=", air_timings[22])
			timings.sort()
			print(shot, " gpu ms median=", timings[12], " p95=", timings[22],
					" draws=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
					" video bytes=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
			paused = overlap or shot == "heat"
		var image := root.get_texture().get_image()
		if image.save_png(folder.path_join(shot + ".png")) != OK:
			quit(1)
			return
		# Compare central patches away from wave edges. The eyes and rim are
		# small, so measure peak brightness for the lens and coverage for fire.
		var fire := camera.unproject_position(player.body.body_center())
		var lens := camera.unproject_position(companion.global_position)
		var scale := image.get_height() / 1080.0
		if overlap:
			companion.hide()
			await RenderingServer.frame_post_draw
			var without := root.get_texture().get_image()
			companion.show()
			paused = false
			var changed := 0
			for x in range(-90, 91):
				for row in range(-90, 91):
					var pixel := Vector2i(lens + Vector2(x, row) * scale)
					if absf(image.get_pixelv(pixel).b - without.get_pixelv(pixel).b) > 0.1:
						changed += 1
			print(shot, " lens contrast pixels=", changed)
			if (shot == "front" and changed < 100) or (shot == "back" and changed > 20):
				push_error(shot + ": incorrect lens occlusion")
				failed = true
			continue
		if shot == "heat":
			var flame: Node3D = player.body.get_node("Flames")
			var strength: float = flame._submerged
			flame._submerged = strength * 0.2
			await RenderingServer.frame_post_draw
			var low := root.get_texture().get_image()
			flame._submerged = 0.0
			await RenderingServer.frame_post_draw
			var cold := root.get_texture().get_image()
			if cold.save_png(folder.path_join("no_heat.png")) != OK:
				quit(1)
				return
			var strong := _contrast(image, cold, fire, scale)
			flame._boiling.hide()
			await RenderingServer.frame_post_draw
			var bubbles := _contrast(cold, root.get_texture().get_image(), fire + Vector2.UP * 200 * scale, scale)
			flame._boiling.show()
			print("Bubble contrast=", bubbles)
			if bubbles < 0.001:
				push_error("Missing rising bubbles above the submerged skin")
				failed = true
			var weak := _contrast(low, cold, fire, scale)
			var cool := _contrast(image, cold, fire + Vector2.RIGHT * 660 * scale, scale)
			print("Heat signal high=", strong, " low=", weak, " outside=", cool)
			if strong <= weak or weak < 0.0001 or cool > weak * 0.1 or not flame._boiling.emitting or flame._steam.emitting:
				push_error("Heat must bend nearby samples with increasing burn and leave distant water stable")
				failed = true
			paused = false
		var warm := 0
		var peak := 0.0
		for x in range(-30, 31):
			for y_px in range(-30, 31):
				var offset := Vector2(x, y_px) * scale
				var color := image.get_pixelv(Vector2i(fire + offset))
				if color.r > 0.63 and color.r - color.b > 0.25:
					warm += 1
				peak = maxf(peak, image.get_pixelv(Vector2i(lens + offset)).r)
		var coverage := warm / (61.0 * 61.0)
		print(shot, " fire=", coverage, " lens=", peak)
		if shot in ["air", "deep"] and (coverage < 0.35 or peak < 0.85):
			push_error(shot + ": lost a visible slime")
			failed = true
		if shot == "grazing" and coverage > 0.05:
			push_error("Airborne fire visible through the reflection region")
			failed = true
		if shot in ["window", "window_gap", "above"]:
			paused = true
			var surface: ShaderMaterial = entry.get_node("Islet/Water").material_override
			var refraction: float = surface.get_shader_parameter("_Crest_RefractionStrength")
			surface.set_shader_parameter("_Crest_RefractionStrength", 0.0)
			await RenderingServer.frame_post_draw
			var straight := root.get_texture().get_image()
			await RenderingServer.frame_post_draw
			var drift := _edge_shift(straight, root.get_texture().get_image(), fire, scale)
			surface.set_shader_parameter("_Crest_RefractionStrength", refraction)
			if shot == "window":
				var optics = entry.get_node("Islet/Water/Sea")._camera.optics
				if not await _air_blocker(optics, camera, fire):
					push_error("Transmitted particles crossed an opaque blocker")
					failed = true
			paused = false
			var shift := _edge_shift(image, straight, fire, scale)
			print(shot, " fire edge displacement px=", shift, " control drift=", drift)
			if straight.save_png(folder.path_join(shot + "_straight.png")) != OK or shift < 2.0 or drift >= 1.0:
				push_error(shot + ": missing refracted fire silhouette")
				failed = true
		if shot in ["window", "above"] and coverage < 0.1:
			push_error("Missing transmission through the water interface")
			failed = true
	# Exercise the normal soft-body factory with an unknown, transmissive material.
	player.unlock_variant("probe_glass", "water")
	player.profiles.probe_glass.material.lens_strength = 0.8
	player.spawn("probe_glass", Vector3(22, -1.65, -24))
	for i in 9:
		await RenderingServer.frame_post_draw
	paused = true
	var at: Vector3 = player.body.body_center()
	camera.look_at_from_position(at + Vector3(0.15, 0.72, 2.3), at)
	await RenderingServer.frame_post_draw
	var glass := root.get_texture().get_image()
	var optics = entry.get_node("Islet/Water/Sea")._camera.optics
	var layer_count: int = optics.bind(camera, [])
	var skin: ShaderMaterial = player.body.body_surface_material()
	var previous = skin.get_shader_parameter("cargo_sphere")
	skin.set_shader_parameter("cargo_sphere", Vector4(at.x, at.y, at.z, 0.15))
	await RenderingServer.frame_post_draw
	var loaded := root.get_texture().get_image()
	skin.set_shader_parameter("cargo_sphere", previous)
	var cargo := _contrast(glass, loaded, camera.unproject_position(at), glass.get_height()/1080.0)
	print("Single cargo contrast=", cargo)
	if cargo < 0.001 or loaded.save_png(folder.path_join("cargo.png")) != OK:
		push_error("Clear shell lost its single cargo")
		failed = true
	player.body.remove_from_group(preload("res://scripts/environment/optical_layers.gd").GROUP)
	await RenderingServer.frame_post_draw
	var clear := root.get_texture().get_image()
	var signal_level := _contrast(glass, clear, camera.unproject_position(at), glass.get_height()/1080.0)
	print("Unknown glass layers=", layer_count, " signal=", signal_level)
	if layer_count != 2 or signal_level < 0.0001 or glass.save_png(folder.path_join("glass.png")) != OK:
		push_error("Unknown glass material failed to join the shared pass")
		failed = true
	# Stack copies on the same sightline, farthest first. The companion outside
	# the stack must still affect its own pixels.
	var extra: Array[MeshInstance3D] = []
	for i in 5:
		var copy := MeshInstance3D.new()
		copy.mesh = companion._lens.mesh
		copy.material_override = companion._material.duplicate()
		course.add_child(copy)
		copy.global_position = at.lerp(camera.global_position, 0.08 * i)
		if not preload("res://scripts/environment/optical_layers.gd").register_lens(copy):
			failed = true
		extra.append(copy)
	var times := PackedFloat32Array()
	for i in 36:
		await RenderingServer.frame_post_draw
		if i >= 12:
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
	times.sort()
	print("Overflow=", optics.overflow, " median=", times[12], " p95=", times[22])
	var stack := root.get_texture().get_image()
	var overflow: int = optics.overflow
	companion.hide()
	await RenderingServer.frame_post_draw
	var isolated := _contrast(stack, root.get_texture().get_image(), camera.unproject_position(companion.global_position), stack.get_height()/1080.0)
	companion.show()
	print("Isolated lens contrast=", isolated)
	if overflow != 1 or isolated < 0.001:
		push_error("Incorrect optical capacity")
		failed = true
	# Remove bending and eyes on the four nearer lenses so the fifth
	# pair of eyes can be measured independently of their magnification.
	for i in range(1, extra.size()):
		extra[i].material_override.set_shader_parameter("magnification", 0.0)
		extra[i].material_override.set_shader_parameter("eyes", Vector2.ZERO)
	extra[0].material_override.set_shader_parameter("eyes", Vector2.ONE)
	await RenderingServer.frame_post_draw
	var with_eyes := root.get_texture().get_image()
	extra[0].material_override.set_shader_parameter("eyes", Vector2.ZERO)
	await RenderingServer.frame_post_draw
	var residual := _contrast(with_eyes, root.get_texture().get_image(), camera.unproject_position(at), stack.get_height()/1080.0)
	print("Fifth lens eye contrast=", residual)
	if residual < 0.0001:
		push_error("Layer overflow erased the far lens features")
		failed = true
	for copy in extra:
		copy.free()
	paused = false
	player.spawn("water", at)
	await RenderingServer.frame_post_draw
	if optics.bind(camera, []) != 1:
		push_error("Old optical layers survived a form change")
		failed = true
	if OS.get_environment("SLIME_RECORD_OPTICS") == "1":
		var sea := entry.get_node("Islet/Water/Sea")
		if not await _record(folder, player, camera, companion, sea):
			failed = true
	quit(1 if failed else 0)


func _record(folder: String, player: Node3D, camera: Camera3D, companion: Node3D, sea: Node) -> bool:
	# Keep simulation time for the waves and effects while holding the body
	# pose. Each take uses an ordinary spawn and a camera orbit.
	sea.process_mode = Node.PROCESS_MODE_ALWAYS
	var frame := 0
	for height in [0.68, -2.8]:
		player.spawn("fire", Vector3(22, height, -24))
		for i in 7:
			await RenderingServer.frame_post_draw
		var flames := player.body.get_node("Flames") as Node3D
		flames.process_mode = Node.PROCESS_MODE_ALWAYS
		if flames._boiling:
			flames._boiling.process_mode = Node.PROCESS_MODE_ALWAYS
		paused = true
		var center: Vector3 = player.body.body_center()
		var aim := center.lerp(companion.global_position, 0.4)
		for i in 240:
			var t := smoothstep(0.0, 239.0, i)
			var axis := center.direction_to(companion.global_position)
			var offset := Vector3(0.05, 0.9, 2.6)
			if height > 0.0:
				offset = Vector3(0.05, 0.7 - 3.6 * t, 2.6 - 1.8 * t)
			else:
				offset = offset.lerp(axis * 2.4, sin(PI * t)).normalized() * 2.5
			camera.look_at_from_position(aim + offset, aim)
			await RenderingServer.frame_post_draw
			if i % 2 == 0:
				var shot := root.get_texture().get_image()
				if shot.save_jpg(folder.path_join("frame_%03d.jpg" % frame), 0.95) != OK:
					return false
				frame += 1
		paused = false
	print("Recorded frames=", frame)
	return true


func _contrast(a: Image, b: Image, center: Vector2, scale: float) -> float:
	var total := 0.0
	var samples := 0
	for y in range(-300, 230, 3):
		for x in range(-210, 210, 3):
			var pixel := Vector2i(center + Vector2(x, y) * scale)
			if Rect2i(Vector2i.ZERO, a.get_size()).has_point(pixel):
				var delta := a.get_pixelv(pixel) - b.get_pixelv(pixel)
				total += absf(delta.r) + absf(delta.g) + absf(delta.b)
				samples += 1
	return total / maxf(1, samples)


# Compare warm silhouette edges on scanlines where both frames contain the body.
func _edge_shift(a: Image, b: Image, center: Vector2, scale: float) -> float:
	var shifts := PackedFloat32Array()
	for y in range(-220, 221, 3):
		var edges: Array[Vector2] = []
		for frame in [a, b]:
			var span := Vector2(261, -261)
			var hits := 0
			for x in range(-260, 261):
				var pixel := Vector2i(center + Vector2(x, y) * scale)
				if not Rect2i(Vector2i.ZERO, a.get_size()).has_point(pixel):
					continue
				var color: Color = frame.get_pixelv(pixel)
				# The pale shell crosses from blue water to red gel before
				# reaching the high-saturation core used for coverage.
				if color.r > 0.63 and color.r > color.b:
					span.x = minf(span.x, x)
					span.y = x
					hits += 1
			if hits >= 20:
				edges.append(span)
		if edges.size() == 2:
			var d := (edges[0] - edges[1]).abs()
			shifts.append((d.x + d.y) * 0.5)
	if shifts.size() < 10:
		return 0.0
	shifts.sort()
	return shifts[shifts.size() >> 1]


func _air_blocker(optics: RefCounted, camera: Camera3D, center: Vector2) -> bool:
	var capture: SubViewport = optics._air_view
	var before := capture.get_texture().get_image()
	var blocker := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(4, 4)
	blocker.mesh = quad
	camera.add_child(blocker)
	# Cover only the left half of the plume, preserving the other half.
	var depth := camera.near * 1.5
	var cut := camera.project_position(center, depth)
	blocker.position = camera.to_local(cut) - Vector3.RIGHT * quad.size.x * 0.5
	capture.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var after := capture.get_texture().get_image()
	blocker.free()
	capture.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var visible := 0
	var leaked := 0
	var retained := 0
	var region := Rect2i(Vector2i(center) - Vector2i(240, 240), Vector2i(480, 480))
	region = region.intersection(Rect2i(Vector2i.ZERO, before.get_size()))
	for y in range(region.position.y, region.end.y, 2):
		for x in range(region.position.x, region.end.x, 2):
			if x < center.x - 2:
				if before.get_pixel(x, y).a > 0.05:
					visible += 1
				if after.get_pixel(x, y).a > 0.05:
					leaked += 1
			elif x > center.x + 2 and after.get_pixel(x, y).a > 0.05:
				retained += 1
	print("Air samples blocked=", visible, " leaks=", leaked, " retained=", retained)
	return visible > 20 and leaked == 0 and retained > 20
