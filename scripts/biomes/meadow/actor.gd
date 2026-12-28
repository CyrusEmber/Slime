@tool
extends Node3D

const Pose := preload("res://scripts/environment/meadow_pose.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Models := preload("res://assets/models/biomes/meadow/creatures.gd")
const Brush := Models.Brush
const FLAT := Vector3(1, 0, 1)

var pose := Pose.new()
var motion := Motion.new()
var home: Vector3
var kind: String
var recipe: Dictionary
var action := &""
var time := 0.0
var _ground: Callable
var _clock := 0.0
var _weight := 0.0
var _bound_phase := 0.0


func setup(record: Dictionary, recipes: Dictionary, ground: Callable, shared: Dictionary,
		definition: Resource = null) -> void:
	kind = record.variant
	name = record.id
	home = record.transform.origin
	position = home
	_ground = ground
	var source: String = record.species
	if definition == null:
		definition = preload("res://data/world/catalog.tres").get_species(source)
	if definition != null:
		recipe = definition.resolve_recipe(kind)
		source = String(definition.body_key())
	else:
		recipe = recipes[source].duplicate(true)
	add_child(pose)
	pose.assemble(source, recipe, hash(home))
	if kind == "adult":
		var head := pose.parts.head
		if not shared.has("adult"):
			shared.adult = Models.mobile_ears(head.mesh)
			shared.antlers = Models.antlers()
		head.mesh = shared.adult
		head.scale *= 0.88
		Brush.mount(head, shared.antlers)
	_clock = posmod(hash(home), 600) * 0.01


func drive(intent: StringName, target: Vector3, speed: float, delta: float, pursuit: Motion = null) -> void:
	if action != intent:
		time = 0.0
		action = intent
	time += delta
	_clock += delta
	var before := position
	var diff := (target - position) * FLAT
	var urgent := intent in [&"flee", &"dive", &"pounce"]
	var gain := motion.travel(intent, speed > 0 and diff.length() > 0.025, 0.0 if urgent else 0.16, delta)
	var yaw := rotation.y
	var step := motion.steer(diff, speed * gain, 15.0 if urgent else 6.0,
			15.0 if urgent else 7.4, delta, 0.068 if urgent else 0.12)
	rotation.y = motion.heading
	var next := before + step
	var y: float = _ground.call(Vector2(next.x, next.z), recipe.radius)
	if is_finite(y) and absf(y - before.y) <= step.length() * 0.35 + 0.001:
		position = Vector3(next.x, y, next.z)
	else:
		motion.speed = 0.0
	var distance := ((position - before) * FLAT).length()
	pose.position.y = 0
	if kind == "rabbit":
		var look := intent in [&"rear", &"peek"]
		pose.hop(delta, distance, intent == &"nibble", &"observe" if look else intent)
		_weight = move_toward(_weight, float(intent == &"rear"), delta * 3)
		pose.parts.head.rotation.x -= 0.4 * _weight
		pose.parts.ear_l.rotation.y = 0.37 * sin(4 * _clock)
		pose.parts.ear_r.rotation.y = 0.32 * sin(4 * _clock - 0.7)
		if intent == &"sniff":
			pose.parts.head.rotation.x += 0.13 * sin(_clock * 15)
		if intent == &"dive":
			pose.position.y -= 0.96 * (1 - smoothstep(0.0, 0.49, position.distance_to(home)))
		elif intent == &"peek":
			pose.position.y -= 0.96 * (1 - smoothstep(0.0, 0.55, time))
	else:
		var gesture := intent
		if intent in [&"drink", &"lower"]:
			gesture = &"graze"
		if intent == &"curl":
			gesture = &"tuck"
		pose.advance(delta, distance, gesture)
		if kind == "red_fox":
			pose.parts.head.rotation.z = 0.0
			pursuit.speed = distance / delta
			pose.fox_focus(pursuit, diff, rotation.y, delta)
			if intent == &"shake":
				pose.parts.head.rotation.z = 0.35 * sin(time * 24)
			if intent == &"curl":
				pose.parts.tail.rotation.y += 1.9 * smoothstep(0.0, 0.66, time)
		elif kind == "adult":
			if intent == &"lower":
				pose.parts.neck.rotation.x = minf(pose.parts.neck.rotation.x, 1.08)
				pose.parts.head.rotation.x = -0.48
			elif intent == &"drink":
				pose.parts.head.rotation.x += 0.09 * sin(time * 5.0)
			if intent == &"flee":
				_bound_phase = fmod(_bound_phase + PI * distance / recipe.stride, PI)
			var leap := sin(_bound_phase) * smoothstep(0.4, 1.8, motion.speed) if intent == &"flee" else 0.0
			_weight = move_toward(_weight, leap, delta * 8)
			pose.position.y += 0.11 * _weight
			for ear in 2:
				var flick := maxf(0.0, sin(_clock * 2.8 - ear * 0.67))
				pose.parts.head.set_blend_shape_value(ear, pow(flick, 14))
	pose.finish_step(delta, before, position, angle_difference(yaw, rotation.y),
			diff, rotation.y, 0.0, _ground)
	if kind == "rabbit":
		pose.rotation.x = -0.39 * _weight
