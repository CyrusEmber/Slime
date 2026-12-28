extends SceneTree

## Run in isolation through capture.py so other views cannot change the memory sample.
signal measured(bytes: int)


func _initialize() -> void:
	_run.call_deferred()


func _sample() -> void:
	var rd := RenderingServer.get_rendering_device()
	call_deferred("emit_signal", &"measured", rd.get_memory_usage(RenderingDevice.MEMORY_TEXTURES))


func _run() -> void:
	if not RenderingServer.get_rendering_device():
		quit(1)
		return
	var previous := 0
	for cycle in 3:
		var view := SubViewport.new()
		view.size = Vector2i(128, 128)
		view.own_world_3d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(view)
		view.add_child(Camera3D.new())
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.position.z = -3
		view.add_child(box)
		view.add_child(ReflectionProbe.new())
		for frame in 24:
			await RenderingServer.frame_post_draw
		RenderingServer.call_on_render_thread(_sample)
		var live: int = await measured
		view.queue_free()
		for frame in 12:
			await RenderingServer.frame_post_draw
		RenderingServer.call_on_render_thread(_sample)
		var released: int = await measured
		print("ATLAS cycle=", cycle, " live=", live, " released=", released)
		# Warm up once. A missing cubemap release retains 3 MiB per world.
		if live <= released + 3 * 1024 * 1024 or (cycle > 0 and released > previous):
			push_error("Reflection atlas did not allocate or release its textures")
			quit(1)
			return
		previous = released
	print("ATLAS_PASS")
	quit()
