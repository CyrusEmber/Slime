@tool
extends Node3D

const Model := preload("res://scripts/environment/meadow_model.gd")
const DeerDef := preload("res://scripts/world/deer_def.gd")
const Recipes := preload("res://scripts/environment/prop_recipes.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Quadruped := preload("res://scripts/environment/quadruped_gait.gd")
const FEET := ["front_l", "back_r", "front_r", "back_l"]

var parts: Dictionary[String, MeshInstance3D] = {}
var locomotion: Quadruped
var _model: Model
var _deer: DeerDef
var _stride: float
var _paw_reach: float
var _head_size: float
var _phase := 0.0
var _time := 0.0
var _sniff := 0.0
var _curl := 0.0
var _attention := 0.0
var _rest := 0.0
var _flutter := 0.0
var _look := 0.0
var _greeting := 0.0
var _peck_angle := 0.0
var _species: String
var _focus_yaw := 0.0
var _crouch := 0.0
var _bound := 0.0
var _pitch := 0.0
var _reach := 0.0
var _flag := 0.0
var _lead := 0.0
var _pivot_step := 0.0
var _settle := 0.0


func assemble(species: String, recipe: Dictionary, placement_seed: int) -> void:
	_species = species
	# Keep the original baked asset and coat variation across species renames.
	var model_id: String = recipe.get("model_id", species)
	_model = recipe.model if recipe.has("model") else load("res://assets/models/demo_high/%s.res" % model_id)
	_deer = recipe.get("animation")
	var index := posmod(placement_seed, int(recipe.variant_count))
	var rng := RandomNumberGenerator.new()
	rng.seed = Recipes.variant_seed(model_id, int(recipe.seed), index)
	var top := 0.0
	for id: String in _model.meshes:
		var piece := MeshInstance3D.new()
		piece.name = id
		piece.mesh = _model.meshes[id]
		piece.position = _model.pivots[id]
		add_child(piece)
		parts[id] = piece
		top = maxf(top, piece.position.y + piece.mesh.get_aabb().end.y)
	var jitter: float = recipe.shape.scale_jitter
	var variation := rng.randf_range(1.0 - jitter, 1.0 + jitter)
	var size := float(recipe.shape.height) / top * variation
	scale = Vector3.ONE * size
	_paw_reach = float(recipe.radius) * 0.53 * variation
	add_to_group(&"surface_walkers")
	_stride = float(recipe.get("stride", 0.0)) * size
	var profile: Dictionary = recipe.get("gait", recipe.get("quadruped"))
	locomotion = Quadruped.new(parts, profile, _model.leg_meshes, size, _stride)
	if parts.has("neck"):
		_attach("head", "neck")
	if parts.has("ear_l"):
		_attach("ear_l", "head")
		_attach("ear_r", "head")
	_head_size = rng.randf_range(0.96, 1.04)
	parts.head.scale = Vector3.ONE * _head_size
	if species == "hen":
		# Spread around local Y before flapping around the bird's forward axis.
		parts.wing_l.rotation_order = EULER_ORDER_ZXY
		parts.wing_r.rotation_order = EULER_ORDER_ZXY
		# Aim the beak tip just above the ground even on a smaller head.
		var tip := Vector3(0, 0.468, 0.404) - _model.pivots.head
		_peck_angle = atan2(tip.y, tip.z) + asin(minf(1.0,
				(_model.pivots.head.y - 0.012) / (tip.length() * _head_size)))
	if parts.has("tail"):
		parts.tail.scale.z = rng.randf_range(0.92, 1.08)
	_time = rng.randf_range(0.0, TAU)
	set_meta(&"coat_height", size * top * 0.65)
	preload("res://scripts/environment/survival_finish.gd").mark(self, "animal_coat")


func surface_contacts(field: Node) -> void:
	var shape: int = field.Shape.PAW
	if _species == "sika_deer":
		shape = field.Shape.HOOF
	elif _species == "hen":
		shape = field.Shape.TALON
	for leg in locomotion.legs:
		var sole := leg.rig.to_global(leg.rig.get_bone_pose(2) * leg.sole)
		field.stamp(sole, _paw_reach, leg.support, shape)


func _attach(child: String, parent: String) -> void:
	parts[child].reparent(parts[parent], false)
	parts[child].position = _model.pivots[child] - _model.pivots[parent]


func grazing_reach() -> float:
	var shoulder: Vector3 = _model.pivots.get("neck", _model.pivots.head)
	var muzzle := parts.head.mesh.get_aabb().end.z * _head_size
	if _species == "hen":
		muzzle = Vector2(muzzle, parts.head.mesh.get_aabb().end.y * _head_size).length()
	return (shoulder.z + shoulder.distance_to(_model.pivots.head) + muzzle) * scale.x


## The rabbit's route and bite clock belong to Foraging. Animate the travelled distance only.
func hop(delta: float, distance: float, eating: bool, action: StringName = &"") -> void:
	_time += delta
	_phase = fposmod(_phase + PI * distance / _stride, PI)
	# Finish the landing even when a new decision stops horizontal travel.
	var airborne := distance > 0.0 and _phase < 0.88 * PI
	_bound = move_toward(_bound, sin(_phase / 0.88) if airborne else 0.0, delta * 10.0)
	if distance == 0.0 and _bound == 0.0:
		_phase = 0.0
	var lift := _bound
	position.y += 0.13 * lift
	_reach = move_toward(_reach, float(eating), delta * 9.0)
	var nibble := sin(18.0 * _time) * _reach
	parts.head.position = _model.pivots.head + Vector3(0, 0.055 * _reach, 0.044 * _reach)
	parts.head.rotation = Vector3(-0.44 * _reach + 0.055 * nibble - 0.1 * lift, 0, 0)
	parts.ear_l.rotation.x = -0.53 * lift + 0.095 * sin(5.0 * _time)
	parts.ear_r.rotation.x = -0.49 * lift + 0.085 * sin(5.0 * _time + 0.9)
	if action != &"":
		_attention = move_toward(_attention, float(action in [&"warned", &"observe"]), delta * 7.0)
		_rest = move_toward(_rest, float(action == &"nibble"), delta * 4.0)
		parts.head.rotation.x += (0.68 + 0.075 * sin(16.0 * _time)) * _rest - 0.19 * _attention
		parts.ear_l.rotation.z = 0.29 * _attention
		parts.ear_r.rotation.z = -0.29 * _attention
		_greet(delta, action)
	parts.tail.rotation = Vector3(0.35 * lift + 0.09 * nibble, 0, 0)
	for id in FEET:
		var rear: bool = id.begins_with("back")
		parts[id].rotation.x = lift * (0.62 if rear else -0.42) * cos(_phase)
		parts[id].position.y = _model.pivots[id].y + lift * (0.027 if rear else 0.052)


## Add the hunt to the normal stride, keeping the feet planted during the crouch.
func fox_focus(motion: Motion, target: Vector3, yaw: float, delta: float) -> void:
	var look := 0.0
	var low := 0.0
	var lift := 0.0
	var pitch := 0.0
	if motion.phase != Motion.Phase.IDLE:
		look = clampf(angle_difference(yaw, atan2(target.x, target.z)), -0.74, 0.74)
	match motion.phase:
		Motion.Phase.PREPARE:
			low = smoothstep(0.14, 0.96, motion.progress())
			pitch = -0.14 * (1.0 - low)
		Motion.Phase.ACTIVE:
			# A single bound after push-off. A blocked fox stays grounded.
			var t := clampf((motion.elapsed - 0.055) / 0.32, 0.0, 1.0)
			lift = 4.0 * t * (1.0 - t) * smoothstep(0.5, 1.6, motion.speed)
			pitch = (t - 0.5) * 0.55 * lift
		Motion.Phase.RECOVER:
			var scan := smoothstep(0.1, 0.42, motion.progress())
			look += 0.62 * scan * sin(motion.progress() * TAU * 1.25)
			pitch = scan * (0.43 + 0.07 * sin(_time * 13.0))
	_crouch = move_toward(_crouch, low, delta * 10.0)
	_focus_yaw = move_toward(_focus_yaw, clampf(look, -0.85, 0.85), delta * 7.8)
	_bound = move_toward(_bound, lift, delta * 9.0)
	_pitch = move_toward(_pitch, pitch, delta * 3.5)
	lift = _bound
	position.y = 0.125 * lift
	parts.body.position.y -= 0.085 * _crouch
	parts.body.rotation.x = 0.075 * _crouch + _pitch * lift
	parts.head.position.y -= 0.13 * _crouch
	parts.head.rotation.y += _focus_yaw
	parts.head.rotation.x += _pitch
	parts.tail.position.y = _model.pivots.tail.y - 0.065 * _crouch
	parts.tail.rotation.x += 0.2 * _crouch


## Resolve contacts last, after braking, crouch and any airborne motion.
func finish_step(delta: float, previous: Vector3, at: Vector3, yaw_step: float,
		aim: Vector3, facing: float, braking: float, ground: Callable) -> void:
	# Let weight settle over the planted feet without moving the collision root.
	_settle = move_toward(_settle, braking, delta * 7.0)
	if _species == "rabbit":
		parts.body.transform = Transform3D(Basis.IDENTITY, _model.pivots.body)
		for id: String in FEET:
			parts[id].transform = Transform3D(Basis.IDENTITY, _model.pivots[id])
		var rate := absf(yaw_step) / maxf(delta, 0.0001)
		_pivot_step = move_toward(_pivot_step, smoothstep(0.2, 4.5, rate), delta * 9.0)
		position.y += 0.022 * _pivot_step * (1.0 - _bound)
	parts.body.position.z += 0.036 * _settle
	parts.head.rotation.x += 0.12 * _settle
	if locomotion.pivot_rate > 0.0:
		# Short legs need more time to pivot. Only the visual pose trails
		# the agent, and it catches up as forward travel takes over.
		var old := rotation.y
		var pace := previous.distance_to(at) / maxf(delta, 0.0001)
		var limit := lerpf(locomotion.pivot_rate, 15.0, smoothstep(0.0, 0.6, pace))
		rotation.y = clampf(move_toward(old - yaw_step, 0.0, limit * delta), -1.1, 1.1)
		facing += rotation.y
		yaw_step += rotation.y - old
	var error := 0.0
	if not aim.is_zero_approx():
		error = angle_difference(facing, atan2(aim.x, aim.z))
	var lead := clampf(error, -0.62, 0.62) * (1.0 - _curl)
	_lead = move_toward(_lead, lead, delta * 5.2)
	parts.head.rotation.y += _lead
	if parts.has("tail"):
		parts.tail.rotation.y -= 0.36 * _lead
	var fore := _attention if _species == "red_squirrel" else (_rest if _species == "raccoon" else 0.0)
	var body := locomotion.advance(delta, previous, at, facing, yaw_step, parts.body.transform,
			ground, _bound, _curl, fore, _phase)
	parts.body.transform = body
	# Move attachment points with the trunk, preserving the local gesture.
	if parts.has("neck"):
		parts.neck.position = body * _model.pivots.neck
	else:
		var offset := Vector3.DOWN * (0.045 * _crouch)
		match _species:
			"hedgehog":
				offset.z = -0.17 * _curl
				parts.mantle.position = body * (_model.pivots.mantle + Vector3(0, -0.004, 0.05) * _curl)
				parts.mantle.basis = body.basis * Basis(Vector3.RIGHT, 0.26 * _curl)
			"tortoise":
				offset = Vector3(0, 0.068, -0.36) * _curl
			"rabbit":
				offset = Vector3(0, 0.055, 0.044) * _reach
			"hen":
				offset.z = locomotion.head_drive * 0.34
				for id in ["wing_l", "wing_r"]:
					parts[id].position = body * _model.pivots[id]
		parts.head.position = body * _model.pivots.head + offset
		parts.head.rotation.x += locomotion.head_drive
	parts.head.rotation.z += 0.25 * parts.body.rotation.z
	if parts.has("tail"):
		parts.tail.position = body * _model.pivots.tail
		if _species == "tortoise":
			parts.tail.position.z += 0.22 * _curl
		parts.tail.rotation.y -= 0.65 * parts.body.rotation.y
		parts.tail.rotation.x += locomotion.tail_drive
	_gesture_feet(body, fore)


func _gesture_feet(body: Transform3D, fore: float) -> void:
	if _species in ["red_squirrel", "raccoon"]:
		for id in ["front_l", "front_r"]:
			var pivot := _model.pivots[id]
			parts[id].position = pivot.lerp(body * pivot, fore)
			var rub := sin(_time * 13.0) * signf(pivot.x)
			var angle := 0.69 if _species == "red_squirrel" else 1.15 + 0.15 * rub
			parts[id].rotation.x = -angle * fore
	elif _species in ["tortoise", "hedgehog"]:
		for id in FEET:
			var pivot := _model.pivots[id]
			var tucked := Vector3(0, 0.206, 0) if _species == "tortoise" else pivot * Vector3(1, 1.56, 1)
			parts[id].position = pivot.lerp(tucked, _curl)


func _greet(delta: float, action: StringName) -> void:
	_greeting = move_toward(_greeting, float(action == &"greet"), delta * 5.0)
	parts.head.rotation.x += _greeting * (0.16 + 0.11 * sin(_time * 8.0))
	parts.head.rotation.z = 0.11 * _look + 0.17 * _greeting * sin(_time * 4.0)


func advance(delta: float, _distance: float, action: StringName) -> void:
	_time += delta
	_sniff = move_toward(_sniff, float(action in [&"sniff", &"track"]), delta * 3.0)
	if _species == "tortoise":
		_curl = move_toward(_curl, float(action == &"withdraw"), delta * (5.0 if action == &"withdraw" else 1.6))
	else:
		_curl = move_toward(_curl, float(action == &"tuck"), delta * 3.6)
	_look = move_toward(_look, float(action in [&"observe", &"warned"]), delta * 6.0)
	var bob := 0.004 * sin(3.5 * _time)
	parts.body.basis = Basis.IDENTITY
	parts.body.position = Vector3.UP * (bob - 0.026 * _curl)
	var head := parts["head"]
	head.position = _model.pivots.head + Vector3(0, bob, -0.17 * _curl)
	head.rotation.x = _sniff * (0.38 + 0.08 * sin(_time * 9.0)) + 0.63 * _curl - 0.14 * _look
	head.rotation.y = sin(_time * 2.2) * 0.13 * (1.0 - _curl) * (1.0 - _look)
	_greet(delta, action)
	if parts.has("mantle"):
		head.scale = Vector3.ONE * _head_size * (1.0 - 0.55 * _curl)
		parts.mantle.position = _model.pivots.mantle + Vector3(0, bob - 0.03 * _curl, 0.05 * _curl)
		parts.mantle.rotation.x = _curl * 0.26
	else:
		parts.tail.rotation.y = 0.21 * sin(_time * 2.3)
		parts.tail.rotation.x = 0.08 + 0.06 * sin(_time * 3.1)
	if _species == "sika_deer":
		var rate := _deer.raise_speed if action == &"flee" else _deer.lower_speed
		_rest = move_toward(_rest, float(action == &"graze"), delta * rate)
		parts.neck.position.y = _model.pivots.neck.y + bob
		parts.neck.rotation.x = _rest * (_deer.neck_angle + 0.034 * sin(5.2 * _time))
		head.position = _model.pivots.head - _model.pivots.neck
		head.rotation.x -= _deer.head_angle * _rest
		_flag = move_toward(_flag, float(action == &"flee"), delta * 5.0)
		parts.tail.rotation.x += _deer.tail_angle * _flag
	elif _species == "red_squirrel":
		_attention = move_toward(_attention, float(action == &"watch"), delta * 4.0)
		var hips := Vector3(0, 0.23, -0.14)
		parts.body.rotation.x = -0.9 * _attention
		parts.body.position += hips - parts.body.basis * hips
		head.position = parts.body.transform * _model.pivots.head
		head.rotation.y += 0.52 * sin(_time * 4.0) * _attention
		parts.tail.rotation.x -= 0.38 * _attention
	elif _species == "hen":
		_hen(delta, action, bob)
		return
	elif _species == "tortoise":
		_tortoise(delta, action)
		return
	elif _species == "raccoon":
		_groom(delta, action)


func _groom(delta: float, action: StringName) -> void:
	_rest = move_toward(_rest, float(action == &"groom"), delta * (7.0 if action == &"flee" else 3.4))
	var hips := Vector3(0, 0.31, -0.223)
	parts.body.rotation.x = -0.55 * _rest
	parts.body.position += hips - parts.body.basis * hips
	parts.head.position = parts.body.transform * _model.pivots.head
	parts.head.rotation.x += (0.48 + 0.08 * sin(_time * 13.0)) * _rest
	parts.tail.rotation.y += 0.52 * _rest


func _hen(delta: float, action: StringName, bob: float) -> void:
	_rest = move_toward(_rest, float(action == &"peck"), delta * 6.0)
	_flutter = move_toward(_flutter, float(action == &"flee"), delta * 6.0)
	var dip := 0.5 + 0.5 * sin(11.0 * _time)
	parts.head.rotation.x += _rest * lerpf(0.42, _peck_angle, dip * dip)
	parts.tail.rotation.x += 0.21 * _rest * dip
	for suffix in ["_l", "_r"]:
		var side := -1.0 if suffix == "_l" else 1.0
		var wing := parts["wing" + suffix]
		wing.position.y = _model.pivots["wing" + suffix].y + bob
		var flap := side * _flutter * (0.42 + 0.61 * sin(25.0 * _time))
		wing.rotation = Vector3(0, -side * _flutter * 1.1, flap)


func _tortoise(delta: float, action: StringName) -> void:
	_rest = move_toward(_rest, float(action == &"browse"), delta * 3.5)
	parts.body.position.y -= 0.042 * _curl
	parts.head.position = _model.pivots.head + Vector3(0, 0, -0.36 * _curl)
	parts.head.rotation.x += (0.34 + 0.075 * sin(_time * 6.0)) * _rest * (1.0 - _curl) - 0.63 * _curl
	parts.head.scale = Vector3.ONE * _head_size * (1.0 - 0.32 * _curl)
	parts.tail.position.z = _model.pivots.tail.z + 0.22 * _curl
