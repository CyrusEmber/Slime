extends RefCounted

## Ground-floor navigation in the generator's local XZ frame. No scene queries.
const Cache := preload("res://scripts/gen/world_cache.gd")
const REVISION := 2
const STEP := 0.20
const CLEARANCE := 0.26
const LIMIT := 16 * 1024 * 1024

var vertices := PackedVector3Array()
var polygons: Array[PackedInt32Array] = []
var routes: Array = []
var hit := false
var _cache: Cache
var _index := {}
var _floor := {}
var _blocked := {}
var _base := 0.0


static func ground(chunks: Array, pad: Rect2, base: float, decks: Array = [], holes: Array = []) -> Dictionary:
	return {"chunks": chunks, "pad": pad, "base": base, "decks": decks, "holes": holes}


func prepare(folder: String, source: Dictionary, starts: PackedVector3Array,
		aisles: PackedVector3Array, beds: Array[Transform3D]) -> void:
	_cache = Cache.new(folder, "resident-nav", [REVISION, STEP, CLEARANCE, source, starts, aisles, beds])
	var bytes := _cache.read(-1, LIMIT)
	if not bytes.is_empty() and _restore(bytes_to_var(bytes), starts, aisles):
		hit = true
		return
	_base = source.base
	# Bound the search to the ground-level work and sleeping district.
	var bounds := Rect2(Vector2(starts[0].x, starts[0].z), Vector2.ZERO)
	for p in starts + aisles:
		if absf(p.y - _base) <= 1.0:
			bounds = bounds.expand(Vector2(p.x, p.z))
	bounds = bounds.grow(4.0)
	_pad(source.pad.intersection(bounds), source.holes)
	for deck: Dictionary in source.decks:
		_deck(deck.pose, deck.size)
	for faces: PackedVector3Array in source.chunks:
		_barriers(faces, bounds)
	_emit(_component(starts[0]))
	_index.clear()
	_floor.clear()
	_blocked.clear()


func store(paths: Array) -> void:
	routes = paths
	_cache.store(var_to_bytes([vertices, polygons, paths]))


func _restore(data: Variant, starts: PackedVector3Array, aisles: PackedVector3Array) -> bool:
	if not data is Array or data.size() != 3 or not data[0] is PackedVector3Array \
			or not data[1] is Array or not data[2] is Array or data[1].is_empty() or data[2].size() != starts.size():
		return false
	for v in data[0]:
		if not v.is_finite():
			return false
	for face in data[1]:
		if not face is PackedInt32Array or face.size() < 3:
			return false
		for i in face:
			if i < 0 or i >= data[0].size():
				return false
	var used := {}
	for i in starts.size():
		var record: Variant = data[2][i]
		if not record is Array or record.size() != 2 or not record[0] is int or not record[1] is PackedVector3Array:
			return false
		var bed: int = record[0]
		var path: PackedVector3Array = record[1]
		if bed < 0 or bed >= aisles.size() or used.has(bed) or path.size() < 2 or path[0] != starts[i] \
				or path[0].distance_to(path[-1]) <= 1.0 or path[-1].distance_to(aisles[bed]) >= 0.68:
			return false
		for v in path:
			if not v.is_finite():
				return false
		used[bed] = true
	vertices = data[0]
	polygons.assign(data[1])
	routes = data[2]
	return true


func mesh() -> NavigationMesh:
	var result := NavigationMesh.new()
	result.cell_size = STEP
	result.set_vertices(vertices)
	for face in polygons:
		result.add_polygon(face)
	return result


func _pad(pad: Rect2, holes: Array) -> void:
	if not pad.has_area():
		return
	var start := Vector2i(((pad.position + Vector2.ONE * CLEARANCE) / STEP).ceil())
	var end := Vector2i(((pad.end - Vector2.ONE * CLEARANCE) / STEP).floor())
	for z in range(start.y, end.y):
		for x in range(start.x, end.x):
			_floor[Vector2i(x, z)] = _base
	for hole: Rect2 in holes:
		_cut(hole.grow(CLEARANCE))


func _deck(pose: Transform3D, size: Vector3) -> void:
	var box := pose * AABB(-size * 0.5, size)
	var inv := pose.affine_inverse()
	var up := pose.basis.y
	var top := pose.origin + up * size.y * 0.5
	for z in range(floori(box.position.z / STEP), ceili(box.end.z / STEP)):
		for x in range(floori(box.position.x / STEP), ceili(box.end.x / STEP)):
			var p := Vector3(x * STEP, 0, z * STEP)
			p.y = up.dot(top - p) / up.y
			var local := inv * p
			if absf(local.x) <= size.x * 0.5 and absf(local.z) <= size.z * 0.5 + STEP:
				_floor[Vector2i(x, z)] = p.y


func _cut(rect: Rect2) -> void:
	var start := Vector2i((rect.position / STEP).round())
	var end := Vector2i((rect.end / STEP).round())
	for z in range(start.y, end.y):
		for x in range(start.x, end.x):
			_blocked[Vector2i(x, z)] = true


## Intersect PCG solid triangles at the same two body heights used for walking.
## Expand the segments horizontally so the route is for the body centre.
func _barriers(faces: PackedVector3Array, bounds: Rect2) -> void:
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var low := minf(a.y, minf(b.y, c.y))
		var high := maxf(a.y, maxf(b.y, c.y))
		if high < _base - 0.6 or low > _base + 1.24 or high == low:
			continue
		var cell := Vector2i(floori(a.x / STEP), floori(a.z / STEP))
		var y: float = _floor.get(cell, _base)
		for h: float in [y + 0.42, y + 1.24]:
			if h < low or h >= high:
				continue
			var p := a
			var q := b
			var r := c
			if (a.y > h) == (b.y > h):
				p = c
				r = a
			elif (a.y > h) == (c.y > h):
				p = b
				q = a
			var u := p.lerp(q, (h - p.y) / (q.y - p.y))
			var v := p.lerp(r, (h - p.y) / (r.y - p.y))
			var from := Vector2(u.x, u.z)
			var to := Vector2(v.x, v.z)
			var box := Rect2(from, to - from).abs().grow(CLEARANCE)
			if not bounds.intersects(box):
				continue
			if is_equal_approx(u.x, v.x) or is_equal_approx(u.z, v.z):
				_cut(box)
				continue
			# Rotated walls and anvil corners need a round clearance envelope.
			var first := Vector2i((box.position / STEP).floor())
			var last := Vector2i((box.end / STEP).ceil())
			for z in range(first.y, last.y):
				for x in range(first.x, last.x):
					var center := Vector2(x + 0.5, z + 0.5) * STEP
					var contact := Geometry2D.get_closest_point_to_segment(center, from, to)
					if center.distance_to(contact) < CLEARANCE:
						_blocked[Vector2i(x, z)] = true


func _vertex(cell: Vector2i) -> int:
	if not _index.has(cell):
		_index[cell] = vertices.size()
		vertices.append(Vector3(cell.x * STEP, _floor.get(cell, _base), cell.y * STEP))
	return _index[cell]


## Only publish the connected floor occupied by this community. In particular
## a closed furnace or a cavity inside a wall must never be a query target.
func _component(start: Vector3) -> Array[Vector2i]:
	var origin := Vector2(start.x, start.z)
	var near := Vector2i((origin / STEP).floor())
	var best := INF
	var queue: Array[Vector2i] = []
	for z in range(near.y - 4, near.y + 5):
		for x in range(near.x - 4, near.x + 5):
			var cell := Vector2i(x, z)
			if _floor.has(cell) and not _blocked.has(cell):
				var distance := origin.distance_squared_to(Vector2(x + 0.5, z + 0.5) * STEP)
				if distance < best:
					best = distance
					queue.assign([cell])
	if queue.is_empty():
		return queue
	var visited := {queue[0]: true}
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + direction
			if visited.has(next) or not _floor.has(next) or _blocked.has(next):
				continue
			if absf(_floor[next] - _floor[cell]) <= 0.26:
				visited[next] = true
				queue.append(next)
	return queue


## Merge adjacent level cells. Carry the neighbouring row's cuts across
## each portal so both polygons share the exact same edge, including at doors.
func _emit(cells: Array[Vector2i]) -> void:
	var rows := {}
	for cell in cells:
		rows.get_or_add(cell.y, []).append(cell.x)
	var runs := {}
	for z: int in rows:
		var row: Array = rows[z]
		row.sort()
		var cuts := PackedInt32Array()
		var end: int = row[0] - 1
		for x: int in row:
			if x != end or x % 8 == 0 or _floor[Vector2i(x, z)] != _base:
				if not cuts.is_empty():
					cuts.append(end)
				cuts.append(x)
			end = x + 1
		cuts.append(end)
		runs[z] = cuts
	for z: int in runs:
		var row: PackedInt32Array = runs[z]
		for i in range(0, row.size(), 2):
			var left := row[i]
			var right := row[i + 1]
			var face := PackedInt32Array([_vertex(Vector2i(left, z)), _vertex(Vector2i(left, z + 1))])
			for x: int in runs.get(z + 1, []):
				if left < x and x < right and face[-1] != _vertex(Vector2i(x, z + 1)):
					face.append(_vertex(Vector2i(x, z + 1)))
			face.append(_vertex(Vector2i(right, z + 1)))
			face.append(_vertex(Vector2i(right, z)))
			var above: PackedInt32Array = runs.get(z - 1, PackedInt32Array())
			for j in range(above.size() - 1, -1, -1):
				if left < above[j] and above[j] < right and face[-1] != _vertex(Vector2i(above[j], z)):
					face.append(_vertex(Vector2i(above[j], z)))
			polygons.append(face)
