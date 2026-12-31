extends "res://scripts/slime_forms/chamber_tentacle.gd"

## Two ventral fans on the shared cage. All forces use body radii and seconds.
const PERIOD := 0.94
var free_body := false
var strength := 0.32
var axes := PackedVector3Array()
var mode := ""
var phase := 0.0
var water_level := 1.3
var water_force := Vector3.ZERO
var moment := Vector3.ZERO
var blades: Array[PackedInt32Array] = []
var roots: Array[PackedInt32Array] = []
var tips := PackedInt32Array()
var _supports: Array[Vector4i] = []
var _wet := PackedInt32Array()
var _previous := PackedVector3Array()


func build(parent: Node) -> bool:
	if not ClassDB.class_has_method(&"SlimeCage3D", &"set_paddle_muscles"):
		return false
	return super.build(parent)


func has_organ() -> bool:
	return true


func _pressure() -> float:
	return 110.0 if patch.length() > 1.01 else super._pressure()


func _grow() -> bool:
	for sign_x in [-1.0, 1.0]:
		# A broad root hangs under the belly and sweeps slightly forward. The
		# silhouette tapers continuously toward a thin rounded end.
		var axis := Vector3(sign_x * 0.72, -0.62, 0.30).normalized()
		var pole := 0
		for i in body_count:
			if rest[i].dot(axis) > rest[pole].dot(axis):
				pole = i
		axis = rest[pole].normalized()
		axes.append(axis)
		var width := axis.cross(Vector3.BACK).normalized()
		var normal := axis.cross(width)
		if not _fan(pole, width, normal):
			return false
		roots.append(rim)
		var last := rim
		var center := pole
		var ids := PackedInt32Array()
		var n := rim.size()
		for layer in 3:
			var reach: float = [0.08, 0.28, 0.50][layer]
			var breadth: float = [0.19, 0.18, 0.105][layer]
			var thickness: float = [0.090, 0.062, 0.030][layer]
			var start := rest.size()
			rest.append(rest[pole] + axis * reach)
			var ring := PackedInt32Array()
			for id in rim:
				var p := rest[id] - rest[pole]
				var angle := atan2(p.dot(normal), p.dot(width))
				ring.append(rest.size())
				ids.append(rest.size())
				rest.append(rest[start] + width * (breadth * cos(angle)) + normal * (thickness * sin(angle)))
			_join(center, last, start, ring)
			center = start
			last = ring
		var tip_id := rest.size()
		rest.append(rest[pole] + axis * 0.59)
		for j in n:
			_cell(tip_id, center, last[j], last[(j + 1) % n])
		ids.append(tip_id)
		blades.append(ids)
	return true


func _bind_skin() -> void:
	for k in 2:
		for group in [roots[k], blades[k]]:
			for i in group.size():
				group[i] = surface.find(group[i])
		tips.append(blades[k][-1])
	for i in range(0, _triangles.size(), 3):
		var tri := _triangles.slice(i, i + 3)
		if surface[tri[0]] >= body_count or surface[tri[1]] >= body_count or surface[tri[2]] >= body_count:
			_wet.append_array(tri)
	_previous = _rest.duplicate()
	# Refine only edges touching the paddle. The boundary of the root fan stays welded.
	var splits := {}
	var faces := PackedInt32Array()
	for i in range(0, _triangles.size(), 3):
		var polygon := PackedInt32Array()
		for j in 3:
			var a := _triangles[i + j]
			var b := _triangles[i + (j + 1) % 3]
			polygon.append(a)
			if surface[a] < body_count and surface[b] < body_count:
				continue
			var edge := Vector2i(mini(a, b), maxi(a, b))
			var opposite := _triangles[i + (j + 2) % 3]
			if not splits.has(edge):
				splits[edge] = _supports.size()
				_supports.append(Vector4i(a, b, opposite, opposite))
			else:
				_supports[splits[edge]].w = opposite
			polygon.append(surface.size() + splits[edge])
		if polygon.size() == 3:
			faces.append_array(polygon)
			continue
		if polygon.size() == 5:
			while polygon[0] >= surface.size() or polygon[1] >= surface.size():
				polygon.append(polygon[0])
				polygon.remove_at(0)
			faces.append_array([polygon[0], polygon[1], polygon[2], polygon[2], polygon[3],
					polygon[4], polygon[0], polygon[2], polygon[4]])
		else:
			for j in [0, 2, 4]:
				faces.append_array([polygon[j], polygon[j + 1], polygon[(j + 5) % 6]])
			faces.append_array([polygon[1], polygon[3], polygon[5]])
	_triangles = faces
	_skin.resize(_supports.size())
	_refine(_rest)
	_rest.append_array(_skin)


func _refine(vertices: PackedVector3Array) -> void:
	for i in _supports.size():
		var w := _supports[i]
		_skin[i] = (vertices[w.x] + vertices[w.y]) * 0.55 - (vertices[w.z] + vertices[w.w]) * 0.05


func stroke(command: String) -> void:
	mode = command
	phase = 0


func _signal(k: int) -> Vector3:
	if mode.is_empty() or (mode == "left" and k == 1) or (mode == "right" and k == 0):
		return Vector3.ZERO
	var t := fposmod(phase + (0.5 if mode == "alternate" and k == 1 else 0.0), 1.0)
	# Preload the opposite half, switch sides, then relax to passive rest.
	var exchange := smoothstep(0.42, 0.51, t)
	var preload_effort := smoothstep(0.0, 0.4, t) - exchange
	var effort := exchange - smoothstep(0.52, 1.0, t) - preload_effort
	var region := Vector3.DOWN if mode == "down" else Vector3.FORWARD
	return region.slide(axes[k]).normalized() * (strength * effort)


func _water(local: PackedVector3Array, delta: float) -> void:
	water_force = Vector3.ZERO
	moment = Vector3.ZERO
	for i in range(0, _wet.size(), 3):
		var a := _wet[i]
		var b := _wet[i+1]
		var c := _wet[i+2]
		var center := (local[a] + local[b] + local[c]) / 3
		var wet := smoothstep(-0.06, 0.06, water_level - center.y)
		if wet == 0:
			continue
		var area := (local[b] - local[a]).cross(local[c] - local[a]) * 0.5
		var flow := (center - (_previous[a] + _previous[b] + _previous[c]) / 3) / delta
		var speed := clampf(flow.dot(area.normalized()), -3, 3)
		var force := -area * (wet * 0.7 * speed * absf(speed))
		water_force += force
		moment += center.cross(force)
		for id in [a, b, c]:
			cage.apply_impulse(id, force * (delta / 3))
	_previous = local


func step(delta: float) -> void:
	super.step(delta)
	var local := Transform3D(orientation, offset).inverse() * points
	_water(local, delta)
	cage.set_paddle_muscles(axes[0], axes[1], _signal(0), _signal(1), free_body)
	phase = fposmod(phase + delta / PERIOD, 1.0)
	velocity += orientation * water_force * (delta / cage.total_mass)
