extends RefCounted

## One captured street cell. Forward+ mixes its specular light with SSR by hit confidence.
const Streets := preload("res://scripts/gen/kingdom_surface.gd")
const Lamps := preload("res://scripts/render/kingdom_ray_shadows.gd")
const MIN_FRAMES := 30
var probe: ReflectionProbe
var requests := 0
var _city: Node3D
var _player: Node
var _anchor := Vector2.ZERO
var _light := Vector3.ZERO
var _hour := 0.0
var _frames := 0
var _rt := false


func _init(city: Node3D, player: Node) -> void:
	_city = city
	_player = player


func clear() -> void:
	if is_instance_valid(probe):
		probe.hide()
		probe.queue_free()
	probe = null


func _nearest(point: Vector2) -> Vector2:
	var best := Vector2.INF
	for lane in [Streets.HIGH_STREET, Streets.INN_LANE, Streets.CART_LANE]:
		for anchor: Vector2 in lane:
			if point.distance_squared_to(anchor) < point.distance_squared_to(best):
				best = anchor
	return best


func advance(active: bool, hour: float, light: Vector3) -> void:
	if not active or not is_instance_valid(_city) or not is_instance_valid(_player.body):
		clear()
		return
	var local := _city.to_local(_player.body.body_center())
	var point := Vector2(local.x, local.z)
	var nearest := _nearest(point)
	if absf(local.y) > 4.0 or point.distance_squared_to(nearest) > 16.0:
		clear()
		return
	var rt: bool = _city.ray_shadows.active
	if probe:
		_frames += 1
		# Hysteresis at cell boundaries prevents oscillation while crossing a joint.
		var moved := point.distance_to(_anchor) > 3.0 and point.distance_to(nearest) + 0.75 < point.distance_to(_anchor)
		var relit := absf(hour - _hour) >= 0.5 or _light.distance_to(light) >= 0.18 or _rt != rt
		if _frames < MIN_FRAMES or not (moved or relit):
			return
		if not moved:
			nearest = _anchor
	else:
		probe = ReflectionProbe.new()
		probe.name = "StreetEnvironment"
		probe.reflection_mask = Lamps.PAVING
		probe.cull_mask = 1 | Lamps.RECEIVER
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		probe.enable_shadows = false
		probe.box_projection = true
		probe.size = Vector3(12.0, 8.0, 12.0)
		probe.origin_offset = Vector3.UP * 0.65
		probe.max_distance = 22.0
		probe.blend_distance = 1.5
		_city.add_child(probe)
	_anchor = nearest
	probe.position = Vector3(nearest.x, 0.12, nearest.y)
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_frames = 0
	_hour = hour
	_light = light
	_rt = rt
	requests += 1
