@tool
extends RefCounted

const Brush := preload("res://assets/models/biomes/meadow/brush.gd")
const BARK := Color("865039")
const CREAM := Color("eee6cf")
const INK := Color("533b38")

var wood := Brush.new()
var leaves := Brush.new()
var supports: Array[Dictionary] = []
var fruit := Brush.new()
var socket := Vector3.ZERO
var rng := RandomNumberGenerator.new()


func build(species: String, variant: int) -> Dictionary:
	rng.seed = hash([species, variant])
	if species == "silver_birch":
		_birch(variant)
	else:
		_fork(species == "white_oak", variant)
	var crown := leaves.bake()
	var material := crown.surface_get_material(0) as StandardMaterial3D
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.backlight_enabled = true
	material.backlight = Color("82743b")
	return {"wood": wood.bake(), "leaves": crown, "fruit": fruit.bake(),
			"socket": socket, "supports": supports}


func _support(a: Vector3, b: Vector3, r: float, end: float, tint: Color) -> void:
	wood.limb(a, b, r, end, tint)
	if r > 0.085 and tint != CREAM:
		var axis := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
		for i in 11:
			var offset := axis * Vector3.BACK.rotated(Vector3.UP, 2.4 * i)
			var t := fmod(0.37 * i, 0.5)
			var low := a.lerp(b, t) + offset * lerpf(r, end, t) * 0.95
			var high := a.lerp(b, t + 0.48) + offset * lerpf(r, end, t + 0.48)
			wood.ridge(low, high, offset, r * 0.093, tint.darkened(0.07 + t * 0.37))
	# The contact hull uses the same rings and endpoints as the wood.
	var points := PackedVector3Array()
	var frame := Basis(Quaternion(Vector3.UP, a.direction_to(b)))
	for i in 10:
		var radial := frame * Vector3.BACK.rotated(Vector3.UP, i * TAU / 10.0)
		points.append(a + radial * r)
		points.append(b + radial * end)
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	supports.append({"shape": shape, "a": a, "b": b})


func _roots(base: Vector3, radius: float, color: Color) -> void:
	for i in 6:
		var end := Vector3.BACK.rotated(Vector3.UP, TAU * i / 6.0) * radius * rng.randf_range(2.1, 3.0)
		_support(base + Vector3.UP * radius, end + Vector3.DOWN * 0.1,
				radius * 0.67, radius * 0.25, color)


func _tuft(at: Vector3, size: Vector3, color: Color, fine := false) -> void:
	leaves.oval(at, size * 0.78, color.darkened(0.12), Basis.IDENTITY, 9)
	for j in (23 if fine else 16):
		var angle := j * 2.4
		var h := rng.randf_range(-0.63, 0.87)
		var dir := Vector3(cos(angle), h, sin(angle)).normalized()
		var center := at + dir * size * rng.randf_range(0.46, 0.77)
		var shade := color.lightened(maxf(h, 0) * 0.21).darkened(rng.randf_range(0, 0.19))
		var spread := Vector3(0.21, 0.34, 0.21) if fine else Vector3(0.34, 0.37, 0.34)
		leaves.oval(center, size * spread, shade, Basis(Vector3.BACK, h * 0.36), 7)
		for k in 32:
			var out := Vector3.BACK.rotated(Vector3.UP, k * 2.4 + angle)
			out.y = 0.98 - k / 16.0
			var base := center + out * spread * size * 0.69
			var tip := out * (0.16 if fine else 0.23)
			tip.y -= 0.16 if fine else 0.065
			leaves.leaf(base, tip, 0.073 if fine else 0.112,
					shade.lightened(0.06 + 0.12 * absf(sin(k * 0.57))))


func _fork(oak: bool, variant: int) -> void:
	var radius := 0.46 if oak else 0.235
	var lean: Vector3 = Vector3.RIGHT * [-0.17, 0.0, 0.34][variant]
	var elbow := Vector3.UP * (1.53 if oak else 1.15) + lean
	var trunk := BARK.darkened(0.23) if oak else BARK
	if oak:
		# Two flared stems meet above the shelter, leaving a real passage between them.
		for side in [-1, 1]:
			var dominant: bool = side == (1 if variant == 2 else -1)
			var width := 0.46 if dominant else 0.275
			var foot := Vector3((0.57 + width) * side, -0.16, 0.19 * side)
			var knee := Vector3((0.46 + width) * side, 0.81 + 0.11 * side, 0.12 * side) + lean * 0.45
			_support(foot, knee, width * 1.08, width, trunk)
			_support(knee, elbow, width, width * 0.95, trunk)
			wood.oval(knee, Vector3.ONE * width, trunk)
			for i in [-1, 0, 1]:
				var root := Vector3(side * (1.52 - 0.61 * absi(i)), -0.11, i * 1.12)
				_support(knee, root, width * 0.77, 0.074, trunk)
		# A short bole above the buttresses gives the crown a distinct low fork.
		var split := elbow + Vector3.UP * (0.34 + 0.23 * variant) + lean * 0.5
		_support(elbow - Vector3.UP * 0.18, split, 0.49, 0.415, trunk)
		elbow = split
	else:
		_roots(Vector3.ZERO, radius, trunk)
		_support(Vector3.DOWN * 0.19, elbow, radius, radius * 0.76, trunk)
	wood.oval(elbow, Vector3.ONE * radius * 0.83, trunk)
	var branches := 5 + variant
	for i in branches:
		var axis := Vector3.BACK.rotated(Vector3.UP, i * TAU / branches + sin(i * 3.8) * 0.19)
		var fork := elbow + Vector3.UP * (0.56 + (i % 3) * 0.19) + axis * radius * 1.58
		var reach := (1.0 if oak else 0.52) + 0.12 * sin(i * 1.8)
		var end := fork + axis * reach + lean * 0.75
		end.y += (0.96 if oak else 0.54) + 0.43 * (i % 2) - 0.11 * variant
		if variant == 0 and i > 0:
			end.y += 0.49 * axis.x
		if variant == 2:
			end.y += 0.69 * axis.x
		_support(elbow, fork, radius * 0.56, radius * 0.41, trunk)
		_support(fork, end, radius * 0.42, 0.055, trunk)
		wood.oval(fork, Vector3.ONE * radius * 0.42, trunk, Basis.IDENTITY, 8)
		_tuft(end + Vector3.UP * 0.35, Vector3(1.16, 0.96, 1.16) if oak else Vector3(0.75, 0.64, 0.75),
				Color("689542") if oak else Color("76aa4c"))
		if i == 0:
			socket = end + Vector3.DOWN * 0.22
			wood.limb(end, socket, 0.027, 0.016, trunk)
		elif not oak:
			leaves.oval(end - Vector3.UP * 0.15, Vector3.ONE * 0.094, Color("b6c948"))
	var top := elbow + Vector3.UP * (2.34 if oak else 1.75) + lean * 1.4
	top.y += 0.56 if variant == 1 else 0.0
	_support(elbow, top, radius * 0.55, 0.065, trunk)
	_tuft(top, Vector3(1.7, 1.1, 1.7) if oak else Vector3(0.92, 0.64, 0.92), Color("87b34c"))
	if oak:
		fruit.oval(Vector3.DOWN * 0.11, Vector3(0.092, 0.14, 0.092), Color("b97538"))
		fruit.oval(Vector3.DOWN * 0.042, Vector3(0.117, 0.068, 0.117), INK)
	else:
		for side in [-1, 1]:
			fruit.oval(Vector3(0.04 * side, -0.154, 0), Vector3(0.137, 0.166, 0.166), Color("d84229"))
		fruit.oval(Vector3(0.102, 0.018, 0), Vector3(0.123, 0.031, 0.055), Color("86aa42"),
				Basis(Vector3.BACK, 0.38))


func _birch(variant: int) -> void:
	_roots(Vector3.ZERO, 0.22, INK)
	for stem in (2 if variant == 1 else 1):
		var base := Vector3(0.14 * stem, -0.14, 0)
		var bend: Vector3 = Vector3.RIGHT * ([0.14, -0.55, 0.81][variant] + 1.16 * stem)
		var height := 5.8 - 0.42 * variant - stem * 0.7
		for j in 4:
			var tip := Vector3.UP * (height * (j + 1) / 4.0) + bend * pow((j + 1) / 4.0, 1.45)
			var radius := 0.162 - j * 0.029
			_support(base, tip, radius, radius - 0.029, CREAM)
			for k in 9:
				var angle := 2.4 * k
				var t := (k + 0.4) / 9.0
				var n := Vector3.BACK.rotated(Vector3.UP, angle)
				wood.oval(base.lerp(tip, t) + n * (radius - t * 0.029), Vector3(0.082, 0.017, 0.012),
						INK, Basis(Vector3.UP, angle), 6)
			if j > 0:
				var offset := Vector3.BACK.rotated(Vector3.UP, j * 2.4 + stem) * (1.0 - 0.14 * j)
				var end := base.lerp(tip, 0.4) + offset
				_support(base, end, 0.062, 0.02, CREAM)
				_tuft(end, Vector3(0.64, 1.04, 0.64), Color("95b951"), true)
			base = tip
		_tuft(base, Vector3(0.68, 1.13, 0.68), Color("adc958"), true)
	socket = Vector3([0.01, -0.075, 0.083][variant], 0.95, 0.146)
	fruit.oval(Vector3.ZERO, Vector3(0.089, 0.205, 0.025), Color("fff4da"))
	fruit.limb(Vector3(-0.072, 0.14, 0.021), Vector3(0.075, 0.14, 0.021), 0.023, 0.023, CREAM)
