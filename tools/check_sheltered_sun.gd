extends SceneTree
## Two simultaneous cameras in one world. Only the main camera enters shelter.

const Rig := preload("res://scripts/render/islet_sunset.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _draws(view: Viewport) -> int:
	return RenderingServer.viewport_get_render_info(
		view.get_viewport_rid(),
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	)


func _run() -> void:
	var rig := Rig.new()
	root.add_child(rig)
	rig.set_process(false)
	rig._environment = Environment.new()
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees.x = -60
	sun.shadow_enabled = true
	sun.shadow_caster_mask = Rig.SCENE_LAYERS
	rig._sun = sun
	rig.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(12, 0.2, 12)
	floor_mesh.mesh = box
	root.add_child(floor_mesh)
	var other := SubViewport.new()
	other.size = root.size
	other.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(other)
	var camera := Camera3D.new()
	var outside := Camera3D.new()
	root.add_child(camera)
	other.add_child(outside)
	camera.cull_mask &= ~2
	camera.position = Vector3(0, 3, 4)
	camera.look_at(Vector3.ZERO)
	outside.transform = camera.transform
	var room := Node3D.new()
	room.transform = camera.transform
	room.set_meta(&"bounds", AABB(-Vector3.ONE, Vector3.ONE * 2))
	root.add_child(room)
	room.add_to_group(&"sun_shelters")
	var normal := camera.cull_mask
	var reference: Image
	var shaded := 0.0
	for i in 6:
		room.visible = i != 0
		var offset := 0.75 if i == 2 else (2.0 if i == 3 else 0.0)
		room.position = outside.position + Vector3.RIGHT * offset
		if i == 5:
			room.free()
		rig._update_shelter()
		for tick in 5:
			await RenderingServer.frame_post_draw
		var inside := i == 1 or i == 4
		var main := root.get_texture().get_image()
		var second := other.get_texture().get_image()
		var key := str(i)
		print("Sun views ", key, " ", _draws(root), " ", _draws(other))
		_check(camera.cull_mask == normal, "geometry layers " + key)
		_check((_draws(root) == 0) == inside and _draws(other) > 0, "cascade isolation " + key)
		if i == 0:
			reference = second
		_check(second.get_data() == reference.get_data(), "other lighting changed " + key)
		var delta := main.get_pixelv(root.size / 2).r - reference.get_pixelv(root.size / 2).r
		if i == 1:
			shaded = delta
		if i == 2:
			_check(delta > shaded + 0.01 and delta < -0.01, "partial exposure")
		else:
			_check(delta < -0.1 if inside else absf(delta) < 0.01, "direct sun " + key)
	_check(camera.cull_mask == normal, "restore initial mask")
	quit(1 if failed else 0)
