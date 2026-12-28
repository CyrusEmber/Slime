@tool
extends Node3D

const Brush := preload("res://assets/models/biomes/snow/brush.gd")
const Gait := preload("res://scripts/environment/quadruped_gait.gd")
const INK := Color("222631")
const WHITE := Color("ebf2f4")
const FROST := Color("b3cfdf")
var gait: Gait
var body := Node3D.new()
var parts := {}
var hip: float
var _ear_lag := 0.0
var _tail_lag := 0.0
var _pose := Transform3D.IDENTITY


func _init(id: String, spec: Dictionary, cache: Dictionary) -> void:
	add_child(body)
	hip = spec.get("hip", 0.0)
	if not cache.has(id):
		cache[id] = _spirit() if hip == 0 else _animal(id)
	var model: Dictionary = cache[id]
	for key in model:
		var part := MeshInstance3D.new()
		part.mesh = model[key].mesh
		part.name = key
		part.position = model[key].at
		parts[key] = part
		if key in Gait.FEET:
			add_child(part)
		elif key.begins_with("ear"):
			parts.head.add_child(part)
		else:
			body.add_child(part)
	if hip > 0:
		var profile := {"pattern": "trot", "toe": hip * 0.09, "ankle": hip * 0.25,
				"front_bend": 0.09, "rear_bend": -0.14}
		if not cache.has(id + "_skin"):
			cache[id + "_skin"] = {}
		gait = Gait.new(parts, profile, cache[id + "_skin"], 1.0, spec.stride)


func _animal(id: String) -> Dictionary:
	var fox := id == "arctic_fox"
	var goat := id == "ibex"
	var coat := Color("b38e6b") if goat else (Color("d8e5ed") if fox else Color("8395aa"))
	var dark := Color("68554a") if goat else (FROST if fox else Color("515e72"))
	var model := {}
	var torso := Brush.new()
	var neck := Vector3(0, 1.56 if goat else 1.39, 0.83) * hip
	var size := hip * (1.27 if fox else 1.0)
	torso.oval(Vector3.UP * hip, Vector3(0.41, 0.48, 0.91) * size, coat)
	torso.oval(Vector3(0, 0.85, 0.13) * hip, Vector3(0.36, 0.36, 0.79) * size, WHITE)
	torso.oval(neck * 0.81, Vector3(0.41, 0.59, 0.38) * size, coat, 0.54)
	if not goat:
		torso.oval(Vector3(0, 1.01, 0.72) * hip, Vector3(0.39, 0.47, 0.34) * size, WHITE)
		for i in 9:
			var dir := Vector3(cos(i * TAU / 9), sin(i * TAU / 9), 0)
			torso.tube(neck + dir * size * 0.24, neck + (dir * 0.53 - Vector3.BACK * 0.58) * size,
					size * 0.19, 0, coat if fox else dark)
	model.torso = {"mesh": torso.bake(), "at": Vector3.ZERO}
	var head := Brush.new()
	var face := Vector3(0, 0.05, 0.23) * size
	head.oval(face, Vector3(0.38, 0.37, 0.39) * size, coat)
	head.oval(face + Vector3(0, -0.13, 0.33) * size, Vector3(0.21, 0.19, 0.32) * size, WHITE, 0.21)
	head.oval(face + Vector3(0, -0.12, 0.61) * size, Vector3(0.133, 0.09, 0.09) * size, INK)
	if goat:
		head.tube(face + Vector3(0, -0.22, 0.31) * size, face + Vector3(0, -0.59, 0.16) * size,
				0.078, 0, dark)
	for side in [-1.0, 1.0]:
		var eye := face + Vector3(side * 0.225, 0.05, 0.29) * size
		head.oval(eye, Vector3(0.06, 0.073, 0.058) * size, INK)
		head.oval(eye + Vector3(side, 1, 1.8) * size * 0.021, Vector3.ONE * size * 0.019, WHITE)
		if goat:
			var prev := face + Vector3(side * 0.17, 0.27, 0.0) * size
			for k in range(1, 10):
				var t := k / 9.0
				var tip := face + Vector3(side * (0.17 + t * 0.23),
						0.27 + 0.55 * sin(t * 2.54), 0.84 * (cos(t * 2.0) - 1.0)) * size
				head.tube(prev, tip, 0.081 * (1.1 - t), 0.075 * (1.0 - t), dark.lightened(0.09 * (k % 2)))
				prev = tip
	model.head = {"mesh": head.bake(), "at": neck}
	for side in [-1.0, 1.0]:
		var ear := Brush.new()
		var tip := Vector3(side * (0.34 if goat else 0.095), 0.26 if fox or goat else 0.44, -0.05) * size
		ear.tube(Vector3.ZERO, tip, 0.15 * size, 0.017, dark)
		ear.tube(Vector3.BACK * size * 0.064, tip * 0.85, 0.11 * size, 0, Color("c7a7a1"))
		model["ear_l" if side < 0 else "ear_r"] = {"mesh": ear.bake(),
				"at": face + Vector3(0.215 * side, 0.22, -0.05) * size}
	var tail := Brush.new()
	var length := 0.38 if goat else (1.55 if fox else 1.18)
	var width := 0.13 if goat else (0.32 if fox else 0.21)
	var end := Vector3(0, -0.28, -length * 0.56) * size
	tail.oval(end, Vector3(width, width, length * 0.63) * size, coat, -0.34)
	tail.oval(end * 1.68, Vector3(width * 0.8, width * 0.8, length * 0.32) * size, WHITE if fox else dark, -0.29)
	model.tail = {"mesh": tail.bake(), "at": Vector3(0, hip * 1.18, -size * 0.67)}
	for key in Gait.FEET:
		var front: bool = key.begins_with("front")
		var leg := Brush.new()
		var knee := Vector3(0, -0.39, 0.09 if front else -0.14) * hip
		var ankle := Vector3.DOWN * hip * 0.84
		leg.oval(knee * 0.51, Vector3(0.158, 0.36, 0.193) * hip, coat)
		leg.tube(knee, ankle, 0.108 * hip, 0.076 * hip, dark)
		leg.oval(ankle + Vector3(0, -0.055, 0.09) * hip, Vector3(0.111, 0.105, 0.17) * hip,
				INK if goat else WHITE)
		model[key] = {"mesh": leg.bake(), "at": Vector3(-0.22 if key.ends_with("l") else 0.22,
				1.0, 0.56 if front else -0.53) * hip}
	return model


func _spirit() -> Dictionary:
	var coat := Brush.new()
	coat.oval(Vector3.ZERO, Vector3.ONE * 0.47, WHITE, 0, 16, 10)
	for i in 33:
		var y := i / 17.0 - 0.94
		var radial := sqrt(1 - y * y)
		var at := Vector3(radial * sin(i * 2.4), y, radial * cos(i * 2.4))
		if at.z < 0.7:
			coat.oval(at * 0.398, Vector3.ONE * 0.116, FROST.lightened(0.46), 0, 7, 4)
	var feet := Brush.new()
	for side in [-1.0, 1.0]:
		var eye := Vector3(0.17 * side, 0.016, 0.43)
		coat.oval(eye, Vector3(0.051, 0.082, 0.044), INK)
		coat.oval(eye + Vector3(-0.012, 0.032, 0.036), Vector3.ONE * 0.015, WHITE)
		feet.oval(Vector3(0.19 * side, -0.42, 0.12), Vector3(0.125, 0.08, 0.17), FROST)
	var model := {"coat": {"mesh": coat.bake(), "at": Vector3.ZERO},
			"feet": {"mesh": feet.bake(), "at": Vector3.ZERO}}
	for i in 7:
		var chunk := Brush.new()
		chunk.oval(Vector3.ZERO, Vector3.ONE * 0.16, WHITE if i % 2 else FROST)
		model["chunk%d" % i] = {"mesh": chunk.bake(), "at": Vector3.ZERO}
	return model


func ball(action: String, time: float, radius: float, angle: float) -> void:
	var split := action in ["break", "regroup"]
	parts.coat.visible = not split
	parts.feet.visible = action in ["idle", "shiver", "hop"]
	body.position.y = radius + (0.23 * sin(time * PI / 0.25) if action == "hop" else 0.0)
	body.rotation.x = angle
	body.rotation.z = 0.07 * sin(time * 55) if action == "shiver" else 0.0
	body.scale = Vector3.ONE * (radius / 0.5)
	for i in 7:
		var chunk: Node3D = parts["chunk%d" % i]
		chunk.visible = split
		if split:
			var spread := minf(1, time * 3) if action == "break" else maxf(0, 1.0 - time * 2)
			chunk.position = Vector3(cos(i * 0.9), -0.32, sin(i * 0.9)) * spread


func pose(delta: float, previous: Vector3, at: Vector3, yaw: float, turn: float,
		ground: Callable, action: String, time: float, lift: float) -> void:
	var pitch := 0.0
	var nod := 0.0
	var twist := 0.0
	var tuck := 0.0
	match action:
		"listen", "test": twist = 0.32 * sin(time * 10)
		"shake": twist = 0.48 * sin(time * 39)
		"dive": pitch = 0.93
		"emerge": pitch = -0.29
		"curl": tuck = 1.0
		"howl": nod = -0.76
		"growl", "stalk": nod = 0.23
		"scent", "scrape": nod = 0.82
		"butt", "spar": nod = 0.91 * sin(time * 8)
		"pounce", "leap": pitch = -0.21
	var tilt := Basis(Vector3.RIGHT, pitch)
	var center := Vector3.UP * hip
	var offset := center - tilt * center + Vector3.UP * (lift - tuck * hip * 0.45)
	var target := Transform3D(tilt, offset)
	_pose = _pose.interpolate_with(target, 1.0 - exp(-20 * delta))
	body.transform = gait.advance(delta, previous, at, yaw, turn, _pose,
			ground, minf(1, lift * 5), tuck, 0, 0)
	parts.head.rotation = parts.head.rotation.lerp(Vector3(nod + gait.head_drive, 1.4 * tuck,
			twist), 1.0 - exp(-21 * delta))
	_ear_lag = lerpf(_ear_lag, twist - nod * 0.3, 1 - exp(-13 * delta))
	_tail_lag = lerpf(_tail_lag, 1.82 * tuck + twist * 0.5 - turn / delta * 0.06, 1 - exp(-7 * delta))
	parts.ear_l.rotation.x = _ear_lag
	parts.ear_r.rotation.x = -_ear_lag
	parts.tail.rotation = Vector3(gait.tail_drive, _tail_lag, 0)
