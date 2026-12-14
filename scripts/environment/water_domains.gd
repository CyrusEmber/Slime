extends RefCounted
## Fixed world raster. Open boundaries share ocean 1, inland components start at 2.
const DRY := 0
const OCEAN := 1
var side := 0
var extent := 0.0
var bed := PackedVector4Array() # bed Y, GPU shoreline distance, owner, rest offset
var forcing := PackedVector4Array() # current XZ, ambient gain, extinction multiplier
var error := ""
var lakes := 0


func build(image: Image, width: float, level: float, regions: Array = []) -> bool:
	error = ""
	side = image.get_width()
	extent = width
	if side < 2 or side != image.get_height() or width <= 0.0 or not is_finite(level):
		error = "Invalid island water raster"
		return false
	var raw := image.duplicate() as Image
	raw.convert(Image.FORMAT_RF)
	var heights := raw.get_data().to_float32_array()
	var count := heights.size()
	bed.resize(count)
	forcing.clear()
	lakes = 0
	for i in count:
		if not is_finite(heights[i]):
			error = "Invalid terrain height at cell " + str(i)
			return false
		bed[i] = Vector4(heights[i], 0, -1, 0)
	if not regions.is_empty() and not _regions(regions):
		return false
	var queue := PackedInt32Array()
	queue.resize(count)
	for i in count:
		if bed[i].x >= level + bed[i].w:
			bed[i].z = DRY
	for i in count:
		if bed[i].z >= 0:
			continue
		var last := 1
		var first := 0
		var open := false
		queue[0] = i
		bed[i].z = 0
		while first < last:
			var cell := queue[first]
			first += 1
			var x := cell % side
			if x == 0 or x == side - 1 or cell < side or cell >= count - side:
				open = true
			for next in [cell - side, cell + side, cell - 1 if x > 0 else -1, cell + 1 if x < side - 1 else -1]:
				if next >= 0 and next < count and bed[next].z < 0:
					bed[next].z = 0
					queue[last] = next
					last += 1
		if not open:
			lakes += 1
		var owner := OCEAN if open else lakes + 1
		for j in last:
			bed[queue[j]].z = owner
	return true


## Sparse PCG inputs. A shared cell requires explicit fractions summing to one.
func _regions(regions: Array) -> bool:
	forcing.resize(bed.size())
	forcing.fill(Vector4(0, 0, -1, 1))
	var sums := {}
	var names := {}
	for region in regions:
		var current: Vector2 = region.get("current", Vector2.ZERO)
		var values := Vector4(current.x, current.y, region.get("waves", 0.0), region.get("extinction", 1.0))
		var offset: float = region.get("level_offset", 0.0)
		if not values.is_finite() or values.z < 0 or values.w <= 0 or not is_finite(offset):
			error = "Invalid forcing for " + str(region.name)
			return false
		for cell in region.weights:
			var weight: float = region.weights[cell]
			if cell < 0 or cell >= bed.size() or weight <= 0 or weight > 1 or not is_finite(weight):
				error = "Invalid cell weight for " + str(region.name)
				return false
			if not sums.has(cell):
				sums[cell] = 0.0
				names[cell] = []
				forcing[cell] = Vector4.ZERO
			names[cell].append(region.name)
			sums[cell] += weight
			bed[cell].w += weight * offset
			forcing[cell] += weight * values
	for cell in sums:
		if not is_equal_approx(sums[cell], 1.0):
			error = "Unresolved water ownership at %s in %s" % [cell, names[cell]]
			return false
	return true


func coverage() -> Image:
	# Nearest-filtered mask for the final surface and the camera near plane.
	var bytes := PackedByteArray()
	bytes.resize(bed.size())
	for i in bed.size():
		if bed[i].z == DRY:
			continue
		var wind := 1.0 if bed[i].z == OCEAN else 0.0
		if not forcing.is_empty() and forcing[i].z >= 0.0:
			wind = forcing[i].z
		bytes[i] = 128 + roundi(clampf(wind, 0, 1) * 127)
	return Image.create_from_data(side, side, false, Image.FORMAT_R8, bytes)


func cell_at(at: Vector2) -> int:
	var uv := at / extent + Vector2.ONE * 0.5
	if uv.x < 0 or uv.y < 0 or uv.x >= 1 or uv.y >= 1:
		return -1
	return floori(uv.y * side) * side + floori(uv.x * side)


func owner_at(at: Vector2) -> int:
	var cell := cell_at(at)
	return int(bed[cell].z) if cell >= 0 else OCEAN


func connected(a: Vector2, b: Vector2) -> bool:
	var owner := owner_at(a)
	if owner != owner_at(b):
		return false
	var steps := ceili(a.distance_to(b) * 2.0 * side / extent)
	for i in range(1, steps):
		if owner_at(a.lerp(b, float(i) / steps)) != owner:
			return false
	return true
