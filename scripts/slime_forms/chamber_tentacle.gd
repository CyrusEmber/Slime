extends "res://scripts/slime_forms/chamber_gel.gd"

## The viewport owns the only integrator. All geometry here is in body radii.
const DIVISIONS := 4
const PlayerVolume := preload("res://scripts/slime_forms/player_volume.gd")
const DEFAULT := {"length": 0.56, "diameter": 0.27, "hardness": 1.0,
	"fraction": 0.5, "angle": 0.0, "strength": 0.3}
const LIMITS := {
	"length": Vector3(0.44, 0.68, 0.02), "diameter": Vector3(0.22, 0.32, 0.01),
	"hardness": Vector3(0.6, 1.6, 0.1), "fraction": Vector3(0, 1, 0.05),
	"angle": Vector3(0, 90, 5), "strength": Vector3(0, 0.4, 0.02)}
var dna: Dictionary
var side: int
var cage: SoftBody3D
var space: SubViewport
var rest := PackedVector3Array()
var cells := PackedInt32Array()
var surface: PackedInt32Array
var rim := PackedInt32Array()
var body_count: int
var apex: int
var fiber: Vector3
var cut: float
var activation := 0.0
var patch := Vector3.ZERO
var _hit := Vector3.ZERO
var _rest_center := Vector3.ZERO
var _rings: Array[PackedInt32Array] = []
var _skin := PackedVector3Array()


func _init(center: Vector3, scale_radius: float, design: Dictionary, placement: int) -> void:
	origin = center
	radius = scale_radius
	dna = design.duplicate()
	side = placement


func _cell(a: int, b: int, c: int, d: int) -> void:
	var det := (rest[b] - rest[a]).dot((rest[c] - rest[a]).cross(rest[d] - rest[a]))
	if det < 0:
		cells.append_array([a, c, b, d])
	else:
		cells.append_array([a, b, c, d])


func _grow() -> bool:
	# Gather the exterior triangle fan at the highest material vertex.
	var pole := 0
	for i in rest.size():
		if rest[i].y > rest[pole].y:
			pole = i
	if not _fan(pole, Vector3.RIGHT, Vector3.BACK):
		return false
	var n := rim.size()
	var last := rim
	var center := pole
	var r: float = dna.diameter * 0.5
	var top: float = 1 + dna.length
	fiber = Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(dna.angle))
	cut = (1.0 - 2.0 * dna.fraction) * r
	var layers := mini(6, (100 - n) / (3 * n))
	for layer in layers:
		var t := float(layer) / (layers - 1)
		var y := lerpf(1.045, top - r * 0.68, t)
		var start := rest.size()
		rest.append(Vector3.UP * y)
		var ring := PackedInt32Array()
		for id in rim:
			var radial := Vector3(rest[id].x, 0, rest[id].z).normalized()
			ring.append(rest.size())
			rest.append(rest[start] + radial * lerpf(r, 0.84 * r, t))
		_join(center, last, start, ring)
		_rings.append(ring)
		center = start
		last = ring
	apex = rest.size()
	rest.append(Vector3.UP * top)
	for j in n:
		_cell(apex, center, last[j], last[(j + 1) % n])
	return true


func _fan(pole: int, u: Vector3, v: Vector3) -> bool:
	var edges := {}
	for i in range(0, cells.size(), 4):
		if cells[i] != pole and cells[i+1] != pole and cells[i+2] != pole and cells[i+3] != pole:
			continue
		for a in range(i, i + 4):
			for b in range(a + 1, i + 4):
				if cells[a] == pole or cells[b] == pole:
					continue
				var edge := Vector2i(mini(cells[a], cells[b]), maxi(cells[a], cells[b]))
				edges[edge] = edges.get(edge, 0) + 1
	var around := {}
	for edge: Vector2i in edges:
		if edges[edge] == 1:
			for id in [edge.x, edge.y]:
				around[id] = atan2(rest[id].dot(v), rest[id].dot(u))
	var ids := around.keys()
	ids.sort_custom(func(a, b): return around[a] < around[b])
	rim = PackedInt32Array(ids)
	var n := rim.size()
	if n < 4 or n > 6:
		return false
	for j in n:
		var a := rim[j]
		var b := rim[(j + 1) % n]
		if edges.get(Vector2i(mini(a, b), maxi(a, b))) != 1:
			return false
	return true


func _join(center: int, last: PackedInt32Array, start: int, ring: PackedInt32Array) -> void:
	var n := ring.size()
	for j in n:
		var k := (j + 1) % n
		_cell(center, last[j], last[k], ring[k])
		_cell(center, last[j], ring[j], ring[k])
		_cell(center, start, ring[j], ring[k])


func has_organ() -> bool:
	return not dna.is_empty()


func build(parent: Node) -> bool:
	if not dna.is_empty():
		for key in LIMITS:
			var limit: Vector3 = LIMITS[key]
			if typeof(dna.get(key)) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(dna[key]) \
					or dna[key] < snappedf(limit.x, 0.001) or dna[key] > snappedf(limit.y, 0.001):
				return false
	var body := PlayerVolume.new(1.0, true)
	rest = body.points
	cells = body.cells
	body_count = rest.size()
	fiber = Vector3.UP
	if has_organ() and not _grow():
		return false
	cage = ClassDB.instantiate(&"SlimeCage3D")
	if not cage.has_method("set_chamber") or not cage.set_tetrahedra(rest, cells):
		cage.free()
		return false
	cage.set_drive(Vector3.RIGHT * side, 1.0, 1.0)
	cage.set_chamber(Vector3.ZERO, Vector3.ZERO, fiber, cut, 0.0)
	cage.simulation_precision = 5
	cage.linear_stiffness = 0.5 * float(dna.get("hardness", 1.0))
	cage.total_mass = 6.0
	cage.collision_layer = 0
	cage.collision_mask = 0
	cage.hide()
	space = SubViewport.new()
	space.world_3d = World3D.new()
	space.render_target_update_mode = SubViewport.UPDATE_DISABLED
	parent.add_child(space)
	PhysicsServer3D.area_set_param(space.world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	space.add_child(cage)
	PhysicsServer3D.soft_body_set_state(cage.get_physics_rid(), PhysicsServer3D.BODY_STATE_CAN_SLEEP, false)
	surface = cage.get_metrics().surface
	_triangles = cage.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	for id in surface:
		_rest.append(rest[id])
		_rest_center += rest[id]
	_rest_center /= surface.size()
	if has_organ():
		_bind_skin()
	points = _rest.duplicate()
	_length.resize(points.size())
	_length.fill(1)
	return true


# Only the added skin is subdivided. Keep the native boundary prefix for
# diagnostics and use the exact same refined triangles for ray hits and drawing.
func _bind_skin() -> void:
	var faces := PackedInt32Array()
	for i in range(0, _triangles.size(), 3):
		var a := _triangles[i]
		var b := _triangles[i + 1]
		var c := _triangles[i + 2]
		if maxi(surface[a], maxi(surface[b], surface[c])) < body_count:
			faces.append_array([a, b, c])
	_triangles = faces
	for ring in _rings:
		for i in ring.size():
			ring[i] = surface.find(ring[i])
	var width := rim.size() * DIVISIONS
	var first := surface.size()
	var tip_id := surface.find(apex)
	for j in rim.size():
		var a := surface.find(rim[j])
		var b := surface.find(rim[(j + 1) % rim.size()])
		_triangles.append_array([a, b, first + ((j + 1) * DIVISIONS) % width])
		for k in DIVISIONS:
			var u := j * DIVISIONS + k
			var v := (u + 1) % width
			_triangles.append_array([a, first + v, first + u])
			for layer in _rings.size() + 1:
				var p := first + layer * width + u
				var q := first + layer * width + v
				_triangles.append_array([p, q, q + width, p, q + width, p + width])
			var last := first + (_rings.size() + 1) * width
			_triangles.append_array([last + u, last + v, tip_id])
	# Reuse physical vertices at the original meridians.
	for i in _triangles.size():
		var index := _triangles[i] - first
		if index >= 0 and index < _rings.size() * width and index % DIVISIONS == 0:
			_triangles[i] = _rings[index / width][(index % width) / DIVISIONS]
	_skin.resize((_rings.size() + 2) * width)
	_refine(_rest)
	_rest.append_array(_skin)


func _refine(vertices: PackedVector3Array) -> void:
	var width := rim.size() * DIVISIONS
	var cursor := 0
	var center := Vector3.ZERO
	for ring in _rings:
		center = Vector3.ZERO
		for id in ring:
			center += vertices[id]
		center /= ring.size()
		for j in ring.size():
			var a := vertices[ring[j]] - center
			var b := vertices[ring[(j + 1) % ring.size()]] - center
			for k in DIVISIONS:
				_skin[cursor] = center + a.slerp(b, float(k) / DIVISIONS)
				cursor += 1
	var tip_axis := vertices[surface.find(apex)] - center
	for angle in [PI / 6, PI / 3]:
		for j in width:
			var radial := _skin[(_rings.size() - 1) * width + j] - center
			_skin[cursor] = center + radial * cos(angle) + tip_axis * sin(angle)
			cursor += 1


func press(ray: Vector3, direction: Vector3) -> bool:
	var distance := INF
	for i in range(0, _triangles.size(), 3):
		var a := points[_triangles[i]]
		var b := points[_triangles[i + 1]]
		var c := points[_triangles[i + 2]]
		var p: Variant = Geometry3D.ray_intersects_triangle(ray, direction, a, b, c)
		if p == null or ray.distance_to(p) >= distance:
			continue
		distance = ray.distance_to(p)
		_hit = Geometry3D.get_triangle_barycentric_coords(p, a, b, c)
		_nearest = i
	if not is_finite(distance):
		return false
	patch = _sample(_rest)
	normal = orientation * patch.normalized() if patch.y <= 1 else -direction
	_held = true
	_time = 0
	reach = 0
	return true


func _sample(vertices: PackedVector3Array) -> Vector3:
	var result := Vector3.ZERO
	for j in 3:
		result += vertices[_triangles[_nearest + j]] * _hit[j]
	return result


func tip() -> Vector3:
	return _sample(points) + normal * TIP_RADIUS


func _pressure() -> float:
	return 30.0 if patch.y > 1 else lerpf(2350.0, 340.0, smoothstep(0.3, 0.78, absf(patch.y)))


func step(delta: float) -> void:
	_time += delta
	if normal != Vector3.ZERO:
		var down := _held or _time < REACH_TIME + TAP_TIME
		reach = move_toward(reach, 1.0 if down else 0.0, delta / REACH_TIME)
		if reach == 0:
			normal = Vector3.ZERO
	contact = smoothstep(0.92, 1.0, reach)
	var load := orientation.transposed() * -normal * contact * _pressure()
	var shortening := activation * float(dna.get("strength", 0)) if dna.get("fraction", 0) > 0 else 0.0
	cage.set_chamber(patch, load, fiber, cut, shortening)
	var sample: Array = cage.sample_surface()
	var solved: PackedVector3Array = sample[0]
	var center: Vector3 = sample[1] - _rest_center
	velocity -= (offset * 32.0 + velocity * 5.4 + normal * (4.6 * contact)) * delta
	offset += velocity * delta
	if not _skin.is_empty():
		_refine(solved)
		solved.append_array(_skin)
	for i in points.size():
		var local := solved[i] - center
		_length[i] = local.length()
		points[i] = offset + orientation * local
