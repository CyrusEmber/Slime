extends SceneTree

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not RenderingServer.get_rendering_device():
		quit(1)
		return
	seed(421)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 421
	root.add_child(entry)
	current_scene = entry
	var coast := island.get_node_or_null("SandPoint/IslandOcclusion") as OccluderInstance3D
	if not coast or not coast.is_visible_in_tree():
		push_error("Expected permanent island occlusion")
		quit(1)
		return
	var original := coast.occluder
	coast.visibility_changed.connect(_unexpected_toggle)
	var camera: Camera3D = island.course.camera
	var state: Node = island.course.player_state
	for layer in entry.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	island.set_slime_ssr(true)
	for i in 55:
		await RenderingServer.frame_post_draw
	camera.set_process(false)
	camera.set_physics_process(false)
	state.water_learned = true
	var rig := island.get_node("WeatherRig")
	state.spawn("water",Vector3(22, -0.06, -24))
	for i in 6:
		await RenderingServer.frame_post_draw
	var origin: Vector3 = state.body.body_center()
	var direction: Vector3 = rig.sun_direction()
	for i in 20:
		if i < 8:
			var center: Vector3 = state.body.body_center()
			camera.look_at_from_position(center + Vector3(0, 0.68 + i * 0.17, 2.1 - i * 0.12), center)
		else:
			var eye := origin + Vector3(0, 0.95 - 0.27 * (i - 8), -3)
			camera.look_at_from_position(eye, eye + direction)
		for j in 2:
			await RenderingServer.frame_post_draw
		if i in [9, 13, 19]:
			_check_frame(root.get_texture().get_image(), i)
	# Aim at the apparent sun while its source is still inside the camera.
	var axis := Vector3(direction.x, 0.0, direction.z).normalized()
	var elevation := acos(Vector2(direction.x, direction.z).length() / 1.33)
	var eye := origin + Vector3(0.0, -1.8, -3.0)
	camera.look_at_from_position(eye, eye + axis * cos(elevation) + Vector3.UP * sin(elevation))
	for i in 6:
		await RenderingServer.frame_post_draw
	_check_refracted_sun(root.get_texture().get_image(), root.size / 2)
	# The source clears the bottom edge while its refracted image stays visible.
	var tilt := deg_to_rad(66.0)
	var apparent := eye + axis * cos(elevation) + Vector3.UP * sin(elevation)
	camera.look_at_from_position(eye, eye + axis * cos(tilt) + Vector3.UP * sin(tilt))
	for i in 6:
		await RenderingServer.frame_post_draw
	if camera.unproject_position(eye + direction).y <= root.size.y:
		push_error("Expected the solar source below the viewport")
		failed = true
	_check_refracted_sun(root.get_texture().get_image(), Vector2i(camera.unproject_position(apparent)))
	var sea := island.get_node("Water/Sea")
	var sky: SubViewport = sea._camera._sky_view
	# The opening resonance deliberately invalidates the sky on every flash frame.
	for frame in 90:
		if not sky._last_flash:
			break
		await RenderingServer.frame_post_draw
	var previous: int = sky._last_frame
	var refreshes := 0
	for i in 12:
		await RenderingServer.frame_post_draw
		if sky._last_frame != previous:
			previous = sky._last_frame
			refreshes += 1
	if refreshes < 3 or refreshes >= 12:
		push_error("Unexpected steady sky refresh count: %d" % refreshes)
		failed = true
	camera.global_position = eye + Vector3.UP * 4.0
	for i in 3:
		await RenderingServer.frame_post_draw
	if sky._last_frame >= 0:
		push_error("Underwater rendering still active above the surface")
		failed = true
	camera.global_position = eye
	for i in 3:
		await RenderingServer.frame_post_draw
	if sky._last_frame <= previous:
		push_error("Stale underwater state on re-entry")
		failed = true
	print("SOLAR steady sky refreshes=", refreshes, "/12")
	_check_cache_changes(sky, rig, camera, sea._camera._surface)
	if not is_instance_valid(coast) or coast.occluder != original or not coast.is_visible_in_tree():
		push_error("Water crossings replaced or disabled the island proxy")
		quit(1)
		return
	_check_coast(coast)
	island.set_slime_ssr(false)
	for i in 5:
		await RenderingServer.frame_post_draw
	coast.visibility_changed.disconnect(_unexpected_toggle)
	if root.use_occlusion_culling:
		await _check_bank(island, camera, coast)
	quit(int(failed))


func _unexpected_toggle() -> void:
	push_error("Static coast changed visibility while crossing the waterline")
	failed = true


func _check_bank(island: Node3D, camera: Camera3D, proxy: OccluderInstance3D) -> void:
	# Compare the same frozen view with and without the proxy. The two reference
	# frames bound normal shader animation. Toggle only in this diagnostic.
	paused = true
	var sea := island.get_node("Water/Sea")
	for height in [0.18, 0.30, 0.36, -0.19]:
		var origin := Vector3(-3.216686, island.height_at(-3.216686, 5.9) + height, 5.9)
		camera.look_at_from_position(origin, origin + Vector3(0.006873, -0.094692, 0.995483))
		var controls: Dictionary = sea.crest_preview.tuning.camera.duplicate()
		controls.level = sea.crest_preview.tuning.fields.level
		controls.surface_y = sea.contacts.level + controls.level
		sea.crest_preview.prepare_grid(origin, controls.surface_y)
		sea._position_grid(camera, controls)
		sea._camera.update_view(camera, controls, sea._sun, sea.crest_preview.volume_absorption)
		var shots: Array[Image] = []
		var shadows := []
		for enabled in [false, true, false]:
			proxy.visible = enabled
			for frame in 18:
				await RenderingServer.frame_post_draw
			shots.append(root.get_texture().get_image())
			shadows.append(RenderingServer.viewport_get_render_info(root.get_viewport_rid(),
					RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
		var drift: float = shots[0].compute_image_metrics(shots[2], false).mean
		var difference: float = shots[0].compute_image_metrics(shots[1], false).mean
		print("BANK height=", height, " difference=", difference, " drift=", drift, " shadows=", shadows)
		if difference > drift + 0.10 or shadows[0] != shadows[1] or shadows[1] != shadows[2]:
			push_error("Near-plane clipping or shadow regression at bank height " + str(height))
			failed = true
	proxy.visible = true


func _check_cache_changes(sky: SubViewport, rig: Node, camera: Camera3D, surface: ShaderMaterial) -> void:
	# Same-frame calls isolate invalidation from the frame and animation deadlines.
	var env: Environment = rig._environment
	var follow := Callable(sky, "follow").bind(camera, env, rig._ember, rig._sun, surface)
	sky.suspend()
	follow.call()
	_expect_refresh(sky, follow, false, "unchanged")
	var gain: Vector3 = rig.sky_material.get_shader_parameter("eclipse_gain")
	rig.sky_material.set_shader_parameter("eclipse_gain", gain * 0.5)
	_expect_refresh(sky, follow, true, "eclipse")
	rig.sky_material.set_shader_parameter("eclipse_gain", gain)
	follow.call()
	var fog := env.fog_enabled
	var density := env.fog_density
	env.fog_enabled = true
	follow.call()
	env.fog_density = density + 0.01
	_expect_refresh(sky, follow, true, "fog")
	env.fog_density = density
	env.fog_enabled = fog
	follow.call()
	var shell: ShaderMaterial = rig._ember.shell
	var pulse = shell.get_shader_parameter("pulse")
	shell.set_shader_parameter("pulse", 0.5)
	_expect_refresh(sky, follow, true, "solar pulse")
	shell.set_shader_parameter("pulse", pulse)
	_expect_refresh(sky, follow, true, "pulse recovery")
	_expect_refresh(sky, follow, false, "reuse after recovery")
	sky.render_target_update_mode = SubViewport.UPDATE_ONCE


func _expect_refresh(sky: SubViewport, follow: Callable, expected: bool, label: String) -> void:
	sky.render_target_update_mode = SubViewport.UPDATE_DISABLED
	follow.call()
	if (sky.render_target_update_mode == SubViewport.UPDATE_ONCE) != expected:
		push_error("Unexpected sky refresh for " + label)
		failed = true


func _check_coast(proxy: OccluderInstance3D) -> void:
	var mesh := proxy.occluder as ArrayOccluder3D
	const INSET := preload("res://scripts/pcg/world_occlusion.gd").ISLAND_INSET
	var vertices := mesh.vertices
	var indices := mesh.indices
	var sand := proxy.get_parent() as MeshInstance3D
	# Compare in SurfaceTool order, before the collision triangle mesh is built.
	var faces: PackedVector3Array = sand.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if indices.size() != faces.size() or vertices.size() >= faces.size():
		push_error("Expected a shared vertex buffer covering the entire shoreline")
		failed = true
		return
	for i in indices.size():
		if vertices[indices[i]] != faces[i] + Vector3.DOWN * INSET:
			push_error("Coast proxy differs from the sand at index %d" % i)
			failed = true
			return


func _check_refracted_sun(image: Image, center: Vector2i) -> void:
	var size := image.get_size()
	var radius := int(size.y * 0.16)
	var bright := 0
	var total := 0
	for y in range(-radius, radius, 4):
		for x in range(-radius, radius, 4):
			if x * x + y * y >= radius * radius:
				continue
			total += 1
			if image.get_pixelv(center + Vector2i(x, y)).get_luminance() > 0.7:
				bright += 1
	var fraction := float(bright) / total
	print("SOLAR refracted bright fraction=", fraction)
	if fraction < 0.002:
		push_error("Missing sunlight along the underwater refracted direction")
		failed = true


func _check_frame(image: Image, frame: int) -> void:
	# At this low solar elevation the direct ray is outside the underwater
	# transmission cone. The refracted sky appears in the upper third.
	var size := image.get_size()
	var center := Vector2(size) * 0.5
	var bright := 0
	var ring := 0
	var white := 0
	var sky := 0
	for y in range(0, size.y, 4):
		for x in range(0, size.x, 4):
			var radius := Vector2(x, y).distance_to(center) / size.y
			var color := image.get_pixel(x, y)
			if radius > 0.078 and radius < 0.15:
				ring += 1
				if color.get_luminance() > 0.7:
					bright += 1
			if y < size.y / 3:
				sky += 1
				if minf(color.r, minf(color.g, color.b)) > 0.9:
					white += 1
	var halo := float(bright) / ring
	var washed := float(white) / sky
	print("SOLAR ", frame, " bright ring=", halo, " white sky=", washed)
	var visible := halo > 0.5 if frame == 9 else halo < 0.05
	if not visible or washed > 0.02:
		push_error("Unexpected direct corona or blown sky at frame %d" % frame)
		failed = true
