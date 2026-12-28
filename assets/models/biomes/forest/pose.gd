extends Node3D

const Brush := preload("res://assets/models/biomes/forest/brush.gd")
const Squirrel := preload("res://scripts/environment/meadow_pose.gd")
const FEET := ["front_l", "front_r", "back_l", "back_r"]
var parts := {}
var squirrel: Squirrel
var species: String
var phase := 0.0
var _stride: float
var _time := 0.0
var _lift := 0.0
var _pace := 0.0


func build(id: String, stride: float, placement: int, cache: Dictionary) -> void:
	species = id
	_stride = stride
	if id == "red_squirrel":
		squirrel = Squirrel.new()
		add_child(squirrel)
		var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
		squirrel.assemble(id, recipes[id], placement)
		return
	var sprite := id == "root_sprite"
	var bear := id == "brown_bear"
	var fur := Brush.BARK.darkened(0.18 if bear else 0.36)
	var body := Brush.new()
	if sprite:
		body.stroke(Vector3(0, -0.23, 0), Vector3(0, 0.38, 0), 0.34, 0.29, Brush.BARK)
		for i in 11:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
			body.stroke(dir * 0.28 + Vector3.DOWN * 0.16, dir * 0.23 + Vector3.UP * 0.43,
					0.071, 0.083, Brush.BARK.lightened(i * 0.012))
		body.stroke(Vector3.UP * 0.29, Vector3(0.11, 0.83, 0), 0.066, 0.023, Brush.BARK)
		for side in [-1, 1]:
			body.oval(Vector3(side * 0.16 + 0.1, 0.76, 0), Vector3(0.21, 0.068, 0.12), Brush.MOSS)
	else:
		var barrel := Vector3(0.49, 0.5, 0.77) if bear else Vector3(0.39, 0.39, 0.85)
		body.oval(Vector3.ZERO, barrel, fur, 0.0, 16)
		body.oval(Vector3(0, 0.09, 0.32), Vector3(0.49, 0.48, 0.48), fur.lightened(0.035))
		if bear:
			body.oval(Vector3(0, 0.14, -0.4), Vector3(0.47, 0.42, 0.48), fur)
			body.oval(Vector3(0, 0.08, -0.83), Vector3.ONE * 0.12, fur)
		if not bear:
			for i in 15:
				var root := Vector3(0, 0.4, -0.34 + i * 0.057)
				body.stroke(root, root + Vector3(0, 0.07 + sin(i * 0.17) * 0.21, -0.13), 0.087, 0, Brush.INK)
	var torso := _add(cache, self, body, "body", Vector3.UP * (0.47 if sprite else 0.78 if bear else 0.62))
	if bear:
		torso.scale = Vector3(1.27, 1.28, 1.24)
	var head := Brush.new()
	var muzzle := Brush.RIDGE.darkened(0.22)
	if not sprite:
		head.oval(Vector3(0, 0.02, 0.11), Vector3(0.345, 0.34, 0.37), fur)
		head.oval(Vector3(0, -0.087, 0.36), Vector3(0.22, 0.18, 0.25), muzzle)
		for side in [-1, 1]:
			if bear:
				head.oval(Vector3(0.24 * side, 0.28, 0.08), Vector3.ONE * 0.115, fur)
				head.oval(Vector3(0.24 * side, 0.29, 0.15), Vector3.ONE * 0.066, muzzle)
			else:
				head.stroke(Vector3(0.2 * side, 0.24, 0.13), Vector3(0.33 * side, 0.45, 0.04),
						0.119, 0.014, fur, null, 5)
				var fang := Vector3(0.175 * side, -0.21, 0.38)
				var bend := fang + Vector3(0.075 * side, 0.056, 0.117)
				head.stroke(fang, bend, 0.066, 0.041, Brush.RIDGE.lightened(0.69))
				head.stroke(bend, bend + Vector3(0.02 * side, 0.13, 0), 0.044, 0, Brush.RIDGE.lightened(0.75))
	else:
		for side in [-1, 1]:
			head.oval(Vector3(0.132 * side, 0, 0), Vector3(0.117, 0.24, 0.09), Brush.RIDGE)
	var skull := _add(cache, torso, head, "head", Vector3(0, 0.055, 0.31 if sprite else 0.62))
	if bear:
		skull.position.y += 0.12
		skull.scale = Vector3(1.14, 1.09, 0.93)
	elif not sprite:
		skull.scale = Vector3(0.91, 0.88, 1.24)
		skull.position.y -= 0.068
	var eyes := Brush.new()
	for side in [-1, 1]:
		eyes.oval(Vector3(side * (0.12 if sprite else 0.193), 0, 0), Vector3(0.046, 0.054, 0.045), Brush.INK)
		eyes.oval(Vector3(side * (0.12 if sprite else 0.193), 0.015, 0.035), Vector3.ONE * 0.013, Color.WHITE)
	_add(cache, skull, eyes, "eyes", Vector3(0, 0.069, 0.08 if sprite else 0.39))
	if not sprite:
		var nose := Brush.new()
		nose.oval(Vector3.ZERO, Vector3(0.145, 0.099, 0.081), Brush.INK if bear else muzzle.lightened(0.22))
		for side in [-1, 1]:
			nose.oval(Vector3(0.059 * side, 0, 0.072), Vector3(0.028, 0.04, 0.014), Brush.INK)
		_add(cache, skull, nose, "nose", Vector3(0, -0.065, 0.57))
	for i in 4:
		var leg := Brush.new()
		var lower := Brush.new()
		var length := 0.235 if sprite else 0.305
		var joint := Vector3(0, -length, 0.04 if i >= 2 else -0.04)
		var foot := Vector3(0, -length, -joint.z)
		if sprite:
			leg.stroke(Vector3.ZERO, joint, 0.107, 0.074, Brush.BARK)
			lower.stroke(Vector3.ZERO, foot + Vector3(0, 0.025, 0.18), 0.08, 0.018, Brush.BARK)
		else:
			leg.oval(joint * 0.38, Vector3(0.156, 0.243, 0.186), fur)
			lower.stroke(Vector3.UP * 0.06, foot + Vector3.UP * 0.056, 0.115, 0.09, fur)
			lower.oval(foot + Vector3(0, 0.066, 0.038), Vector3(0.143 if bear else 0.104, 0.068, 0.155), Brush.INK)
		var socket := Vector3(-1 if i % 2 == 0 else 1, 0, 1 if i < 2 else -1)
		var limb := _add(cache, torso, leg, FEET[i], socket * (Vector3.ONE * 0.19 if sprite else Vector3(0.28, 0, 0.45)))
		_add(cache, limb, lower, FEET[i] + "_tip", joint)


func _add(cache: Dictionary, host: Node3D, brush: Brush, id: String, pivot: Vector3) -> MeshInstance3D:
	var key := species + "/" + id
	if not cache.has(key):
		cache[key] = brush.finish()
	var node := MeshInstance3D.new()
	node.mesh = cache[key]
	node.position = pivot
	node.name = id
	host.add_child(node)
	parts[id] = node
	return node


func advance(dt: float, previous: Vector3, at: Vector3, turn: float, yaw: float,
		action: String, ground: Callable, reach: float) -> void:
	var travel := Vector2(at.x - previous.x, at.z - previous.z).length()
	phase = fposmod(phase + TAU * travel / _stride, TAU)
	_time += dt
	if squirrel:
		var gesture := &"watch" if action in ["carry", "eat", "climb"] else &"sniff" if action == "dig" else &""
		squirrel.advance(dt, travel, gesture)
		squirrel.finish_step(dt, previous, at, turn, Vector3.ZERO, yaw, 0, ground)
		squirrel.rotation.x = rotate_toward(squirrel.rotation.x, -1.3 if action == "climb" else 0.0, dt * 5)
		if action == "look_down":
			squirrel.parts.head.rotation.x += 0.65
		return
	_pace = move_toward(_pace, minf(1, travel / maxf(dt, 0.001)), 7 * dt)
	var low := action in ["root", "lower", "charge", "skid"]
	var upright := action in ["sniff", "warn", "swipe"]
	_lift = move_toward(_lift, float(upright), dt * 3.5)
	var rest := action in ["rooted", "settle", "sleep", "sit"]
	var height := 0.47 if species == "root_sprite" else 0.78 if species == "brown_bear" else 0.62
	var bob := absf(sin(phase)) * _pace * 0.044
	parts.body.position.y = move_toward(parts.body.position.y, height + bob + 0.51 * _lift - 0.19 * float(rest), dt * 2.5)
	parts.body.rotation.x = -1.01 * _lift
	parts.body.rotation.z = 0.16 * sin(_time * 14) if action == "stagger" else 0.0
	var pitch := 0.45 * float(low) + 0.86 * _lift + (0.14 if species == "wild_boar" else 0.0)
	parts.head.rotation.x = rotate_toward(parts.head.rotation.x, pitch, dt * 3)
	parts.eyes.scale.y = 0.05 if action in ["blink", "sleep"] else 1.0
	if parts.has("nose"):
		parts.nose.position.y = -0.065 + sin(_time * 14) * (0.039 if action in ["root", "sniff"] else 0.006)
	for i in 4:
		var swing := sin(phase + (PI if i in [0, 3] else 0.0)) * _pace
		var limb: Node3D = parts[FEET[i]]
		var tip: Node3D = parts[FEET[i] + "_tip"]
		var angle := -0.49 * swing
		if rest:
			angle = -0.85 if i < 2 else 0.85
		if i == 0 and action in ["paw", "scratch", "swipe"]:
			angle = -0.95 + sin(_time * 12) * 0.68
		if i < 2 and action in ["reach", "bind"]:
			angle = -PI / 2
		limb.rotation.x = rotate_toward(limb.rotation.x, angle, dt * 9)
		limb.scale.y = maxf(1, reach / 0.47) if i < 2 and action in ["reach", "bind"] else 1.0
		tip.rotation.x = 0.38 * maxf(0, swing) + (0.23 * sin(_time * 7 + i) if action == "waddle" else 0.0)
