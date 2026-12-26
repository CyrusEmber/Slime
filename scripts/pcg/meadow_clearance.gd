extends RefCounted

## One world-space distance field for all meadow tiles, including their shared borders.
const Plan := preload("res://scripts/pcg/valley_plan.gd")
const PITCH := 0.20
const RANGE_M := 1.6
const SIDE := int(Plan.BOUNDS.size.x / PITCH)

var pixels := PackedByteArray()


func _init() -> void:
	pixels.resize(SIDE * SIDE)
	pixels.fill(255)


func image() -> Image:
	return Image.create_from_data(SIDE, SIDE, false, Image.FORMAT_R8, pixels)


## Only modify the GPU copy. Gameplay and flower placement use the stone field.
## Keep a little growth under the branches and taper back to full height.
func meadow_image(shrubs: PackedVector3Array) -> Image:
	# Red stays byte-identical for stone clearance and soil. Green holds the
	# grass reduction only, so both effects use one filtered texture lookup.
	var field := image()
	field.convert(Image.FORMAT_RG8)
	for shrub in shrubs:
		var center := (Vector2(shrub.x, shrub.y) - Plan.BOUNDS.position) / PITCH - Vector2.ONE * 0.5
		var span := (0.83 * shrub.z + 0.24) / PITCH
		var start := Vector2i((center - Vector2.ONE * span).floor()).max(Vector2i.ZERO)
		var end := Vector2i((center + Vector2.ONE * span).ceil()).min(Vector2i.ONE * (SIDE - 1))
		for y in range(start.y, end.y + 1):
			for x in range(start.x, end.x + 1):
				var distance := center.distance_to(Vector2(x, y)) * PITCH
				var edge := smoothstep(0.36 * shrub.z, span * PITCH, distance)
				var sample := field.get_pixel(x, y)
				sample.g = maxf(sample.g, 0.78 * (1.0 - edge))
				field.set_pixel(x, y, sample)
	return field


func clearance(at: Vector2) -> float:
	if not Plan.BOUNDS.has_point(at):
		return 0.0
	var cell := Vector2i((at - Plan.BOUNDS.position) / PITCH)
	return float(pixels[cell.y * SIDE + cell.x]) * RANGE_M / 255.0


## Project the posed mesh rather than its local bounds. A convex footprint also
## protects the small recesses under overhangs and between the rock's flakes.
func stamp(vertices: PackedVector3Array, pose: Transform3D) -> void:
	var points := PackedVector2Array()
	var bounds := Rect2()
	for vertex in vertices:
		var p := pose * vertex
		var at := Vector2(p.x, p.z) - Plan.BOUNDS.position
		bounds = Rect2(at, Vector2.ZERO) if points.is_empty() else bounds.expand(at)
		points.append(at)
	var hull := Geometry2D.convex_hull(points)
	var planes := PackedVector3Array()
	for i in range(1, hull.size()):
		var normal := (hull[i] - hull[i - 1]).orthogonal().normalized()
		planes.append(Vector3(normal.x, normal.y, -normal.dot(hull[i])))
	var area := bounds.grow(RANGE_M).intersection(Rect2(Vector2.ZERO, Plan.BOUNDS.size))
	var start := Vector2i((area.position / PITCH).floor())
	var end := Vector2i((area.end / PITCH).ceil()).min(Vector2i.ONE * SIDE)
	for row in range(start.y, end.y):
		var z := (row + 0.5) * PITCH
		for col in range(start.x, end.x):
			var index := row * SIDE + col
			if pixels[index] == 0:
				continue
			var x := (col + 0.5) * PITCH
			# Maximum outward plane distance is a lower bound at corners.
			var distance := 0.0
			for plane in planes:
				distance = maxf(distance, x * plane.x + z * plane.y + plane.z)
			pixels[index] = mini(pixels[index], int(distance * 255.0 / RANGE_M))
