extends RefCounted

## A short ribbon peeled off the wet skin. Its launch frame stays in lake
## coordinates when the slime reverses, rolls away or stops spinning.
const COLUMNS := 27
const ROWS := 6
const GRAVITY := 9.81

enum Kind { SWEEP, IMPACT, PEEL }

var kind := Kind.SWEEP
var center: Vector2
var radius: float
var level: float
var normal: Vector2
var carry: Vector2
var swirl: float
var lift: float
var phase: float
var age := 0.0
var sprayed := false


func lifetime() -> float:
	return 2.0 * lift / GRAVITY


func direction(u: float) -> Vector2:
	return normal.rotated(u * (0.72 if kind == Kind.IMPACT else 0.51))


func _finger(u: float) -> float:
	if kind == Kind.PEEL:
		return 0.5 + 0.5 * sin(7.0 * u + phase + 0.48 * sin(4.0 * u + phase))
	return 0.5 + 0.5 * sin(10.0 * u + phase + 0.65 * sin(6.0 * u + phase))


func launch(u: float) -> Vector3:
	return _launch(u, direction(u), _finger(u))


func _launch(u: float, n: Vector2, fingers: float) -> Vector3:
	var outward := (0.48 - 0.11 * smoothstep(0.0, 1.4, absf(swirl)) + 0.08 * fingers) * lift
	var profile := 0.75 + 0.25 * fingers * fingers
	if kind == Kind.IMPACT:
		outward = (0.79 + 0.34 * fingers) * lift
	elif kind == Kind.PEEL:
		outward = (0.26 + 0.10 * fingers) * lift
		profile = 0.81 + 0.19 * fingers
	var drift := carry + Vector2(n.y, -n.x) * swirl + n * outward
	var height := sqrt(maxf(0.0, 1.0 - u * u)) * profile
	return Vector3(drift.x, lift * height, drift.y)


func lip(u: float) -> Vector3:
	return _lip(u, direction(u), _finger(u))


func _lip(u: float, n: Vector2, fingers: float) -> Vector3:
	var origin := center + n * radius
	var v := _launch(u, n, fingers)
	return Vector3(origin.x, level, origin.y) + v * age - Vector3.UP * (0.5 * GRAVITY * age * age)


func strain(u: float) -> float:
	return _strain(_finger(u))


func _strain(fingers: float) -> float:
	if kind != Kind.PEEL:
		return 0.0
	# A thin patch opens first between the fingers. Its rim recoils as
	# the surviving strands drain back down the sheet.
	return smoothstep(0.17, 0.40, age / lifetime()) * (1.0 - fingers)


func append_mesh(
		vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var base := vertices.size()
	var end := base + COLUMNS * ROWS
	vertices.resize(end)
	normals.resize(end)
	colors.resize(end)
	uvs.resize(end)
	var write := indices.size()
	indices.resize(write + 6 * (COLUMNS - 1) * (ROWS - 1))
	var progress := age / lifetime()
	var fade := smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.40, 0.81, progress))
	for i in COLUMNS:
		var u := 2.0 * i / (COLUMNS - 1) - 1.0
		var n := direction(u)
		var fingers := _finger(u)
		var tip := _lip(u, n, fingers)
		var stretch := _strain(fingers)
		# Let the foot slide with the tangential current as the lip spills
		# outward. A stationary root stretches into a flat triangular sail.
		var across := Vector2(n.y, -n.x)
		var root := center + n * radius + (carry * 0.81 + across * swirl * 0.72) * age
		if kind == Kind.IMPACT:
			root += n * (age * lift * 0.52)
		var reach := Vector2(tip.x, tip.z) - root
		var height := maxf(0.0, tip.y - level)
		var split := stretch * smoothstep(0.39, 0.72, progress)
		height *= 1.0 - 0.58 * split
		reach *= 1.0 - 0.34 * split
		var opacity := fade * smoothstep(0.01, 0.105, height) * (1.0 - smoothstep(0.56, 0.97, split))
		for row in ROWS:
			var k := base + i * ROWS + row
			var rise := float(row) / (ROWS - 1)
			var fold := rise * (1.0 - rise) * sin(8.0 * u + phase + 3.0 * rise)
			var xz := root + reach * rise * rise + n * (height * fold * 0.33)
			vertices[k] = Vector3(xz.x, level + lerpf(-0.022, height, rise), xz.y)
			colors[k] = Color(rise, stretch, fade, opacity)
			uvs[k] = Vector2(1.0, -1.0 - i * 0.008)
			if i > 0 and row > 0:
				indices[write] = k - ROWS - 1
				indices[write + 1] = k - 1
				indices[write + 2] = k
				indices[write + 3] = k - ROWS - 1
				indices[write + 4] = k
				indices[write + 5] = k - ROWS
				write += 6
	for i in COLUMNS:
		for row in ROWS:
			var k := base + i * ROWS + row
			var right := vertices[k + ROWS if i < COLUMNS - 1 else k]
			var left := vertices[k - ROWS if i > 0 else k]
			var top := vertices[k + 1 if row < ROWS - 1 else k]
			var bottom := vertices[k - 1 if row > 0 else k]
			normals[k] = (right - left).cross(top - bottom).normalized()
