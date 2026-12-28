extends SceneTree
## Isolate one selected luminaire while preserving the other direct lights.
## Use live caster invalidation in a paused world to hold the camera and weather.
const Entry := preload("res://scenes/play_test.tscn")
const Rig := preload("res://scripts/render/islet_sunset.gd")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const ROOM := (1 << 20) - 1
const STOCK := 0xffffffff
const MODES := ["stock", "cached", "direct", "off", "direct", "cached", "stock"]
var _rig: Rig
var _eye: Camera3D
var _skin: MeshInstance3D
var _ok := true
var _trace := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_trace = OS.get_environment("SLIME_ROOM_STATS") == "1"
	if root.size != Vector2i(3840, 2160) or not RenderingServer.get_rendering_device():
		push_error("Requires native 4K")
		quit(1)
		return
	seed(2485)
	var entry := Entry.instantiate()
	var island := entry.get_node("Islet")
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	var player: Node = island.course.player_state
	_rig = island._weather_rig
	island.set_weather("sunset")
	island.weather.set_review_hour(22.0)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	for i in 75:
		await RenderingServer.frame_post_draw
	_eye = island.camera
	_skin = player.body.get_node("GelSkin")
	paused = true
	var lab_eye := _eye.global_transform
	_eye = Camera3D.new()
	root.add_child(_eye)
	_eye.fov = island.camera.fov
	_eye.near = island.camera.near
	_eye.far = island.camera.far
	_eye.cull_mask = island.camera.cull_mask
	_eye.make_current()
	_eye.global_transform = lab_eye
	_rig.set_shadows(Rig.Shadows.LOW)
	await _lights("spawn", &"room_shadow_candidates")
	paused = false
	var city: Node3D = island.course.colony.kingdom
	var at := city.to_global(Vector3(0, 0.85, Surface.WAYPOST.y))
	player.spawn("primitive", at)
	island.camera.arrive(at, at + Vector3.FORWARD * 3)
	_eye.make_current()
	_eye.look_at_from_position(at + Vector3(0, 1.6, 3.5), at)
	_rig.set_shadows(Rig.Shadows.BALANCED)
	for i in 90:
		await RenderingServer.frame_post_draw
	paused = true
	_skin = player.body.get_node("GelSkin")
	_eye.make_current()
	await _lights("gate", &"kingdom_shadow_candidates")
	_eye.free()
	paused = false
	unload_current_scene()
	for i in 6:
		await process_frame
	print("PASS_room_lights=", _ok)
	quit(0 if _ok else 1)


func _lights(place: String, group: StringName) -> void:
	_rig._update_shelter()
	_rig._update_local_shadows()
	var chosen := []
	var lights := get_nodes_in_group(group)
	for lamp in lights:
		if lamp.shadow_enabled:
			chosen.append(lamp)
	var start := Time.get_ticks_usec()
	for i in 1000:
		_rig._update_local_shadows()
	var usec := (Time.get_ticks_usec() - start) / 1000.0
	print("LIGHTS place=", place, " candidates=", lights.size(), " chosen=", chosen.size(),
			" select_us=", usec, " eye=", _eye.global_position)
	if chosen.is_empty() or chosen.size() > _rig._shadow_limit:
		_ok = false
		return
	for node in chosen:
		var lamp := node as OmniLight3D
		var mask := lamp.shadow_caster_mask
		var strength := lamp.light_energy
		var center: Vector3 = _rig.shadow_subject.body_center()
		print("SOURCE ", place, " id=", lamp.get_instance_id(), " at=", lamp.global_position,
				" radius=", lamp.omni_range, " energy=", strength, " player_m=", lamp.global_position.distance_to(center))
		for mode in (["cached"] if _trace else MODES):
			lamp.light_energy = 0.0 if mode == "off" else strength
			lamp.shadow_enabled = mode in ["stock", "cached"]
			lamp.shadow_caster_mask = ROOM if mode == "cached" else STOCK
			await _sample(place, lamp, mode)
		lamp.light_energy = strength
		lamp.shadow_enabled = true
		lamp.shadow_caster_mask = mask


func _sample(place: String, lamp: OmniLight3D, mode: String) -> void:
	var vp := root.get_viewport_rid()
	var gpu := []
	var cpu := []
	var draws := []
	var box := _skin.custom_aabb
	var count := 12 if _trace else 84
	for i in count:
		_skin.custom_aabb = box.grow((i % 2) * 0.001)
		await RenderingServer.frame_post_draw
		if i >= count / 3:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
			draws.append(RenderingServer.viewport_get_render_info(vp,
					RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	_skin.custom_aabb = box
	gpu.sort()
	cpu.sort()
	draws.sort()
	var mid := gpu.size() / 2
	_ok = _ok and gpu[mid] > 0.0
	print("LAMP ", JSON.stringify({"place": place, "id": lamp.get_instance_id(), "mode": mode,
			"gpu_ms": gpu[mid], "cpu_ms": cpu[mid], "shadow_draws": draws[mid],
			"p95_ms": gpu[int(gpu.size() * 0.95)]}))
