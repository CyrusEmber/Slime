extends RefCounted
## Analytic headless controls and explicit comparison runs only.
const WATER_ENTRY_DEPTH := 0.065
const WATER_EXIT_DEPTH := 0.025
var _depths := PackedFloat32Array()
var _water_slope := Vector2.ZERO
var _water_lift := 0.0
var _in_water := false
var _body: SoftBody3D


func _init(body: SoftBody3D) -> void:
	_body = body
	_depths.resize(body._areas.size())
	_in_water = body._spawn_bottom < float(body._water.get("level", 0.0)) - WATER_ENTRY_DEPTH


func step(velocity: Vector3, diving: bool, delta: float) -> void:
	var motion := velocity
	if is_instance_valid(_body.water_sampler):
		var center: Vector3 = _body.body_center()
		var radius := pow(3.0 * _body.volume() / (4.0 * PI), 1.0 / 3.0)
		var sample: Dictionary = _body.water_sampler.sample(_body, Vector2(center.x, center.z), radius)
		_water_lift = lerpf(_water_lift, sample.height, 1.0 - exp(-delta * 18.0))
		_water_slope = _water_slope.lerp(sample.slope, 1.0 - exp(-delta * 18.0))
		var flow: Vector2 = _body.water_sampler.current
		motion -= Vector3(flow.x, 0, flow.y)
	else:
		_water_lift = 0.0
		_water_slope = Vector2.ZERO
	_apply_water_forces(motion, diving)
	_check_water_contact(velocity)


func _submerged_fraction(level: float) -> float:
	# Integrate positive depth over each oriented triangle projected onto XZ.
	# The cut at the waterline has zero depth. Normalizing by the whole mesh
	# preserves displaced mass when the pressure solver temporarily compresses it.
	var plane := Vector3(_water_slope.x, -1, _water_slope.y)
	var low := INF
	var high := -INF
	for i in _body._points.size():
		var depth: float = level - _body._center.y + plane.dot(_body._points[i] - _body._center)
		_depths[i] = depth
		low = minf(low, depth)
		high = maxf(high, depth)
	if high <= 0.0 or low >= 0.0:
		return float(low >= 0.0)
	var wet := 0.0
	var whole := 0.0
	for i in range(0, _body._water_faces.size(), 3):
		var a: int = _body._water_faces[i]
		var b: int = _body._water_faces[i + 1]
		var c: int = _body._water_faces[i + 2]
		var area: float = (_body._points[b] - _body._points[a]).cross(_body._points[c] - _body._points[a]).y
		var sum := _depths[a] + _depths[b] + _depths[c]
		whole += area * sum
		var hi := maxf(_depths[a], maxf(_depths[b], _depths[c]))
		if hi <= 0.0:
			continue
		var lo := minf(_depths[a], minf(_depths[b], _depths[c]))
		if lo >= 0.0:
			wet += area * sum
			continue
		var mid := sum - hi - lo
		if mid <= 0.0:
			wet += area * hi * hi * hi / ((hi - lo) * (hi - mid))
		else:
			wet += area * (sum - lo * lo * lo / ((lo - hi) * (lo - mid)))
	return clampf(wet / whole, 0.0, 1.0) if absf(whole) > 0.000001 else 0.0


func _apply_water_forces(vel: Vector3, diving: bool) -> void:
	_body.water_force = Vector3.ZERO
	if _body._water.is_empty() or _body._points.is_empty():
		return
	var level: float = float(_body._water.get("level", 0.0))
	var displaced_volume: float = _body._volume + _body._cargo_volume
	if displaced_volume <= 0.0 or _depths.size() != _body._points.size():
		return
	var radius := pow(3.0 * displaced_volume / (4.0 * PI), 1.0 / 3.0)
	# Courses and analytic water use the original calibrated flat-water model.
	var resolved: bool = is_instance_valid(_body.water_sampler)
	var fraction := _submerged_fraction(level + _water_lift) if resolved else clampf(
			(level - _body._center.y + radius) / (2.0 * radius), 0.0, 1.0)
	if fraction <= 0.0:
		return
	# Spread the net buoyancy evenly over every point.
	# An even spread translates the body without deforming it; per-point
	# hydrostatic forces stretch a soft body to about twice its rest height and
	# the stretch feeds back into the displaced volume.
	# `density` is the slime's density relative to water, so the water density
	# that floats it at that fraction is mass / (density * volume). Solving for
	# the water density leaves _body.total_mass and every impulse tuned against it
	# untouched, which keeps jump, poke and push behaviour identical.
	var ratio: float = _body.buoyancy_density() * _body._volume
	if ratio <= 0.0:
		return
	var water_density: float = (_body.total_mass - _body._cargo_mass) / ratio
	var wet_mass := water_density * displaced_volume * fraction
	var buoyancy: float = _body.GRAVITY * wet_mass * float(_body._water.get("buoyancy_gain", 1.0))
	var damp: float = float(_body._water.get("drag", 1.8)) * wet_mass
	# Additional form drag on the immersed frontal area at swimming speed.
	var lateral := Vector3(vel.x, 0, vel.z)
	var form_drag := Vector3.ZERO
	if resolved:
		form_drag = 0.5 * water_density * PI * radius * radius * fraction * 0.12 * lateral.length() * lateral
	var dive_force: float = (_body.total_mass - _body._cargo_mass) * float(_body._water.dive_accel_mps2) if diving else 0.0
	_body.water_force = Vector3.UP * (buoyancy - dive_force) - vel * damp - form_drag
	var bias: Vector3 = _body.water_force / float(_body._points.size())
	for i in _body._points.size():
		_body.apply_force(i, bias)


func _check_water_contact(velocity: Vector3) -> void:
	if _body._water.is_empty() or _body._points.is_empty():
		return
	var level: float = float(_body._water.get("level", 0.0))
	# A small gap between the two thresholds keeps the deforming skin from retriggering.
	var depth: float = level + _water_lift - _body._lowest_point.y
	var at: Vector2 = Vector2(_body._lowest_point.x, _body._lowest_point.z)
	var in_water: bool = depth > (WATER_EXIT_DEPTH if _in_water else WATER_ENTRY_DEPTH)
	if in_water == _in_water:
		return
	_in_water = in_water
	var crossing_speed := -velocity.y if in_water else velocity.y
	if crossing_speed > 0.8:
		_body.water_surface_crossed.emit(at, velocity)
