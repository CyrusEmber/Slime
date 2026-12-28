@tool
extends RefCounted

const Brush := preload("brush.gd")
const Trees := preload("trees.gd")
const SCALE := Color("777b79")
const PLATE := Color("262330")
const WING := Color("593f49")
const FIRE := Color("ff7621")
var _templates := {}


func instantiate(id: String, variant := 0) -> Node3D:
	var key := "%s/%d" % [id, variant]
	if not _templates.has(key):
		var model := Node3D.new()
		model.name = id
		match id:
			"rock_lizard": _lizard(model)
			"black_scorpion": _scorpion(model)
			"cave_bat": _bat(model)
			"spark_spirit": _spark(model)
			_:
				model.free()
				model = Trees.new().build(id, variant)
		_templates[key] = model
	return _templates[key].duplicate()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for template in _templates.values():
			template.free()


func _legs(root: Node3D, pairs: int, color: Color) -> void:
	for i in pairs * 2:
		var side := 1 if i % 2 else -1
		var spread := (i / 2.0 - (i % 2) * 0.5) / (pairs - 1) - 0.5
		var pivot := Vector3(0.086 * side, 0.125, spread * 0.31)
		var knee := Vector3(0.107 * side, 0.025, spread * 0.104)
		var foot := Vector3(0.18 * side, -0.11, spread * 0.22)
		var leg := Brush.new()
		leg.stem(Vector3.ZERO, knee, 0.034, 0.028, color)
		leg.stem(knee, foot, 0.028, 0.014, color)
		for j in 3:
			leg.stem(foot, foot + Vector3(0.03 * side, -0.013, j * 0.023), 0.011, 0.003, color, 4)
		leg.finish(root, "Leg%d" % i, pivot, pairs == 4)


func _lizard(root: Node3D) -> void:
	var body := Brush.new()
	body.oval(Vector3(0, 0.126, 0), Vector3(0.124, 0.083, 0.268), SCALE)
	body.oval(Vector3(0, 0.153, 0.251), Vector3(0.118, 0.087, 0.138), SCALE.lightened(0.13))
	for i in 10:
		var p := Vector3(0, 0.18 + 0.024 * sin(i * PI / 10), i * 0.044 - 0.19)
		body.stem(p, p + Vector3(0, 0.055, -0.025), 0.029, 0.005, FIRE, 5)
	for s in [-1, 1]:
		body.oval(Vector3(s * 0.089, 0.19, 0.292), Vector3.ONE * 0.029, PLATE)
		body.oval(Vector3(s * 0.096, 0.201, 0.309), Vector3.ONE * 0.009, Color.WHITE)
	body.finish(root, "Scales")
	var tail := Brush.new()
	var mid := Vector3(0.055, -0.044, -0.185)
	tail.stem(Vector3.ZERO, mid, 0.073, 0.038, SCALE)
	tail.stem(mid, Vector3(0.03, -0.08, -0.39), 0.039, 0.005, SCALE)
	tail.finish(root, "Tail", Vector3(0, 0.119, -0.175))
	var tongue := Brush.new()
	for s in [-1, 1]:
		tongue.stem(Vector3.ZERO, Vector3(s * 0.02, 0.017, 0.12), 0.009, 0.002, Color("c95945"))
	tongue.finish(root, "Tongue", Vector3(0, 0.143, 0.362)).visible = false
	_legs(root, 2, SCALE)


func _scorpion(root: Node3D) -> void:
	var body := Brush.new()
	for i in 6:
		body.oval(Vector3(0, 0.13, i * 0.069 - 0.18), Vector3(0.103 + i * 0.009, 0.087, 0.081), PLATE)
	body.finish(root, "Plates", Vector3.ZERO, true)
	_legs(root, 4, PLATE)
	for s in [-1, 1]:
		var claw := Brush.new()
		var base := Vector3(s * 0.115, 0.016, 0.132)
		claw.stem(Vector3.ZERO, base, 0.041, 0.05, PLATE)
		claw.oval(base, Vector3(0.084, 0.057, 0.101), PLATE)
		for jaw in [-1, 1]:
			claw.stem(base + Vector3(jaw * 0.061, 0, 0.035), base + Vector3(jaw * 0.03, 0, 0.173),
					0.036, 0.004, PLATE)
		claw.finish(root, "Claw%d" % s, Vector3(s * 0.087, 0.13, 0.127), true)
	var tail := Brush.new()
	var a := Vector3.ZERO
	for i in 7:
		var b := a + Vector3(0, sin((i + 1) * 0.5), -cos((i + 1) * 0.5)) * 0.108
		tail.stem(a, b, 0.056 - i * 0.003, 0.04 - i * 0.003, PLATE)
		a = b
	tail.stem(a, a + Vector3(0, -0.106, 0.067), 0.045, 0.003, Color("b1592f"))
	tail.finish(root, "Tail", Vector3(0, 0.142, -0.192), true)


func _bat(root: Node3D) -> void:
	# Local origin is the two ceiling hooks. Body rotates about them on release.
	var body := Brush.new()
	body.oval(Vector3(0, -0.18, 0), Vector3(0.087, 0.14, 0.076), PLATE)
	body.oval(Vector3(0, -0.305, 0.03), Vector3(0.103, 0.085, 0.086), WING)
	for s in [-1, 1]:
		var toe := Vector3(0.05 * s, 0, 0)
		body.stem(toe, toe + Vector3.DOWN * 0.12, 0.012, 0.024, PLATE)
		body.stem(toe, toe + Vector3.FORWARD * 0.042, 0.012, 0.005, PLATE)
		body.oval(Vector3(s * 0.096, -0.376, 0.017), Vector3(0.054, 0.114, 0.036), WING)
		body.oval(Vector3(s * 0.049, -0.329, 0.102), Vector3.ONE * 0.018, Color("e5ad62"))
		var membrane := Brush.new()
		var wrist := Vector3(s * 0.285, -0.161, 0)
		var last := Vector3.ZERO
		membrane.stem(Vector3.ZERO, wrist, 0.021, 0.014, PLATE)
		for i in 5:
			var tip := Vector3(s * (0.12 * i + 0.056), 0.18 - i * i * 0.014, -0.05)
			var arc := last.lerp(tip, 0.5).lerp(wrist, 0.23)
			membrane.face(wrist, last, arc, WING)
			membrane.face(wrist, arc, tip, WING.lightened(0.05))
			membrane.stem(wrist, tip, 0.012, 0.003, PLATE, 4)
			last = tip
		membrane.finish(root, "Wing%d" % s, Vector3(s * 0.063, -0.215, 0))
	body.finish(root, "Body")


func _spark(root: Node3D) -> void:
	var ash := Brush.new()
	ash.oval(Vector3.ZERO, Vector3.ONE * 0.134, PLATE)
	ash.finish(root, "Coal")
	var fire := Brush.new()
	fire.oval(Vector3.ZERO, Vector3(0.158, 0.18, 0.158), Color("ffbd44"))
	for i in 8:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		fire.stem(axis * 0.092, axis * 0.17 + Vector3.UP * (0.21 + 0.07 * (i % 3)), 0.058, 0.003, FIRE)
	fire.finish(root, "Flame", Vector3.ZERO, false, true)
	var trail := Brush.new()
	for i in 8:
		var p := Vector3(0.069 * sin(i * 3.8), 0.083 * cos(i * 4.6), -0.173 - i * 0.048)
		trail.oval(p, Vector3.ONE * (0.029 - 0.0027 * i), FIRE, 5)
	trail.finish(root, "Trail", Vector3.ZERO, false, true)
