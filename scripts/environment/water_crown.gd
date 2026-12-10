extends RefCounted

## One entry crown. The sheet and launch positions use the same curved lobes.
const LIFETIME := 0.29
const LOBES := 8
const ARC_STEPS := 8
const RISE_STEPS := 5

var center: Vector2
var radius: float
var level: float
var strength: float
var bias: Vector2
var age := 0.0


func _init(at: Vector2, body_radius: float, speed: float, motion: Vector2, y: float) -> void:
	center = at
	radius = body_radius
	level = y
	strength = clampf((speed - 1.35) / 2.5, 0.0, 1.0)
	bias = (motion / maxf(speed, 1.35) * 1.25).limit_length(0.80)


func direction(lobe: int, side: float) -> Vector2:
	var spacing := TAU / float(LOBES)
	var angle := spacing * lobe + 0.085 * sin(lobe * 2.3 + 0.5)
	return Vector2.from_angle(angle + side * spacing * 0.46)


func point(lobe: int, side: float, rise: float) -> Vector3:
	var outward := direction(lobe, side)
	var lead := outward.dot(bias)
	var petal := pow(maxf(0.0, cos(side * PI * 0.5)), 1.45)
	var uneven := 0.85 + 0.15 * sin(lobe * 2.4 + 1.0)
	var spread := smoothstep(0.0, LIFETIME, age)
	var lift := smoothstep(0.016, 0.094, age) * (1.0 - smoothstep(0.112, LIFETIME, age))
	var height := radius * lerpf(0.20, 0.34, strength) * lift * petal * uneven
	var distance := radius * (0.92 + spread * (0.28 + 0.22 * lead))
	distance += radius * pow(rise, 1.8) * (0.20 + spread * 0.22) * (1.0 + 0.68 * lead)
	var xz := center + outward * distance
	var y := level - 0.041 + rise * 0.033
	y += sin(rise * PI * 0.75) * height * (1.0 + 0.43 * lead)
	return Vector3(xz.x, y, xz.y)


func append_mesh(
		vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		indices: PackedInt32Array) -> void:
	var opacity := smoothstep(0.016, 0.062, age) * (1.0 - smoothstep(0.13, LIFETIME, age))
	var columns := ARC_STEPS + 1
	for lobe in LOBES:
		var start := vertices.size()
		for row in RISE_STEPS + 1:
			var rise := float(row) / RISE_STEPS
			for column in columns:
				var side := 2.0 * column / ARC_STEPS - 1.0
				var coverage := (1.0 - smoothstep(0.35, 1.0, absf(side))) * opacity
				var alpha := coverage * lerpf(0.28, 0.82, sin(rise * PI * 0.70))
				vertices.append(point(lobe, side, rise))
				colors.append(Color(1.0, 1.0, 1.0, alpha))
		for row in RISE_STEPS + 1:
			for column in columns:
				var i := start + row * columns + column
				var around := vertices[mini(i + 1, start + row * columns + ARC_STEPS)]
				around -= vertices[maxi(i - 1, start + row * columns)]
				var up_sheet := vertices[start + mini(row + 1, RISE_STEPS) * columns + column]
				up_sheet -= vertices[start + maxi(row - 1, 0) * columns + column]
				normals.append(up_sheet.cross(around).normalized())
				if row < RISE_STEPS and column < ARC_STEPS:
					indices.append_array([i, i + 1, i + columns, i + 1, i + columns + 1, i + columns])
