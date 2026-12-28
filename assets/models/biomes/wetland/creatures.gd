@tool
extends Node3D

const P := preload("res://assets/models/biomes/wetland/parts.gd")
var torso: Node3D
var head: Node3D
var feet: Array[Node3D] = []
var arms: Array[Node3D] = []
var eyes: Array[Node3D] = []
var sac: MeshInstance3D
var tongue: MeshInstance3D
var tail: Node3D
var crust: Node3D
var phase := 0.0
var stride: float
var species: String
var height: float


func build(id: String, step: float, young := false) -> void:
	species = id
	stride = step
	torso = P.joint(self, "body", Vector3.ZERO)
	match id:
		"frog":
			_frog()
		"mallard":
			_duck(young)
		"beaver":
			_beaver()
		"mud_creature":
			_mud()
	height = torso.position.y


func _eyes(width: float, y: float, z: float, size: float) -> void:
	for side: int in [-1, 1]:
		var eye := P.joint(head, "eye", Vector3(side * width, y, z))
		eyes.append(eye)
		P.shape(eye, Vector3.ZERO, Vector3.ONE * size, P.CREAM)
		P.shape(eye, Vector3(side * 0.16, 0, 0.32) * size, Vector3.ONE * size * 0.69, P.DARK)
		P.shape(eye, Vector3(0.08, 0.15, 0.6) * size, Vector3.ONE * size * 0.17, "fff8df")


func _frog() -> void:
	torso.position.y = 0.13
	P.shape(torso, Vector3.ZERO, Vector3(0.31, 0.22, 0.36), "638841")
	head = P.joint(torso, "mouth", Vector3(0, 0.04, 0.12))
	P.shape(head, Vector3.ZERO, Vector3(0.37, 0.2, 0.27), "89af47")
	_eyes(0.1, 0.085, 0.064, 0.101)
	sac = P.shape(head, Vector3(0, -0.069, 0.054), Vector3(0.25, 0.106, 0.18), "dfdd86")
	tongue = P.branch(head, Vector3(0, -0.03, 0.1), Vector3(0, -0.03, 0.22), 0.033, false, "d87769")
	tongue.visible = false
	for side: int in [-1, 1]:
		var leg := P.joint(torso, "haunch", Vector3(side * 0.126, -0.014, -0.08))
		feet.append(leg)
		P.shape(leg, Vector3.ZERO, Vector3(0.156, 0.157, 0.25), P.LEAF).rotation.x = 0.5
		P.branch(leg, Vector3(0, -0.04, 0.08), Vector3(0, -0.08, -0.14), 0.057, false, "93ae48")
		P.shape(leg, Vector3(0, -0.094, -0.06), Vector3(0.093, 0.044, 0.23), P.LEAF)
		P.shape(torso, Vector3(side * 0.17, -0.112, 0.18), Vector3(0.083, 0.035, 0.098), "93ae48")
		P.branch(torso, Vector3(side * 0.106, 0, 0.09), Vector3(side * 0.17, -0.115, 0.17), 0.046, false, P.LEAF)


func _duck(young: bool) -> void:
	var down := "e7bf58" if young else "958773"
	torso.position.y = 0.255
	P.shape(torso, Vector3.ZERO, Vector3(0.39, 0.326, 0.7), down)
	P.shape(torso, Vector3(0, 0.01, 0.19), Vector3(0.36, 0.31, 0.34), down if young else "884f36")
	head = P.joint(torso, "neck", Vector3(0, 0.076, 0.217))
	P.shape(head, Vector3(0, 0.05, 0), Vector3(0.196, 0.19, 0.19), P.CREAM)
	P.shape(head, Vector3(0, 0.172, 0.034), Vector3(0.267, 0.279, 0.256), down if young else "23644e")
	P.shape(head, Vector3(0, 0.146, 0.182), Vector3(0.158, 0.059, 0.198), P.AMBER)
	_eyes(0.101, 0.195, 0.095, 0.042)
	for side: int in [-1, 1]:
		var wing := P.joint(torso, "wing", Vector3(side * 0.13, 0.06, 0.04))
		arms.append(wing)
		P.shape(wing, Vector3(side * 0.038, -0.03, -0.124), Vector3(0.087, 0.177, 0.51), down if young else "695f55")
		if not young:
			P.shape(wing, Vector3(side * 0.071, -0.044, -0.19), Vector3(0.032, 0.085, 0.19), "486481")
		var foot := P.joint(torso, "foot", Vector3(side * 0.079, -0.112, 0))
		feet.append(foot)
		P.branch(foot, Vector3.ZERO, Vector3.DOWN * 0.126, 0.035, false, P.AMBER)
		P.shape(foot, Vector3(0, -0.124, 0.044), Vector3(0.108, 0.038, 0.165), P.AMBER)
	if young:
		scale = Vector3.ONE * 0.53
		head.scale = Vector3.ONE * 1.19


func _beaver() -> void:
	torso.position.y = 0.25
	P.shape(torso, Vector3.ZERO, Vector3(0.49, 0.48, 0.71), "815137")
	head = P.joint(torso, "muzzle", Vector3(0, 0.112, 0.234))
	P.shape(head, Vector3.ZERO, Vector3(0.387, 0.354, 0.353), "975f3d")
	P.shape(head, Vector3(0, 0, 0.174), Vector3(0.115, 0.068, 0.063), P.DARK)
	_eyes(0.122, 0.051, 0.118, 0.065)
	tail = P.joint(torso, "tail", Vector3(0, -0.12, -0.28))
	P.shape(tail, Vector3(0, -0.052, -0.209), Vector3(0.266, 0.079, 0.53), "50392e")
	for side: int in [-1, 1]:
		P.shape(head, Vector3(side * 0.14, 0.119, -0.049), Vector3(0.09, 0.098, 0.063), P.BARK)
		P.shape(head, Vector3(side * 0.062, -0.046, 0.15), Vector3(0.14, 0.119, 0.119), "bb8d5d")
		P.shape(head, Vector3(side * 0.026, -0.115, 0.17), Vector3(0.042, 0.105, 0.044), P.CREAM, "wood")
		var paw := P.joint(torso, "paws", Vector3(side * 0.156, -0.02, 0.153))
		arms.append(paw)
		P.shape(paw, Vector3(0, -0.096, 0.04), Vector3(0.122, 0.225, 0.16), P.BARK)
		var foot := P.joint(torso, "foot", Vector3(side * 0.146, -0.098, -0.12))
		feet.append(foot)
		P.shape(foot, Vector3(0, -0.084, 0), Vector3(0.158, 0.14, 0.268), "50392e")


func _mud() -> void:
	torso.position.y = 0.48
	head = P.joint(torso, "mask", Vector3(0, 0.19, 0.14))
	P.shape(torso, Vector3.ZERO, Vector3(0.95, 1.09, 0.83), P.MUD, "needle")
	P.shape(torso, Vector3(0, -0.354, 0), Vector3(1.08, 0.33, 0.93), "624434")
	P.shape(head, Vector3.ZERO, Vector3(0.7, 0.53, 0.59), "895e42")
	_eyes(0.153, 0.015, 0.259, 0.128)
	for side: int in [-1, 1]:
		var arm := P.joint(torso, "arm", Vector3(side * 0.311, 0.073, 0))
		arms.append(arm)
		P.shape(arm, Vector3(side * 0.098, -0.186, 0.061),
				Vector3(0.34 + 0.082 * side, 0.66 + side * 0.16, 0.39), P.MUD)
		var tip := Vector3(side * 0.29, 0.41 + side * 0.064, -0.044)
		P.branch(head, Vector3.ZERO, tip, 0.044)
		P.shape(head, tip, Vector3(0.25, 0.061, 0.154), P.LEAF).rotation.z = side * 0.47
	crust = P.joint(torso, "cracks", Vector3.ZERO)
	for i in 4:
		P.branch(crust, Vector3(0.09 * (i % 2), -0.34 + i * 0.12, 0.38 - i * 0.05),
				Vector3(0.09 * ((i + 1) % 2), -0.22 + i * 0.12, 0.33 - i * 0.05), 0.036, false, P.AMBER)
	crust.visible = false


## Pose from actual travel. Interrupted actions ease back from their last pose.
func pose(action: String, t: float, distance: float, delta: float, target := Vector3.ZERO) -> void:
	if action == "freeze":
		return
	phase += TAU * distance / stride
	var weight := 1.0 - exp(-delta * 18.0)
	var pulse := sin(PI * clampf(t, 0.0, 1.0))
	var gait := sin(phase) * minf(1.0, distance / maxf(delta * 0.5, 0.0001))
	var squash := 1.0
	var pitch := 0.0
	var nod := 0.0
	var lift := 0.0
	for i in feet.size():
		var kick := gait * (0.82 if i == 0 else -0.82)
		if action == "leap":
			kick = pulse * -1.21
		feet[i].rotation.x = lerpf(feet[i].rotation.x, kick, weight)
	for eye in eyes:
		eye.scale.y = lerpf(eye.scale.y, 1.0 - pulse * 0.97 if action == "blink" else 1.0, weight)
	match species:
		"frog":
			sac.scale.y = lerpf(sac.scale.y, 0.106 + (pulse * 0.14 if action == "call" else 0.0), weight)
			if action == "crouch":
				squash -= pulse * 0.45
			if action == "leap":
				lift = pulse * 0.43
			if action == "dive":
				pitch = pulse * 0.82
				lift = -pulse * 0.17
			tongue.visible = action == "latch" and target != Vector3.ZERO
			if tongue.visible:
				var origin := Vector3(0, -0.03, 0.1)
				var line := (torso.transform * head.transform).affine_inverse() * target - origin
				tongue.position = origin + line * 0.5
				tongue.scale.y = maxf(0.001, line.length())
				if line.length() > 0.001:
					tongue.quaternion = Quaternion(Vector3.UP, line.normalized())
		"mallard":
			if action in ["dabble", "peck"]:
				nod = 1.23 * pulse
				pitch = (0.94 if action == "dabble" else 0.54) * pulse
			if action in ["flap", "skim"]:
				lift = pulse * 0.13
			for i in arms.size():
				var flap := (0.94 + sin(4 * TAU * t) * 0.68) * pulse if action in ["flap", "skim"] else 0.0
				arms[i].rotation.z = lerpf(arms[i].rotation.z, flap if i else -flap, weight)
			torso.rotation.z = gait * 0.13
		"beaver":
			var slap := -sin(t * TAU) * pulse if action == "slap" else 0.0
			tail.rotation.x = lerpf(tail.rotation.x, slap, weight)
			tail.rotation.y = lerpf(tail.rotation.y, sin(phase - 0.41) * absf(gait) * 0.36, weight)
			nod = sin(3 * TAU * t) * 0.3 if action == "gnaw" else 0.0
			for arm in arms:
				var reach := -1.3 if action == "drag" else -pulse if action == "lay" else 0.0
				arm.rotation.x = lerpf(arm.rotation.x, reach, weight)
		"mud_creature":
			crust.visible = action == "crack"
			if action == "flatten":
				squash = 0.16
			if action in ["surface", "reform"]:
				squash = lerpf(0.16, 1.0, t)
			torso.rotation.z = gait * 0.19
			for i in arms.size():
				var throw_angle := -1.9 * pulse if action == "smother" or (action == "lob" and i == 1) else gait * 0.38
				arms[i].rotation.x = lerpf(arms[i].rotation.x, throw_angle, weight)
	torso.scale.y = lerpf(torso.scale.y, squash, weight)
	torso.position.y = lerpf(torso.position.y, height * squash + lift, weight)
	torso.rotation.x = lerpf(torso.rotation.x, pitch, weight)
	head.rotation.x = lerpf(head.rotation.x, nod, weight)
