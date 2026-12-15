extends SceneTree
## Run with capture.py --fixed-fps 60 --script ... -- label

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var label := OS.get_cmdline_user_args()[0]
	if not label.is_valid_filename() or label in [".", ".."]:
		quit(1)
		return
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var sea := entry.get_node("Islet/Water/Sea")
	var preview = sea.crest_preview
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for i in 180:
		await process_frame
		if preview.ready:
			break
	if not preview.ready:
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--surface"):
		var ok := await _surface(entry.get_node("Islet"), sea, label)
		quit(int(not ok))
		return
	if OS.get_cmdline_user_args().has("--transport"):
		var transported := await _transport(sea)
		quit(int(not transported))
		return
	if OS.get_cmdline_user_args().has("--domains"):
		var isolated := await _domains(sea, label)
		quit(int(not isolated))
		return
	if OS.get_cmdline_user_args().has("--calm-entry") or OS.get_cmdline_user_args().has("--contact-entry"):
		var stable := await _calm_entry(entry.get_node("Islet"), sea)
		quit(int(not stable))
		return
	if OS.get_cmdline_user_args().has("--recovery"):
		var passed := await _recovery(entry.get_node("Islet"), sea)
		quit(int(not passed))
		return
	if OS.get_cmdline_user_args().has("--loads"):
		var passed := await _loads(entry.get_node("Islet"), sea)
		quit(int(not passed))
		return
	if OS.get_cmdline_user_args().has("--steering"):
		var passed := await _steering(entry.get_node("Islet"), sea)
		quit(int(not passed))
		return
	var cpu := []
	var gpu := []
	var ages := []
	var peak := 0
	for i in 180:
		await process_frame
		var result: Dictionary = preview.sample_fields(sea.get_parent(), Vector2(12, 12), 0.2)
		if i < 60:
			continue
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		peak = maxi(peak, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))
		if not result.is_empty():
			ages.append(Engine.get_physics_frames() - result.tick)
	print("ISLAND ", RenderingServer.get_video_adapter_name(), " ", root.size, " ", entry.get_node("Islet").weather_preset,
			" peak bytes ", peak, " samples ", ages.size(), " phase ", sea._elapsed)
	for series in [cpu, gpu, ages]:
		series.sort()
		if not series.is_empty():
			print("p50/p95/max ", series[series.size() / 2], " ", series[floori(0.95 * series.size())], " ", series.back())
	print("ISLAND_GPU buffer_bytes=", preview._sim.buffer_bytes, " fft=", preview._sim.fft_dispatches,
			" rejected=", preview.rejected, " dropped=", preview.dropped)
	var path := "res://screenshots/islet/" + label + ".png"
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir())) != OK:
		quit(1)
		return
	var saved := root.get_texture().get_image().save_png(path)
	quit(int(saved != OK or ages.size() != 120))


func _steering(island: Node, sea: Node) -> bool:
	var preview = sea.crest_preview
	var stream = sea.stream
	var currents := 0.0
	var observations := 0
	for frame in 240:
		await process_frame
		for i in range(1, 8):
			var t := i / 8.0
			var at: Vector2 = stream._head + stream.AXIS * (t * stream._length) + stream.AXIS.orthogonal() * 0.32 * sin(t * TAU)
			var sample: Dictionary = preview.sample_fields(sea.get_parent(), at, 0.5, 500 + i)
			if frame >= 120 and not sample.is_empty() and sample.shallow_depth > 0 and sample.ClipLod.x < 0.5:
				currents += Vector2(sample.flow_velocity.x, sample.flow_velocity.z).dot(stream.AXIS)
				observations += 1
	var flow: Vector3 = Vector3(stream.AXIS.x, 0, stream.AXIS.y) * currents / maxi(1, observations)
	var direction := flow.normalized()
	var floating := preload("res://scripts/environment/crest_floating.gd")
	var factors: Dictionary = preview.floating_box._Drag
	var upstream := floating.drag(Basis.IDENTITY, -direction - flow, factors).dot(direction)
	var downstream := floating.drag(Basis.IDENTITY, direction - flow, factors).dot(-direction)
	print("REACH count=", observations, " current=", flow, " effort=", upstream, "/", downstream)
	preview.set_calm_water(true)
	island.course.player_state.spawn("water", Vector3(4, sea.contacts.level - 0.215, -7))
	var slime: SoftBody3D = sea.contacts.target
	var headings := PackedVector3Array()
	var foam := 0.0
	var wake := 0.0
	for frame in 240:
		await physics_frame
		if frame == 30:
			Input.action_press("move_right")
		if frame == 75:
			Input.action_release("move_right")
			Input.action_press("move_forward")
		if frame == 120:
			Input.action_release("move_forward")
		if frame in [74, 119, 239]:
			var motion: Vector3 = slime.body_velocity()
			headings.append(Vector3(motion.x, 0, motion.z))
		for source in slime.water_skin.sources:
			var sample: Dictionary = preview._samples.get(source.query_id, {})
			if not sample.is_empty():
				foam = maxf(foam, sample.FoamLod.x)
				wake = maxf(wake, absf(sample.DynamicWavesLod.x))
	print("STEERING velocities=", headings, " foam=", foam, " wake=", wake, " crowns=", sea.contacts.crossings)
	return observations > 0 and currents > 0 and upstream > downstream and headings[0].length() > 0.0 \
			and headings[1].length() > headings[2].length() and headings[0].dot(headings[1].normalized()) < 0.5 \
			and foam > 0 and wake > 0 and sea.contacts.crossings == 0


func _loads(island: Node, sea: Node) -> bool:
	var level: float = sea.contacts.level
	var player = island.course.player_state
	sea.crest_preview.set_calm_water(true)
	player.spawn("water", Vector3(4, level - 0.1, -7))
	var slime: SoftBody3D = sea.contacts.target
	var dry_mass := slime.total_mass
	var density: float = dry_mass / (slime.buoyancy_density() * slime.volume())
	var heights := PackedFloat32Array()
	var full := 0
	for ratio in [0.0, 0.4, 5.8, 0.0]:
		var volume := 0.05 if ratio > 0 else 0.0
		var load_mass: float = density * ratio * volume
		player.apply_load(load_mass, volume)
		if not is_equal_approx(slime.total_mass, dry_mass + load_mass) or slime._cargo_volume != volume:
			return false
		for frame in (240 if heights.size() == 3 else 180):
			await physics_frame
			if not is_instance_valid(slime) or not slime.body_center().is_finite():
				return false
			var skin = slime.water_skin
			if skin.submerged > 0.0 and skin.area == 0.0:
				if not skin.sources.is_empty() or absf(skin.lift - density * 9.81 * (skin.submerged + volume)) > 0.0001:
					return false
				full += 1
		heights.append(slime.body_center().y - level)
	print("LOADS empty/wood/stone/released=", heights, " full=", full)
	if heights[1] <= heights[2] or heights[3] <= heights[2] or full == 0:
		return false
	var start := Vector3(4, level - 0.55, -7)
	var old_id := slime.get_instance_id()
	player.spawn("stone", start)
	for frame in 60:
		await physics_frame
	var stone: Vector3 = player.body.body_center()
	var before: int = sea.contacts.crossings
	var retired: bool = not sea.crest_preview._samples.has(old_id)
	player.spawn("water", stone)
	for frame in 240:
		await physics_frame
	var end: Vector3 = player.body.body_center()
	print("FORM stone=", stone.y, " water=", end.y, " retired=", retired, " crowns=", sea.contacts.crossings - before)
	return retired and stone.y < start.y and end.y > stone.y and sea.contacts.crossings == before


func _recovery(island: Node, sea: Node) -> bool:
	var level: float = sea.contacts.level
	island.course.player_state.spawn("water", Vector3(4, level - 0.1, -7))
	var slime: SoftBody3D = sea.contacts.target
	var peak := 0.0
	var dive_ticks := 0
	var previous := Vector3.ZERO
	var held := false
	var expired := false
	var recovered := false
	var max_change := 0.0
	for frame in 240:
		await physics_frame
		if frame == 60:
			Input.action_press("crawl")
		if frame == 120:
			Input.action_release("crawl")
		if frame == 150:
			sea.set_process(false)
		if frame == 174:
			sea.set_process(true)
		var center: Vector3 = slime.body_center()
		var support: Vector3 = slime._water_support
		if not center.is_finite() or not support.is_finite():
			return false
		if frame < 60:
			peak = maxf(peak, support.y)
		if frame > 60 and frame < 120 and support.y - slime.water_force.y / slime.total_mass > 0.01:
			dive_ticks += 1
		if frame == 160:
			held = not slime._water_recovering and support.y > 0
		if frame >= 150 and slime._water_recovering:
			expired = true
		if frame >= 174 and expired and not recovered:
			max_change = maxf(max_change, support.distance_to(previous))
			recovered = not slime._water_recovering and support.y > 0
		previous = support
	print("LIVE_RECOVERY peak=", peak, " dive_ticks=", dive_ticks, " held=", held, " expired=", expired,
			" recovered=", recovered, " max_change=", max_change)
	return peak > 0 and dive_ticks > 0 and held and expired and recovered and max_change <= 2.0001


func _calm_entry(island: Node, sea: Node) -> bool:
	var preview = sea.crest_preview
	var level: float = sea.contacts.level
	preview.set_calm_water(true)
	if OS.get_cmdline_user_args().has("--source-weight"):
		# One-variable diagnostic. Leave the island solver and damping unchanged.
		var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/island_water/settings.json"))
		var source_weight: float = preview.wakes[profile.player_interaction]._Weight
		print("SOURCE_WEIGHT ", preview.tuning.interaction._Weight, " -> ", source_weight)
		preview.tuning.interaction._Weight = source_weight
	for i in 10:
		await physics_frame
	island.course.player_state.spawn("water", Vector3(4, level + 0.75, -7))
	var slime: SoftBody3D = sea.contacts.target
	var peak := 0.0
	var late := 0.0
	var lift := 0.0
	var samples := 0
	var low := INF
	var high := -INF
	var raw_peak := 0.0
	var support_peak := 0.0
	var speed_peak := 0.0
	var filtered_speed_peak := 0.0
	var last_tick := -1
	var observations := 0
	var player_width := 0.0
	var max_sources := 0
	var max_drops := 0
	var max_bubbles := 0
	var max_submerged := 0.0
	var max_foam := 0.0
	var first_crown := -1
	for frame in 360:
		await physics_frame
		var spray = sea.contacts.spray
		if first_crown < 0 and not spray._crowns.is_empty():
			first_crown = frame
		max_sources = maxi(max_sources, slime.water_skin.sources.size())
		max_submerged = maxf(max_submerged, slime.water_skin.submerged)
		max_drops = maxi(max_drops, spray.active_count())
		max_bubbles = maxi(max_bubbles, spray._drops.filter(func(drop): return drop.bubble).size())
		if (frame in [45, 330] or (first_crown >= 0 and frame - first_crown in [6, 12])) and OS.get_cmdline_user_args().has("--entry-views"):
			var view := root.get_texture().get_image()
			view.resize(960, 540, Image.INTERPOLATE_LANCZOS)
			if view.save_png("res://.godot/entry-%d.png" % frame) != OK:
				return false
		var center: Vector3 = slime.body_center()
		var point := Vector2(center.x, center.z)
		# Observe the player's existing query without registering or moving a probe.
		var player: Dictionary = preview._samples.get(slime.get_instance_id(), {})
		if not player.is_empty() and player.tick > last_tick:
			last_tick = player.tick
			observations += 1
			player_width = player.width
			raw_peak = maxf(raw_peak, absf(player.DynamicWavesLod.x))
			max_foam = maxf(max_foam, player.FoamLod.x)
			var state: Dictionary = preview._probes[slime.get_instance_id()]
			if state.has("support_velocity"):
				support_peak = maxf(support_peak, absf(player.after_animated.y))
				filtered_speed_peak = maxf(filtered_speed_peak, state.support_velocity.length())
			else:
				support_peak = maxf(support_peak, absf(player.AnimatedWavesLod.y))
			speed_peak = maxf(speed_peak, player.wave_velocity.length())
		var sample: Dictionary = preview.sample_fields(sea.get_parent(), point, 0.2)
		if sample.is_empty():
			continue
		samples += 1
		var height := absf(sample.AnimatedWavesLod.y)
		peak = maxf(peak, height)
		lift = maxf(lift, slime.water_force.y)
		if frame >= 240:
			late = maxf(late, height)
			low = minf(low, center.y)
			high = maxf(high, center.y)
	print("CALM_ENTRY samples=", samples, " peak=", peak, " late=", late, " body_range=", high-low, " lift=", lift)
	print("CALM_PLAYER observations=", observations, " width=", player_width, " raw_peak=", raw_peak,
			" support_peak=", support_peak, " speed_peak=", speed_peak, " support_speed=", filtered_speed_peak)
	print("CONTACT_SKIN volume=", max_submerged, " sources=", max_sources, " crowns=", sea.contacts.crossings,
			" first=", first_crown, " drops=", max_drops, " bubbles=", max_bubbles, " returned=", sea.contacts.returned,
			" foam=", max_foam, " remaining=", sea.contacts.spray.active_count(), " overflow=", preview.dropped)
	if OS.get_cmdline_user_args().has("--skin") and not (max_sources > 1 and max_submerged > 0.0 \
			and sea.contacts.crossings == 1 and max_drops > max_bubbles and max_bubbles > 0 \
			and sea.contacts.returned > 0 and sea.contacts.spray.active_count() == 0 and preview.dropped == 0):
		return false
	if OS.get_cmdline_user_args().has("--contact-entry"):
		return samples >= 350 and peak > 0 and peak <= 0.06 and late < 0.01 and lift > 0 and high-low < 0.01 \
				and observations >= 350 and raw_peak > 0 and support_peak <= 0.0001 and filtered_speed_peak <= 0.0001
	return samples >= 350 and peak <= 0.0001 and lift > 0.0 and high-low < 0.01


## Temporary water-bed fixture only. No authored objects or collision changes.
# A passive marker on a temporary 10% beach. Only query the solver.
func _transport(sea: Node) -> bool:
	var preview = sea.crest_preview
	var surface: ShaderMaterial = sea.get_parent().material_override
	var bed: ImageTexture = surface.get_shader_parameter("bed_height")
	var image := bed.get_image()
	var width: float = surface.get_shader_parameter("water_extent")
	var side := image.get_width()
	for x in side:
		var y := 0.1 * width * ((x + 0.5) / side - 0.5)
		image.fill_rect(Rect2i(x, 0, 1, side), Color(y, 0, 0))
	bed.update(image)
	if not preview.refresh_bed():
		return false
	var marker := Node3D.new()
	root.add_child(marker)
	var start := Vector2(-8.0625, -2.0625)
	var at := start
	var last := -1.0
	var path := 0.0
	var peak := 0.0
	var samples := 0
	for frame in 120:
		await process_frame
		var sample: Dictionary = preview.sample_fields(marker, at, 0.125, 1)
		var bank: Dictionary = preview.sample_fields(marker, Vector2(8, -2), 0.125, 2)
		if sample.is_empty() or bank.is_empty() or sample.time <= last:
			continue
		if bank.shallow_depth != 0.0 or bank.shallow_discharge != Vector2.ZERO:
			return false
		var h: float = sample.shallow_depth
		var q: Vector2 = sample.shallow_discharge
		if h <= 0.0 or not q.is_finite() or not (sample.shallow_weight > 0 and sample.shallow_weight < 1):
			return false
		if last >= 0.0:
			var travel: Vector2 = q / h * (sample.time - last)
			at += travel
			path += travel.length()
		last = sample.time
		peak = maxf(peak, q.length())
		samples += 1
	print("SHALLOW_TRANSPORT samples=", samples, " path_m=", path, " offset_m=", at-start, " peak_m2_s=", peak)
	return samples > 1 and path > 0.0 and at.is_finite()


func _domains(sea: Node, label: String) -> bool:
	var preview = sea.crest_preview
	var surface: ShaderMaterial = sea.get_parent().material_override
	var bed: ImageTexture = surface.get_shader_parameter("bed_height")
	var image := bed.get_image()
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var lake := Vector2(4.0625, -6.9375)
	var gate := Vector2(2.0625, -6.9375)
	var ocean := Vector2(1.5625, -6.9375)
	var passed := true
	var probe := Node3D.new()
	root.add_child(probe)
	image.fill_rect(Rect2i(272, 184, 33, 33), Color(0.3, 0, 0))
	image.fill_rect(Rect2i(273, 185, 31, 31), Color(-1, 0, 0))
	for distance in [5, 16]:
		camera.look_at_from_position(Vector3(4, distance, -4), Vector3(4, 0, -7))
		for phase in 3:
			var opened := phase == 1
			image.set_pixel(272, 200, Color(-1 if opened else 0.3, 0, 0))
			bed.update(image)
			if not preview.refresh_bed():
				return false
			var peak := 0.0
			var outer := 0.0
			var readings := 0
			for frame in 14:
				await process_frame
				var a: Dictionary = preview.sample_fields(probe, lake, 0.15, 1)
				var b: Dictionary = preview.sample_fields(probe, gate, 0.15, 2)
				var c: Dictionary = preview.sample_fields(probe, ocean, 0.15, 3)
				if a.is_empty() or b.is_empty() or c.is_empty():
					continue
				readings += 1
				peak = maxf(peak, absf(a.AnimatedWavesLod.y))
				outer = maxf(outer, absf(c.AnimatedWavesLod.y))
				passed = passed and (a.domain == c.domain) == opened and (b.ClipLod.x < 0.5) == opened
				passed = passed and (b.DepthLod.y > 0) == opened and a.revision == preview.revision
			print("DOMAIN_LIVE distance=", distance, " phase=", phase, " lake=", peak, " ocean=", outer, " samples=", readings)
			passed = passed and readings > 6 and outer > 0.001 and (peak > 0.001 if opened else peak < 0.001)
			if distance == 5 and phase < 2:
				var view := root.get_texture().get_image()
				view.resize(640, 360)
				view.save_png("res://.godot/%s-%d.png" % [label, phase])
	return passed


func _surface(island: Node, sea: Node, label: String) -> bool:
	var level: float = sea.contacts.level
	var directory := "res://screenshots/islet/" + label
	var path := ProjectSettings.globalize_path(directory)
	if DirAccess.dir_exists_absolute(path) or DirAccess.make_dir_recursive_absolute(path) != OK:
		return false
	island.course.player_state.spawn("water", Vector3(4, level, -7))
	var body: SoftBody3D = sea.contacts.target
	var gel := body.get_surface_override_material(0) as ShaderMaterial
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	camera.fov = 42
	var heights := [0.85, 0.16, 0.0, -0.24, 0.85, 8.0, 0.85, 8.0, 24.0, 0.85]
	var samples := 0
	for frame in 12 * (heights.size() + 1):
		await physics_frame
		var center: Vector3 = body.body_center()
		var index := clampi((frame - 12) / 12, 0, heights.size() - 1)
		var y: float = heights[index]
		var at := Vector3(4.0, level + y, -7.0 + (10.0 if y > 2 else 2.3))
		camera.look_at_from_position(at, Vector3(4, level, -7))
		gel.set_shader_parameter("cargo_sphere", Vector4(center.x + 0.15, center.y - 0.1, center.z, 0.12))
		gel.set_shader_parameter("cargo_color", Color("ffc04e"))
		if frame == 84:
			island.set_weather("rainy")
		var sample: Dictionary = sea.crest_preview.sample_fields(island, Vector2(center.x, center.z), 0.2)
		if not sample.is_empty() and sample.AnimatedWavesLod.is_finite():
			samples += 1
		if frame >= 23 and frame % 12 == 11:
			await RenderingServer.frame_post_draw
			var view := root.get_texture().get_image()
			view.resize(960, 540, Image.INTERPOLATE_LANCZOS)
			if view.save_png(directory.path_join("%d.png" % index)) != OK:
				return false
			print("SURFACE ", index, " camera=", y, " scale=", sea.crest_preview.base_scale,
					" body=", center, " weather=", island.weather_preset)
	return samples > 100
