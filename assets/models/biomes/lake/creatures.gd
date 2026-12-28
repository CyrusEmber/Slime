@tool
extends "res://assets/models/biomes/lake/brush.gd"

const Actor := preload("res://scripts/biomes/lake/actor.gd")
const IVORY := Color("fff8e6")
const FEATHER := Color("e4e6de")
const ONYX := Color("242638")
const BILL := Color("ed8437")
const SCALE := Color("697642")
const STRIPE := Color("ecc85f")
const JADE := Color("58b6be")
const GLOW := Color("9dfcf2")
const COATS := [Color("ef832d"), Color("d04327"), Color("efb542")]


func build(actor: Actor) -> Node3D:
	var root := Node3D.new()
	match actor.species:
		"swan":
			_swan(root)
		"koi":
			_koi(root, actor.index)
		"pond_turtle":
			_turtle(root)
		"crystal_jellyfish":
			_jelly(root)
	finish()
	pose(root, actor)
	return root


func _swan(root: Node3D) -> void:
	part(root, "swan", "Body")
	oval(Vector3(0, 0.13, 0), Vector3(0.31, 0.26, 0.54), IVORY, 12)
	band(Vector3(0, 0.17, -0.25), Vector3(0, 0.30, -0.69), 0.18, 0.024, FEATHER)
	part(root, "swan", "Neck", Vector3(0, 0.18, 0.31))
	var curve := [Vector3.ZERO, Vector3(0, 0.19, 0.14), Vector3(0, 0.41, 0.13),
			Vector3(0, 0.64, 0.055), Vector3(0, 0.79, 0.095), Vector3(0, 0.83, 0.22)]
	var radii := [0.14, 0.09, 0.069, 0.062, 0.07, 0.085]
	for j in 5:
		band(curve[j], curve[j + 1], radii[j], radii[j + 1], IVORY)
		oval(curve[j + 1], Vector3.ONE * radii[j + 1], IVORY, 8, 4)
	oval(curve[-1], Vector3(0.10, 0.11, 0.145), IVORY)
	band(Vector3(0, 0.83, 0.29), Vector3(0, 0.78, 0.48), 0.063, 0.025, BILL, 8, 1.15)
	oval(Vector3(0, 0.86, 0.327), Vector3(0.074, 0.06, 0.05), ONYX)
	for s in [-1, 1]:
		oval(Vector3(s * 0.089, 0.85, 0.265), Vector3.ONE * 0.021, ONYX, 7)
	for s: int in [-1, 1]:
		part(root, "swan", "Wing%d" % s, Vector3(s * 0.19, 0.23, 0.16))
		oval(Vector3(s * 0.081, 0.04, -0.19), Vector3(0.095, 0.16, 0.36), FEATHER)
		for i in 7:
			var tip := Vector3(s * (0.14 - i * 0.013), 0.22 - i * 0.041, -0.78 + i * 0.055)
			band(Vector3(s * 0.08, 0.07 - i * 0.02, -0.12), tip, 0.091, 0.014, IVORY.darkened(i * 0.018))
		part(root, "swan", "Foot%d" % s, Vector3(s * 0.17, 0, -0.12))
		band(Vector3.ZERO, Vector3(0, -0.17, -0.1), 0.036, 0.029, ONYX)
		band(Vector3(0, -0.17, -0.1), Vector3(0, -0.205, 0.06), 0.018, 0.033, ONYX, 6, 2.9)


func _koi(root: Node3D, i: int) -> void:
	var key := "koi%d" % i
	var coat: Color = COATS[i]
	var base := IVORY if i < 2 else coat.lightened(0.17)
	part(root, key, "Body")
	oval(Vector3.ZERO, Vector3(0.09, 0.116, 0.246), base, 10, 8)
	oval(Vector3(0.012, 0.04, 0.128), Vector3(0.072, 0.07, 0.097), coat)
	oval(Vector3(-0.027, 0.044, -0.04), Vector3(0.068, 0.081, 0.079), coat)
	band(Vector3(0, 0.085, 0.045), Vector3(0, 0.15, -0.116), 0.043, 0.014, coat, 6, 0.25)
	for s in [-1, 1]:
		oval(Vector3(s * 0.057, 0.019, 0.174), Vector3.ONE * 0.016, ONYX)
		band(Vector3(s * 0.07, -0.024, 0.06), Vector3(s * 0.165, -0.045, -0.06), 0.022, 0.047, coat, 6, 0.32)
	var tail := part(root, key, "Tail", Vector3(0, 0, -0.115))
	band(Vector3.ZERO, Vector3(0, 0, -0.19), 0.092, 0.031, coat, 9, 0.75)
	part(tail, key, "Fan", Vector3(0, 0, -0.172))
	for s in [-1, 1]:
		band(Vector3.ZERO, Vector3(0, s * 0.098, -0.128), 0.03, 0.048, base, 8, 0.27)
		band(Vector3.ZERO, Vector3(0, s * 0.08, -0.15), 0.02, 0.022, coat, 6, 0.36)


func _turtle(root: Node3D) -> void:
	part(root, "turtle", "Body")
	oval(Vector3(0, -0.04, 0), Vector3(0.47, 0.103, 0.56), STRIPE, 14)
	oval(Vector3(0, 0.013, 0), Vector3(0.49, 0.164, 0.59), Color("344535"), 14)
	for i in 8:
		var a := i * TAU / 8
		oval(Vector3(cos(a) * 0.315, 0.094, sin(a) * 0.391), Vector3(0.14, 0.055, 0.164),
				Color("728044").darkened((i % 2) * 0.10), 6, 4)
	for i in range(-1, 2):
		oval(Vector3(0, 0.15 - abs(i) * 0.02, i * 0.21), Vector3(0.163, 0.044, 0.142), SCALE, 6, 4)
	part(root, "turtle", "Head", Vector3(0, -0.01, 0.4))
	band(Vector3(0, 0, -0.12), Vector3(0, 0.043, 0.25), 0.11, 0.09, SCALE)
	oval(Vector3(0, 0.054, 0.246), Vector3(0.128, 0.116, 0.16), SCALE)
	for s in [-1, 1]:
		oval(Vector3(0.105 * s, 0.093, 0.30), Vector3.ONE * 0.03, ONYX)
		for h in 2:
			band(Vector3(s * 0.108, -0.015 + h * 0.05, 0.1), Vector3(s * 0.117, 0.024 + h * 0.028, 0.32),
					0.015, 0.011, STRIPE, 6)
	for i in 4:
		var s := 1 if i % 2 == 0 else -1
		var z := 1 if i < 2 else -1
		part(root, "turtle", "Leg%d" % i, Vector3(s * 0.28, -0.042, z * 0.26))
		var ankle := Vector3(s * 0.205, -0.077, z * 0.11)
		band(Vector3.ZERO, ankle, 0.106, 0.065, SCALE)
		oval(ankle + Vector3(s * 0.075, -0.023, 0), Vector3(0.114, 0.032, 0.118), SCALE)
		for toe in range(-1, 2):
			band(ankle, ankle + Vector3(s * 0.19, -0.035, toe * 0.09), 0.026, 0.01, STRIPE, 5)


func _jelly(root: Node3D) -> void:
	part(root, "jelly", "Bell")
	band(Vector3(0, -0.115, 0), Vector3(0, 0.154, 0), 0.48, 0.36, JADE, 10)
	band(Vector3(0, 0.154, 0), Vector3(0, 0.31, 0), 0.36, 0.175, GLOW, 10)
	for i in 10:
		var p := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 10)
		band(p * 0.48 + Vector3.DOWN * 0.11, p * 0.39 + Vector3.DOWN * 0.245, 0.077, 0.018, GLOW, 5)
		band(p * 0.46 + Vector3.DOWN * 0.107, p * 0.18 + Vector3.UP * 0.31, 0.018, 0.008, IVORY, 5)
	var core := part(root, "jelly", "Core", Vector3.DOWN * 0.21)
	oval(Vector3.ZERO, Vector3(0.188, 0.235, 0.188), GLOW)
	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	glow.emission = GLOW
	core.material_override = glow
	var light := OmniLight3D.new()
	light.name = "Warning"
	light.light_color = GLOW
	light.omni_range = Actor.REACH
	light.shadow_enabled = true
	root.add_child(light)
	for i in 8:
		var joint: Node3D = root
		for j in 4:
			var at := Vector3.DOWN * 0.196
			if j == 0:
				at += Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8) * 0.29
			joint = part(joint, "strand%d" % j, "T%d" % i if j == 0 else "Tip", at)
			band(Vector3.ZERO, Vector3.DOWN * 0.205, 0.035 - j * 0.007, 0.028 - j * 0.007, GLOW, 5)


static func pose(root: Node3D, a: Actor, dt := 0.0) -> void:
	root.position = a.pos
	root.rotation.y = a.yaw
	var t := a.clock
	var f := a.phase
	var weight := smoothstep(0, 0.28, a.elapsed)
	var blend := 1.0 - exp(-dt * 16.0) if dt > 0 else 1.0
	match a.species:
		"swan":
			var lift := 0.0
			var bend := 0.0
			var twist := 0.0
			match a.action:
				"flight": lift = 1.15 + sin(t * 13) * 0.55
				"warn", "peck": lift = 1.32
				"preen":
					twist = 2.1
					bend = 0.73
				"dabble": bend = 2.1
			if a.action == "peck":
				bend = 1.24 * sin(PI * clampf(a.elapsed / 0.28, 0, 1))
			var neck: Node3D = root.get_node("Neck")
			var head := Vector3(bend, 0, -twist * 0.45) if twist else Vector3(bend, 0, 0.06 * sin(t * 2))
			head.y = twist
			neck.rotation = neck.rotation.lerp(head, blend)
			for s in [-1, 1]:
				var wing: Node3D = root.get_node("Wing%d" % s)
				var spread := Vector3(0.48 * lift, -s * lift, s * lift * 0.35)
				wing.rotation = wing.rotation.lerp(spread, blend)
				root.get_node("Foot%d" % s).rotation.x = s * sin(f) * 0.7
		"koi":
			root.get_node("Body").rotation.y = sin(f) * 0.18
			root.get_node("Tail").rotation.y = sin(f - 0.75) * 0.51
			root.get_node("Tail/Fan").rotation.y = sin(f - 1.5) * 0.62
			root.rotation.x = -0.35 * weight if a.action == "feed" else 0.0
		"pond_turtle":
			var head: Node3D = root.get_node("Head")
			var reach := 0.05 if a.action in ["retract", "dive"] else 0.4
			head.position.z = lerpf(head.position.z, reach, blend)
			var tucked := inverse_lerp(0.4, 0.05, head.position.z)
			for i in 4:
				var leg := root.get_node("Leg%d" % i)
				var beat: float = f + [0.0, PI, PI * 1.5, PI * 0.5][i]
				leg.rotation.y = sin(beat) * 0.65
				leg.position.x = (0.28 - 0.235 * tucked) * (1 if i % 2 == 0 else -1)
				leg.position.y = -0.042 + 0.062 * maxf(0.0, sin(beat)) if a.action == "crawl" else -0.042
		"crystal_jellyfish":
			var charge := minf(1, a.elapsed / Actor.CHARGE_S) if a.action == "charge" else 0.0
			var flash := 1.0 if a.action == "discharge" else 0.0
			var radius := 1.0 + 0.1 * sin(t * 3) - 0.34 * charge + 0.22 * flash
			var bell: Node3D = root.get_node("Bell")
			bell.scale = bell.scale.lerp(Vector3(radius, 1.0 / radius, radius), blend)
			root.get_node("Core").scale = Vector3.ONE * (1.0 + 0.36 * charge + 0.55 * flash)
			root.get_node("Core").material_override.emission_energy_multiplier = 1.3 + charge * 6 + flash * 10
			root.get_node("Warning").light_energy = 0.22 + charge * 3.8 + flash * 7.0
			for i in 8:
				var link := root.get_node("T%d" % i)
				for j in 4:
					if j == 0:
						link.position = Vector3.DOWN * 0.196 + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8) * 0.29 * bell.scale.x
					link.rotation.x = 0.15 * sin(t * 3 + i - j * 0.7)
					link.rotation.z = 0.12 * cos(t * 2 + i - j * 0.5)
					link.scale.y = lerpf(link.scale.y, 0.78 if a.action == "retract" else 1.0, blend)
					if j < 3:
						link = link.get_node("Tip")
