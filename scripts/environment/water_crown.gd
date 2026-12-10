extends RefCounted

## A continuous splash sheet with an irregular lip that also anchors the droplets.
const LIFETIME := 0.29
const LOBES := 8
const ARC_STEPS := 8
const RISE_STEPS := 5

var center: Vector2
var radius: float
var level: float
var strength: float
var bias: Vector2
var leaving: bool
var age := 0.0


func _init(
		at: Vector2, body_radius: float, speed: float, motion: Vector2,
		y: float, exiting: bool) -> void:
	center = at
	radius = body_radius
	level = y
	strength = clampf((speed - 1.35) / 2.5, 0.0, 1.0)
	bias = (motion / maxf(speed, 1.35) * 1.25).limit_length(0.80)
	leaving = exiting


func direction(lobe: int, side: float) -> Vector2:
	var spacing := TAU / float(LOBES)
	return Vector2.from_angle(spacing * (lobe + side * 0.5))


func point(lobe: int, side: float, rise: float) -> Vector3:
	var outward := direction(lobe, side)
	var lead := outward.dot(bias)
	var petal := pow(0.5 + 0.5 * cos(side * PI), 1.6)
	var uneven := 0.85 + 0.15 * sin(outward.angle() * 3.0 + 1.0)
	var spread := smoothstep(0.0, LIFETIME, age)
	var lift := smoothstep(0.0, 0.078, age) * (1.0 - smoothstep(0.116, LIFETIME, age))
	var height := radius * lerpf(0.27, 0.53, strength) * lift
	height *= lerpf(0.28, uneven, petal) * (1.0 + 0.64 * lead)
	var root := (0.60 if leaving else 1.00) + spread * (0.48 + 0.24 * lead)
	# The departing body tugs the lip in before the sheet falls outward.
	var curl := -0.29 + 0.69 * spread if leaving else 0.27 + 0.30 * spread
	var distance := radius * (root + pow(rise, 1.85) * curl * (1.0 + 0.44 * lead))
	var xz := center + outward * distance
	var y := level - 0.034 + rise * 0.033 + sin(rise * PI * 0.61) * height
	return Vector3(xz.x, y, xz.y)


func append_mesh(
		vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		indices: PackedInt32Array) -> void:
	var opacity := smoothstep(0.002, 0.050, age) * (1.0 - smoothstep(0.13, LIFETIME, age))
	var columns := ARC_STEPS + 1
	for lobe in LOBES:
		var start := vertices.size()
		for row in RISE_STEPS + 1:
			var rise := float(row) / RISE_STEPS
			for column in columns:
				var side := 2.0 * column / ARC_STEPS - 1.0
				var alpha := opacity * smoothstep(0.0, 0.48, rise)
				alpha *= lerpf(0.46, 0.97, smoothstep(0.57, 1.0, rise))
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
