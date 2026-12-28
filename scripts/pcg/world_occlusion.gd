extends RefCounted

## Faces are local to their owning tile or building kit. Removed with the owner.
const BLOCK := 16 # Eight metres at the valley's 0.5 m pitch. Aligns with both coarser grids.
const Cache := preload("res://scripts/gen/world_cache.gd")
const ISLAND_REVISION := 1
# Keep the proxy behind the clipped bank even at the 18 cm camera clearance.
# A shallow inset can hide visible objects when the near plane cuts the slope.
const ISLAND_INSET := 0.80
var faces := PackedVector3Array()
var indices := PackedInt32Array()
var hit := false


## The radial island mesh includes low lake banks absent from the valley height grid.
## Keep the original triangle order, sharing positions across the flat-shaded seams.
func prepare_island(source: PackedVector3Array, folder: String) -> void:
	var cache := Cache.new(folder, "island-occlusion", [ISLAND_REVISION, ISLAND_INSET],
			source.to_byte_array() if not folder.is_empty() else PackedByteArray())
	var offset := source.size() * 4
	var data := cache.read(-1, offset + source.size() * 12)
	hit = false
	if data.size() > offset and (data.size() - offset) % 12 == 0:
		indices = data.slice(0, offset).to_int32_array()
		faces = data.slice(offset).to_vector3_array()
		hit = true
		for index in indices:
			if index < 0 or index >= faces.size():
				hit = false
				break
		if hit:
			return
	faces.clear()
	indices.resize(source.size())
	var shared := {}
	for i in source.size():
		var point := source[i]
		if not shared.has(point):
			shared[point] = faces.size()
			faces.append(point + Vector3.DOWN * ISLAND_INSET)
		indices[i] = shared[point]
	if not folder.is_empty():
		cache.store(indices.to_byte_array() + faces.to_byte_array())


func terrain(points: PackedVector3Array, row: int, water: float) -> void:
	# Every leaf aligns with the 2 m ground LOD. A leaf corner is kept below
	# all samples of every incident leaf, including ground edge fans.
	var grid := points.duplicate()
	var leaves := PackedInt32Array()
	for z in range(0, row - 1, BLOCK):
		for x in range(0, row - 1, BLOCK):
			_refine(points, row, z * row + x, BLOCK, water + 2.0, grid, leaves)
	for i in range(0, leaves.size(), 2):
		var a := leaves[i]
		var stride := leaves[i + 1]
		var b := a + stride * row
		if minf(minf(grid[a].y, grid[a + stride].y), minf(grid[b].y, grid[b + stride].y)) > water + 2.0:
			_quad(grid[a], grid[a + stride], grid[b], grid[b + stride])


func _refine(points: PackedVector3Array, row: int, start: int, stride: int, floor_y: float,
		grid: PackedVector3Array, leaves: PackedInt32Array) -> void:
	var low := INF
	var high := -INF
	for z in stride + 1:
		var base := start + z * row
		for x in stride + 1:
			var y := points[base + x].y
			low = minf(low, y)
			high = maxf(high, y)
	if high <= floor_y + 0.1:
		return
	# A second split only pays for steep faces. Gentle slopes stay at 4 m.
	if stride > 4 and high - low > (2.0 if stride == BLOCK else 4.0):
		var half := stride >> 1
		for child: int in [start, start + half, start + half * row, start + half * (row + 1)]:
			_refine(points, row, child, half, floor_y, grid, leaves)
		return
	if low <= floor_y + 0.1:
		return
	leaves.append(start)
	leaves.append(stride)
	for i: int in [start, start + stride, start + stride * row, start + stride * (row + 1)]:
		grid[i].y = minf(grid[i].y, low - 0.1)


## Use the interior plane of each actual wall segment or tilted roof course.
## No bounding boxes over multiple segments, gates, windows or whole lots.
func panel(pose: Transform3D) -> void:
	var size := pose.basis.get_scale().abs()
	var thin := size.min_axis_index()
	var u := pose.basis[(thin + 1) % 3]
	var v := pose.basis[(thin + 2) % 3]
	if minf(u.length(), v.length()) < 0.36 or u.cross(v).length() < 2.0:
		return
	if absf(pose.basis[thin].normalized().y) > 0.995:
		return
	u *= 0.49
	v *= 0.49
	var p := pose.origin
	_quad(p - u - v, p + u - v, p - u + v, p + u + v)


func houses(models: Array) -> void:
	for model in models:
		for family in model.groups:
			if family == model.GLASS:
				continue
			var batch = model.groups[family]
			var triangles: PackedInt32Array = batch.distant
			if triangles.is_empty():
				triangles = batch.far if not batch.far.is_empty() else batch.indices
			var vertices: PackedVector3Array = batch.vertices
			for i in range(0, triangles.size(), 3):
				var a := vertices[triangles[i]]
				var b := vertices[triangles[i+1]]
				var c := vertices[triangles[i+2]]
				var normal := (b - a).cross(c - a)
				if normal.length_squared() < 1.0 or absf(normal.normalized().y) > 0.995:
					continue
				faces.append(model.pose * a)
				faces.append(model.pose * b)
				faces.append(model.pose * c)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	faces.append_array(PackedVector3Array([a, b, c, b, d, c]))


func attach(host: Node3D, label: String) -> void:
	if faces.is_empty():
		return
	var draw_indices := indices
	if draw_indices.is_empty():
		draw_indices = PackedInt32Array(range(faces.size()))
	var mesh := ArrayOccluder3D.new()
	mesh.set_arrays(faces, draw_indices)
	var node := OccluderInstance3D.new()
	node.name = label
	node.occluder = mesh
	host.add_child(node)
