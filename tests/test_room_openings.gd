extends "res://tests/batch_case.gd"

const Room := preload("res://scripts/render/room_openings.gd")
const Rig := preload("res://scripts/render/islet_sunset.gd")
var passed := true


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	passed = passed and ok


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1280, 720)
	root.add_child(view)
	var site := Node3D.new()
	view.add_child(site)
	site.position = Vector3(13, 0, -8)
	site.rotation.y = 0.3
	var bounds := AABB(Vector3(-3, -2, -3), Vector3(6, 4, 6))
	var room := Room.new()
	room.passages.append(AABB(Vector3(-0.2, -0.4, -3), Vector3(0.4, 0.8, 0.2)))
	room.passages.append(AABB(Vector3(-0.85, -2, 2.8), Vector3(1.7, 2.3, 0.2)))
	room.attach(site, Transform3D.IDENTITY, bounds)
	var sealed := Room.new()
	sealed.attach(site, Transform3D(Basis.IDENTITY, Vector3.RIGHT * 10), bounds)
	var eye := Camera3D.new()
	site.add_child(eye)
	eye.make_current()
	var rig := Rig.new()
	view.add_child(rig)
	# This fixture drives the isolated rig manually, including the budget stall.
	rig.set_process(false)
	rig.set_physics_process(false)
	var outside := OmniLight3D.new()
	outside.omni_range = 1.0
	outside.position.z = -6
	outside.add_to_group(&"kingdom_shadow_candidates")
	site.add_child(outside)
	_check("rotated", Room.at(view, eye.global_position) == room)
	_check("other_view", Room.at(root, eye.global_position) == null)
	_check("no_window", not sealed.sees_opening(eye))
	rig._update_local_shadows()
	_check("narrow_window", room.sees_opening(eye) and outside.shadow_enabled)
	room.set_open(0, false)
	room.set_open(0, false)
	rig._update_local_shadows()
	_check("closed", room.revision == 1 and not room.sees_opening(eye) and not outside.shadow_enabled
			and outside.is_visible_in_tree() and outside.light_energy > 0)
	rig.visibility.enabled = true
	rig.visibility.update(view, eye)
	var available := ClassDB.class_exists(&"SlimeRoomView")
	_check("certified", room.closed_set(eye).has_volume() and rig.visibility.clipped == available)
	room.set_open(0, true)
	_check("unseal_before_draw", not rig.visibility.clipped and not room.closed_set(eye).has_volume())
	room.set_open(0, false)
	rig.visibility.enabled = true
	rig.visibility.update(view, eye)
	_check("bounded", not room.closed_set(eye).has_point(Vector3(40, 0, 6)))
	outside.omni_range = 5
	rig._update_local_shadows()
	_check("receiver", outside.shadow_enabled)
	eye.rotation.y = PI
	_check("door_after_turn", room.sees_opening(eye))
	rig.visibility.update(view, eye)
	_check("turn_full_set", not rig.visibility.clipped)
	eye.rotation.y = 0
	eye.position.z = -2.99
	room.set_open(0, true)
	_check("near_clip", room.sees_opening(eye))
	eye.position.z = -3.1
	_check("outside", Room.at(view, eye.global_position) == null)
	var budget := preload("res://scripts/activity/runtime.gd").new()
	rig.activity = budget
	var local := OmniLight3D.new()
	local.add_to_group(&"room_shadow_candidates")
	local.set_meta(&"pending_depth_cache", true)
	local.position.z = -4
	site.add_child(local)
	await process_frame
	budget.deadline()
	budget._deadline = 0
	rig._update_local_shadows()
	_check("live_first", local.shadow_enabled and local.shadow_caster_mask == 0xffffffff)
	for lag in range(1, budget.MAX_DEFERRAL + 1):
		await process_frame
		budget.deadline()
		budget._deadline = 0
		rig._update_local_shadows()
		if lag < budget.MAX_DEFERRAL:
			_check("uncached_live_%d" % lag, local.shadow_enabled and local.shadow_caster_mask == 0xffffffff
					and local.has_meta(&"pending_depth_cache"))
	_check("cache_bounded", local.shadow_enabled and local.shadow_caster_mask == rig.SCENE_LAYERS
			and not local.has_meta(&"pending_depth_cache") and budget.max_wait == budget.MAX_DEFERRAL
			and budget.snapshot().budget.shadow_cache.forced == 1)
	rig.activity = null
	local.free()
	var skin := MeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = "shader_type spatial; uniform vec3 face_center;"
	skin.material_override = material
	site.add_child(skin)
	rig.track_gel(skin)
	material.set_shader_parameter("face_center", site.global_position)
	rig._update_gel_probe(0.0)
	_check("independent_probe", rig._probe_room == room and not rig._gel_probe.enable_shadows)
	room.set_open(0, false)
	for i in 15:
		rig._update_gel_probe(0.01)
	_check("pending", rig._probe_frames == 15 and rig._probe_revision != room.revision)
	rig._update_gel_probe(0.01)
	_check("refresh", rig._probe_frames == 0 and rig._probe_revision == room.revision)
	for i in 17:
		rig._update_gel_probe(0.01)
	_check("reuse", rig._probe_frames == 17)
	material.set_shader_parameter("face_center", site.to_global(Vector3(0, 0, -2.95)))
	rig._update_gel_probe(0.01)
	material.set_shader_parameter("face_center", site.to_global(Vector3(0, 0, -3.05)))
	for i in 16:
		rig._update_gel_probe(0.01)
	_check("crossing", rig._probe_room == null and rig._probe_frames == 0)
	eye.position = Vector3.RIGHT * 10
	rig.visibility.enabled = true
	rig.visibility.update(view, eye)
	_check("windowless", rig.visibility.clipped == available)
	site.position.z -= 1
	rig.visibility.update(view, eye)
	_check("moving_room", not rig.visibility.clipped)
	site.free()
	_check("released_view", not rig.visibility.clipped)
	_check("unload", Room.at(view, Vector3(13, 0, -8)) == null)
	view.free()
	_case_done(0 if passed else 1)
