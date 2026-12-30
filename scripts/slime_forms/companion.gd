extends Node3D

## Home companions share a tree but own their poses and movement.
const OilReaction := preload("res://scripts/slime_forms/oil_reaction.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const Sounds := preload("res://data/GameAudio.tres")

enum Mood { CURIOUS, HAPPY, SURPRISED, SQUISHED, CHEWING, CHILLY, COZY, ASLEEP }

const WAKE_SECONDS := 1.85
const CONTACT_SLOP := 0.01

var mood := Mood.CURIOUS
var birth_order := 0
var chill := 0.0
var warm_timer := 0.0
var fire: Node3D
var chewing := 0.0
var satiety := 0.0
var _newborn: float
var _grown: float
var _mouth: MeshInstance3D
var _smile: Array[MeshInstance3D] = []
var _cheeks: Array[MeshInstance3D] = []
var volume: float
var adult := false:
	set(value):
		adult = value
		thermal.cold_limit = -INF if adult else 8.0
var shell: MeshInstance3D
var oil_reaction: OilReaction
var blaze: AudioStreamPlayer3D
var brain: BTPlayer
var lod := preload("res://scripts/ai/actor_lod.gd").new()
var ai: Selector
var locomotion := Motion.new()
var motor: RefCounted
var _grounded_step := false
var ground_y := -INF
var encounter := Encounter.new()
var thermal := preload("res://scripts/ai/thermal_response.gd").new()
var _body := Node3D.new()
var eager := true
var _eyes: Array[MeshInstance3D] = []
var _glints: Array[MeshInstance3D] = []
var _time := 0.0
var _radius: float
var _bounce := 0.0
var _greeting_hop := 0.0


func setup(center: Vector3, initial: float, index: int, grown: float) -> void:
	preload("res://scripts/activity/runtime.gd").attach_actor(
			self, lod, ["companion", index], &"companion")
	encounter.attach(self, Encounter.Kind.SLIME, 0.0)
	add_to_group(&"surface_walkers")
	_newborn = initial
	_grown = grown
	birth_order = index
	_time = index * 1.17
	position = center
	add_child(_body)
	blaze = Sounds.voice(_body, "Blaze", "blaze")
	var gel: Color = [Color("78bfeb"), Color("86d6cd"), Color("a7d9fa")][index % 3]
	# Only the outer gel fills hundreds of pixels in close views.
	shell = _ball(Vector3.ZERO, 1.0, gel, 96)
	var mat := shell.material_override as StandardMaterial3D
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(gel, 0.78)
	mat.rim_enabled = true
	mat.rim = 0.28
	var core := _ball(Vector3(0, -0.42, 0), 0.215, Color("ffb36a"))
	core.name = "LifeCore"
	var light := core.material_override as StandardMaterial3D
	light.emission_enabled = true
	light.emission = Color("ffb36a")
	for side in [-1.0, 1.0]:
		var eye := _ball(Vector3(side * 0.34, 0.19, 0.911), 0.11, Color("172f39"))
		_eyes.append(eye)
		eye.scale.y = 1.52
		_glints.append(_ball(eye.position + Vector3(-0.015, 0.06, 0.081), 0.033, Color.WHITE))
		var cheek := _ball(Vector3(0.54 * side, 0.01, 0.84), 0.10, Color("eb9898"))
		_cheeks.append(cheek)
		cheek.scale.y = 0.52
	_mouth = _ball(Vector3(0, 0.0, 1.0), 0.087, Color("172f39"))
	for i in range(-2, 3):
		var piece := _ball(Vector3(i * 0.055, -0.035 + i * i * 0.017, 0.995), 0.041, Color("172f39"))
		_smile.append(piece)
	_expression(Mood.CURIOUS)
	eager = index != 1
	thermal.fire_margin = 0.0 if eager else 0.15
	volume = initial
	grow(0.0)
	_body.scale = Vector3.ONE * _radius * 0.84


func _ball(at: Vector3, radius: float, color: Color, segments := 20) -> MeshInstance3D:
	var ball := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = segments >> 1
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.19
	ball.mesh = mesh
	ball.material_override = material
	ball.position = at
	_body.add_child(ball)
	return ball


func surface_contacts(field: Node) -> void:
	# Nursery jumps move the root, greeting hops move its child. Neither is the floor.
	# Project the ellipsoid onto world up, including the tilt of a sleeping child.
	var down := _body.global_basis.transposed().y.length()
	var bottom := _body.global_position - Vector3.UP * down
	var planted := absf(bottom.y - ground_y) <= CONTACT_SLOP
	# Keep tracking a lifted foot so landing is a single new contact.
	field.stamp(bottom, _body.global_basis.x.length() * 1.55, 1.0 if planted else 0.0, field.Shape.SLIME)


## Advance before diner selection, independent of decision and pose rates.
func advance_hunger(delta: float) -> void:
	chewing = maxf(0.0, chewing - delta)
	satiety = maxf(0.0, satiety - delta)


func finish_bite(more: bool) -> void:
	chewing = 0.18 if more else 0.72
	if not more:
		satiety = 10.0


func grow(amount: float) -> void:
	volume += amount
	# Burn loss can reduce volume after maturity without making the adult a diner again.
	adult = adult or volume >= _grown
	var maturity := smoothstep(_newborn, _grown, volume)
	_radius = 0.5 * pow(volume, 1.0 / 3.0) * lerpf(0.6, 1.0, maturity)
	bounce()


func bounce() -> void:
	_bounce = 0.28


func greet_visitor(delta: float) -> void:
	if not encounter.interested() or thermal.ai.current != &"normal":
		return
	if encounter.answer():
		_greeting_hop = 0.28
	_greeting_hop = maxf(0.0, _greeting_hop - delta)
	_body.position.y = maxf(_body.position.y, _greeting_hop * (0.28 - _greeting_hop) * 8.0)
	var offset := encounter.target.global_position - global_position
	rotation.y = rotate_toward(rotation.y, atan2(offset.x, offset.z), delta * 6.0)
	_expression(Mood.HAPPY)


func tend_den(bowl: Vector3, delta: float) -> void:
	var target := bowl + Vector3(-0.42, _radius * 0.84 - 0.12, 0)
	_move(target, 1.75, delta)
	if chewing > 0.0:
		rotation.y = lerp_angle(rotation.y, PI * 0.5, minf(1.0, delta * 9.0))
		_body.position.y += 0.022 * sin(chewing * 24.0)
		_expression(Mood.CHEWING)


func forage(ground: Vector3, speed: float, delta: float) -> bool:
	var target := ground + Vector3.UP * (_radius * 0.84)
	_move(target, speed, delta)
	return position.is_equal_approx(target)


static func sleep_stretch(seconds: float) -> float:
	# A short inhale and a longer release, keeping the cheeks off the ground.
	var phase := fmod(seconds, 2.5)
	var breath := smoothstep(0.0, 0.95, phase) - smoothstep(0.95, 2.5, phase)
	return lerpf(0.79, 0.73 + 0.065 * breath, smoothstep(0.0, 0.72, seconds))


static func wake_stretch(nap: float, seconds: float) -> float:
	var gather := smoothstep(0.62, 0.87, seconds)
	var rise := smoothstep(0.87, 1.27, seconds)
	var relax := smoothstep(1.38, 1.75, seconds)
	return lerpf(sleep_stretch(nap), 0.70, gather) + 0.45 * rise - 0.33 * relax


static func wake_mood(seconds: float) -> Mood:
	return Mood.HAPPY if seconds >= 1.55 else Mood.COZY


func pose(feet: Vector3, stretch: float, face: Vector3, delta: float, emotion := Mood.CURIOUS) -> void:
	_time += delta
	_body.position = Vector3.ZERO
	var tilt := 0.0
	if emotion == Mood.ASLEEP:
		tilt = -0.09 if birth_order % 2 == 0 else 0.09
	_body.rotation.z = lerpf(_body.rotation.z, tilt, 1.0 - exp(-delta * 5.0))
	_body.scale = Vector3(1.0 / sqrt(stretch), stretch, 1.0 / sqrt(stretch)) * _radius
	position = feet + Vector3.UP * _body.scale.y
	if Vector2(face.x, face.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(face.x, face.z), minf(1, delta * 8))
	_expression(emotion)


func turn_in_sleep(seconds: float) -> void:
	# Shift onto one cheek, rock past the resting angle and settle on the other.
	var turn := smoothstep(0.12, 0.64, seconds)
	var curl := turn - smoothstep(0.64, 1.06, seconds)
	var tilt := lerpf(0.09, -0.22, turn) - 0.48 * curl
	_body.rotation.z = tilt
	var axes := _body.scale
	var support := Vector2(axes.x * sin(tilt), axes.y * cos(tilt)).length()
	position += basis.x * _radius * 0.53 * curl
	position.y += support - axes.y


func wake_face(seconds: float) -> void:
	if not lod.pose_due:
		return
	# The second blink opens a little wider before the stretch.
	var first := smoothstep(0.0, 0.18, seconds) - smoothstep(0.22, 0.32, seconds)
	var second := smoothstep(0.34, 0.51, seconds) - smoothstep(0.58, 0.71, seconds)
	var openness := 0.31 * first + 0.53 * second + smoothstep(1.45, 1.76, seconds)
	for i in _eyes.size():
		_eyes[i].scale.y = lerpf(0.19, 1.52, openness)
		_glints[i].visible = openness > 0.65
	var yawn := smoothstep(0.82, 1.13, seconds) - smoothstep(1.32, 1.54, seconds)
	_mouth.visible = yawn > 0.05
	_mouth.scale = Vector3(0.86, 1.32 * yawn, 1.0)
	for piece in _smile:
		piece.visible = not _mouth.visible


func _expression(emotion: Mood) -> void:
	mood = emotion
	if not lod.pose_due:
		return
	var smiling := mood in [Mood.HAPPY, Mood.COZY, Mood.ASLEEP]
	var closed := mood in [Mood.COZY, Mood.SQUISHED, Mood.ASLEEP] or fmod(_time, 3.7) < 0.09
	var bite := absf(sin(chewing * 16.0)) if mood == Mood.CHEWING else 0.0
	var delighted := mood in [Mood.HAPPY, Mood.COZY]
	for i in _eyes.size():
		var side := -1.0 if i == 0 else 1.0
		_eyes[i].scale.y = 0.19 if closed else (1.85 if mood == Mood.SURPRISED else 1.52)
		_eyes[i].rotation.z = side * (0.38 if mood == Mood.SQUISHED else -0.32 if delighted else 0.0)
		_glints[i].visible = not closed
		_cheeks[i].scale = Vector3(1.0 + bite * 0.5, 0.78 if delighted else 0.52 + bite * 0.38, 1.0)
	_mouth.visible = not smiling
	_mouth.scale = Vector3(1.0, 0.66, 1.0)
	match mood:
		Mood.SURPRISED:
			_mouth.scale = Vector3(1.12, 1.48, 1.0)
		Mood.SQUISHED:
			_mouth.scale = Vector3(1.55, 0.32, 1.0)
		Mood.CHEWING:
			_mouth.scale.y = 0.28 + bite * 1.1
		Mood.CHILLY:
			_mouth.scale = Vector3(1.18, 0.48 + 0.28 * sin(_time * 36.0), 1.0)
	for piece in _smile:
		piece.visible = smiling


func step_ai(delta: float, center := Vector3.INF, roaming := false, view: Schedule.View = null) -> void:
	_grounded_step = false
	var decide := lod.begin(delta, center, not roaming or ai.current != &"Roam", view)
	lod.tick_tree(brain, ai, delta, decide)
	# Blocked paths, rides, stack jumps and handoffs own their pose this tick.
	if not _grounded_step:
		locomotion.cancel()


## Keep the checked route and the slime's own turn and stretch. Only budget distance.
func ground_step(at: Vector3, goal: Vector3, pace: float, delta: float) -> Vector3:
	_grounded_step = true
	var action := ai.current if ai else &""
	# Hungry juveniles spring toward a meal promptly, even from the far play pad.
	var preparation := 0.05 if action == &"Eat" else 0.10
	if action == &"Escape":
		preparation = 0.0
	var distance := at.distance_to(goal)
	var drive := locomotion.travel(action, distance > 0.00001, preparation, delta)
	var acceleration := pace / maxf(preparation, 1.0 / 24.0)
	var step := locomotion.stride(distance, pace * drive, acceleration, delta)
	if step >= distance or distance <= 0.00001:
		locomotion.speed = 0.0
		if locomotion.phase in [Motion.Phase.PREPARE, Motion.Phase.ACTIVE]:
			locomotion.recover(0.18)
		return goal
	return at.move_toward(goal, step)


func _move(target: Vector3, speed: float, delta: float) -> void:
	move_pose(ground_step(position, target, speed, delta), target, delta)


func move_pose(next: Vector3, target: Vector3, delta: float) -> void:
	_time += delta
	_expression(Mood.CURIOUS)
	var direction := target - position
	var moving := direction.length() > 0.045
	position = next
	if moving and Vector2(direction.x, direction.z).length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(1, delta * 9))
	elif not moving:
		var camera_dir := get_viewport().get_camera_3d().global_position - position
		rotation.y = lerp_angle(rotation.y, atan2(camera_dir.x, camera_dir.z), minf(1, delta * 3))
	var wave := absf(sin(_time * 8.0)) * smoothstep(0.0, 0.6, locomotion.speed)
	_bounce = maxf(0.0, _bounce - delta)
	var stretch := 0.84 + 0.05 * sin(_time * 3.2) + 0.12 * wave
	_body.position.x = 0.0
	_body.position.y = 0.065 * wave + _bounce * (0.28 - _bounce) * 8.0
	_body.basis = Basis.from_scale(Vector3(1.0 / sqrt(stretch), stretch, 1.0 / sqrt(stretch)) * _radius)
