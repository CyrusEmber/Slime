extends RefCounted

## A short ribbon peeled off the wet skin. Its launch frame stays in lake
## coordinates when the slime reverses, rolls away or stops spinning.
const COLUMNS := 27
const ROWS := 6
const GRAVITY := 9.81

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
	return normal.rotated(u * 0.51)


func launch(u: float) -> Vector3:
	var n := direction(u)
	var fingers := 0.5 + 0.5 * sin(10.0 * u + phase + 0.65 * sin(6.0 * u + phase))
	var outward := (0.48 - 0.11 * smoothstep(0.0, 1.4, absf(swirl)) + 0.08 * fingers) * lift
	var drift := carry + Vector2(n.y, -n.x) * swirl + n * outward
	var height := sqrt(maxf(0.0, 1.0 - u * u)) * (0.75 + 0.25 * fingers * fingers)
	return Vector3(drift.x, lift * height, drift.y)


func lip(u: float) -> Vector3:
	var origin := center + direction(u) * radius
	var v := launch(u)
	return Vector3(origin.x, level, origin.y) + v * age - Vector3.UP * (0.5 * GRAVITY * age * age)


func append_mesh(
		vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	var base := vertices.size()
	var fade := smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.40, 0.81, age / lifetime()))
	for i in COLUMNS:
		var u := 2.0 * i / (COLUMNS - 1) - 1.0
		var n := direction(u)
		var tip := lip(u)
		# Let the foot slide with the tangential current as the lip spills
		# outward. A stationary root stretches into a flat triangular sail.
		var across := Vector2(n.y, -n.x)
		var root := center + n * radius + (carry * 0.81 + across * swirl * 0.72) * age
		var reach := Vector2(tip.x, tip.z) - root
		var height := maxf(0.0, tip.y - level)
		for row in ROWS:
			var rise := float(row) / (ROWS - 1)
			var fold := rise * (1.0 - rise) * sin(8.0 * u + phase + 3.0 * rise)
			var xz := root + reach * rise * rise + n * (height * fold * 0.33)
			vertices.append(Vector3(xz.x, level + lerpf(-0.022, height, rise), xz.y))
			colors.append(Color(rise, 0.0, fade, fade * smoothstep(0.01, 0.105, height)))
			uvs.append(Vector2(1.0, -1.0 - i * 0.008))
			if i > 0 and row > 0:
				var k := vertices.size() - 1
				indices.append_array([k - ROWS - 1, k - 1, k, k - ROWS - 1, k, k - ROWS])
	for i in COLUMNS:
		for row in ROWS:
			var k := base + i * ROWS + row
			var right := vertices[k + ROWS if i < COLUMNS - 1 else k]
			var left := vertices[k - ROWS if i > 0 else k]
			var top := vertices[k + 1 if row < ROWS - 1 else k]
			var bottom := vertices[k - 1 if row > 0 else k]
			normals.append((right - left).cross(top - bottom).normalized())
