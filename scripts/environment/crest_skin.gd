extends RefCounted
## Island soft contact. Geometry is measured in world metres.
const SECTORS := 8
const FIRST_PROBE := 2000
const EPS := 0.000001

var submerged := 0.0
var volume := 0.0
var centroid := Vector3.ZERO
var area := 0.0
var footprint := Vector2.ZERO
var sectors: Array[Dictionary] = []
var lift := 0.0
var drag := Vector3.ZERO
var displacement := 0.0
var sources := []
var _history := false
var _depths := PackedFloat32Array()
var _weights := PackedFloat32Array()
var _resistance := PackedVector3Array()
var _segments: Array[Dictionary] = []


func reset() -> void:
	_history = false
	sources.clear()
	sectors.clear()
	submerged = 0.0
	volume = 0.0
	area = 0.0
	displacement = 0.0
	lift = 0.0
	drag = Vector3.ZERO


## Use a point on the clipping plane as tetrahedron apex. The missing cap
## contributes zero volume and zero first moment, including on a tilted plane.
func measure(points: PackedVector3Array, faces: PackedInt32Array, center: Vector3,
		height: float, slope: Vector2, count := SECTORS) -> void:
	_segments.clear()
	sectors.clear()
	submerged = 0.0
	volume = 0.0
	centroid = center
	area = 0.0
	footprint = Vector2(center.x, center.z)
	_depths.resize(points.size())
	var plane := Vector3(slope.x, -1, slope.y)
	var apex := Vector3(center.x, height, center.z)
	var deepest := -INF
	var shallowest := INF
	for i in points.size():
		var depth := plane.dot(points[i] - apex)
		_depths[i] = depth
		deepest = maxf(deepest, depth)
		shallowest = minf(shallowest, depth)
	if deepest <= 0.0:
		return
	if shallowest >= 0.0:
		apex = center
	var volume6 := 0.0
	var moment := Vector3.ZERO
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var wet := int(_depths[a] > 0) + int(_depths[b] > 0) + int(_depths[c] > 0)
		var va := points[a] - apex
		var vb := points[b] - apex
		var vc := points[c] - apex
		var whole := va.dot(vb.cross(vc))
		volume += whole
		if wet == 0:
			continue
		if wet != 1:
			volume6 += whole
			moment += whole * (va + vb + vc)
		if wet == 3:
			continue
		# Rotate the odd vertex to the front without changing winding.
		var single := wet == 1
		if (_depths[b] > 0) == single:
			var temp := a
			a = b
			b = c
			c = temp
		elif (_depths[c] > 0) == single:
			var temp := c
			c = b
			b = a
			a = temp
		var u := _depths[a] / (_depths[a] - _depths[b])
		var v := _depths[a] / (_depths[a] - _depths[c])
		var start := points[a].lerp(points[b], u)
		var end := points[a].lerp(points[c], v)
		var piece := (points[a] - apex).dot((start - apex).cross(end - apex))
		if not single:
			piece = -piece
		volume6 += piece
		moment += piece * (points[a] + start + end - 3.0 * apex)
		var line := Vector2(start.x - end.x, start.z - end.z).length()
		if line > EPS:
			_segments.append({"at": (start + end) * 0.5, "length": line,
					"indices": Vector3i(a, b, c), "uv": Vector2(u, v) * 0.5})
			var cross := Vector2(start.x - center.x, start.z - center.z).cross(
					Vector2(end.x - center.x, end.z - center.z))
			area += cross if single else -cross
	volume = absf(volume) / 6.0
	submerged = absf(volume6) / 6.0
	if absf(volume6) > EPS:
		centroid = apex + moment / (4.0 * volume6)
	area = absf(area) * 0.5
	if area <= EPS:
		return
	var length := 0.0
	var mean := Vector3.ZERO
	for segment in _segments:
		mean += segment.at * segment.length
		length += segment.length
	mean /= length
	footprint = Vector2(mean.x, mean.z)
	for i in count:
		sectors.append({"position": Vector3.ZERO, "velocity": Vector3.ZERO, "share": 0.0})
	for segment in _segments:
		var offset: Vector3 = segment.at - mean
		var index := posmod(roundi(atan2(offset.z, offset.x) * count / TAU), count)
		segment.index = index
		var sector := sectors[index]
		sector.position += segment.at * segment.length
		sector.share += segment.length
	for sector in sectors:
		if sector.share > 0.0:
			sector.position /= sector.share
			sector.share /= length


## Least-squares vertical force distribution. Correct the uniform load by
## its two first moments, without the unstable inward skin pressure term.
func lift_weights(points: PackedVector3Array, center: Vector3) -> PackedFloat32Array:
	var xx := 0.0
	var xz := 0.0
	var zz := 0.0
	for point in points:
		var r := point - center
		xx += r.x * r.x
		xz += r.x * r.z
		zz += r.z * r.z
	var arm := centroid - center
	var det := xx * zz - xz * xz
	var bias := Vector3.ZERO
	if det > EPS * EPS:
		bias = Vector3(zz * arm.x - xz * arm.z, 0, xx * arm.z - xz * arm.x) / det
	_weights.resize(points.size())
	for i in points.size():
		_weights[i] = 1.0 / points.size() + bias.dot(points[i] - center)
	return _weights


func _support_slope(preview: RefCounted, body: SoftBody3D, water: Dictionary) -> Vector2:
	# Fit the incident surface through the main sample and the last waterline.
	var xx := 0.0
	var xz := 0.0
	var zz := 0.0
	var rhs := Vector2.ZERO
	for i in sectors.size():
		var sector := sectors[i]
		if sector.share <= 0:
			continue
		var key := Vector2i(body.get_instance_id() & 0x7fffffff, FIRST_PROBE + i)
		var sample: Dictionary = preview._samples.get(key, {})
		if sample.get("tick") != water.tick or sample.domain != water.domain or sample.ClipLod.x >= 0.5 \
				or sample.DepthLod.x + sample.AnimatedWavesLod.y <= 0.0:
			continue
		var offset: Vector2 = sample.position - water.position
		xx += offset.x * offset.x * sector.share
		xz += offset.x * offset.y * sector.share
		zz += offset.y * offset.y * sector.share
		rhs += offset * (sample.after_animated.y - water.support_height) * sector.share
	var det := xx * zz - xz * xz
	if det <= EPS:
		return Vector2.ZERO
	return Vector2(zz * rhs.x - xz * rhs.y, xx * rhs.y - xz * rhs.x) / det


func solve(body: SoftBody3D, water: Dictionary, level: float, delta: float, reset_history: bool) -> Vector3:
	var points: PackedVector3Array = body.body_surface_points()
	var previous: PackedVector3Array = body.body_surface_points(true)
	var center: Vector3 = body.body_center()
	var preview = body.water_sampler.crest_preview
	if reset_history or previous.size() != points.size():
		reset()
	if not water.valid and not water.get("estimate", false):
		reset()
		return Vector3.ZERO
	var old_volume := submerged
	var old_area := area
	var slope: Vector2 = _support_slope(preview, body, water) if water.has("support_height") else water.slope
	measure(points, body._water_faces, center, level + water.get("support_height", water.height), slope)
	var continuous: bool = _history and water.valid
	_history = water.valid
	displacement = submerged - old_volume if continuous else 0.0
	sources.clear()
	lift = 0.0
	drag = Vector3.ZERO
	if submerged <= EPS:
		return Vector3.ZERO
	var rest: float = body.volume()
	var density: float = (body.total_mass - body._cargo_mass) / (body.buoyancy_density() * rest)
	# Inventory changes mass but does not resize the solver mesh.
	var effective := submerged + float(body._cargo_volume) * clampf(submerged / maxf(EPS, volume), 0, 1)
	lift = density * body.GRAVITY * effective * float(body._water.get("buoyancy_gain", 1.0))
	lift_weights(points, center)
	var velocities := PackedVector3Array()
	velocities.resize(points.size())
	_resistance.resize(points.size())
	var wet_area := 0.0
	var incident: Vector3 = water.get("support_velocity", water.surface_velocity)
	var factors: Dictionary = preview.floating_box._Drag
	for i in points.size():
		velocities[i] = (points[i] - previous[i]) / delta if continuous else body.body_velocity()
		var weight: float = body._areas[i] * smoothstep(0.0, body.WATER_EXIT_DEPTH, _depths[i])
		wet_area += weight
		_resistance[i] = (incident - velocities[i]) * Vector3(factors.x, factors.y, factors.z) * weight
		drag += _resistance[i]
	var scale := density * effective / maxf(EPS, wet_area)
	drag *= scale
	for i in points.size():
		_resistance[i] *= scale
	if water.valid and area > EPS:
		_emit(preview, body, velocities, old_area, delta, continuous)
	return (Vector3.UP * lift + drag) / body.total_mass


func _emit(preview: RefCounted, body: SoftBody3D, velocities: PackedVector3Array,
		old_area: float, delta: float, continuous: bool) -> void:
	for segment in _segments:
		var indices: Vector3i = segment.indices
		var uv: Vector2 = segment.uv
		var velocity := velocities[indices.x] * (1.0 - uv.x - uv.y) + velocities[indices.y] * uv.x + velocities[indices.z] * uv.y
		sectors[segment.index].velocity += velocity * segment.length
	var perimeter := 0.0
	for segment in _segments:
		perimeter += segment.length
	var mean_y := 0.0
	for sector in sectors:
		if sector.share > 0:
			sector.velocity /= perimeter * sector.share
			mean_y += sector.velocity.y * sector.share
	var swept_speed := -2.0 * displacement / (delta * (area + old_area))
	var radius := sqrt(area / PI) * 0.5
	for i in sectors.size():
		var sector := sectors[i]
		if sector.share <= 0:
			continue
		var pos: Vector3 = sector.position
		var at := Vector2(pos.x, pos.z)
		var sample: Dictionary = preview.sample_fields(body, at, body._rest_diameter * 0.25, FIRST_PROBE + i)
		if not continuous or sample.is_empty():
			continue
		var velocity: Vector3 = sector.velocity
		velocity.y += swept_speed - mean_y
		var source: Dictionary = preview.tuning.interaction.duplicate()
		source._Weight *= sector.share
		source.merge({"query_id": Vector2i(body.get_instance_id() & 0x7fffffff, FIRST_PROBE + i),
				"position": pos, "radius": radius, "velocity": velocity, "player": true})
		sources.append(source)


func apply(body: SoftBody3D, total: Vector3, recovering: bool) -> void:
	var count: int = body.point_count()
	var distributed := not recovering and lift > 0 and _weights.size() == count
	var residual := (total - Vector3.UP * lift - drag) / count if distributed else total / count
	for i in count:
		var force := residual
		if distributed:
			force += Vector3.UP * (lift * _weights[i]) + _resistance[i]
		body.apply_force(i, force)
