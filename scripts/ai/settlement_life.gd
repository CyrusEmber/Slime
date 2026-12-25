extends Node3D

## One coordinator per generated place. All report positions stay in this
## place's frame. The selector, memory and movement belong to each worker.
const Routine := preload("res://scripts/ai/human_routine.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const Rig := preload("res://scripts/gen/kingdom_motion.gd")
const Watch := preload("res://scripts/ai/settlement_watch.gd")
const WORKER_RADIUS := 0.26


class Worker extends "res://scripts/slime_forms/impact_target.gd":
	signal attacked(person: Worker)
	var ai := Selector.new()
	var lod := preload("res://scripts/ai/actor_lod.gd").new()
	var motion := Motion.new()
	var sign := Label3D.new()
	var caption := ""
	var encounter := Encounter.new()
	var rig: Rig.Worker
	var home: Vector3
	var seat: Vector3
	var focus: Vector3
	var facing := 0.0
	var chat := 0.0
	var partner: Worker
	var first := false
	var cooldown := 0.0
	var checking := 0.0
	var calling := 0.0
	var evacuated := 0.0
	var turn := 0.0
	var destination: Vector3
	var clock := 0.0
	var period := &"work"

	func water_hit(amount: int, direction: Vector3) -> void:
		impact_hit(amount, direction)

	func impact_hit(_amount: float, _direction: Vector3) -> void:
		attacked.emit(self)


var workers: Array[Worker] = []
var guard: Node3D
var _neighbors: Node3D
var _bag: Node3D
var _next_pair := 0.0
var _body_frame := -1
var _post_pending := false
var _seats_pending := true
var _landings: Array[Rect2] = []


static func install(host: Node3D, bag: Node3D, rigs: Array, neighbors: Node3D = null,
		landings: Array[Rect2] = []) -> void:
	if not bag or rigs.is_empty():
		return
	var life := new()
	life.name = "DailyLife"
	life._landings = landings
	host.add_child(life)
	life.setup(bag, rigs, neighbors)


func setup(bag: Node3D, rigs: Array, neighbors: Node3D) -> void:
	_bag = bag
	_neighbors = neighbors
	for rig in rigs:
		_add_worker(rig)
	_post_pending = not neighbors and workers.size() > 1 and is_equal_approx(global_basis.get_scale().x, 1.0)
	_bag.swallowed.connect(_eat)
	_bag.spat.connect(_spit)
	_bag.player.form_changed.connect(_body_changed)
	_body_changed(_bag.player.form_id, _bag.player.body)


func _add_worker(rig: Rig.Worker) -> void:
	var person := Worker.new()
	person.name = String(rig.role).capitalize() + str(workers.size())
	add_child(person)
	workers.append(person)
	person.add_child(person.lod)
	person.rig = rig
	person.position = rig.frame.origin
	person.home = person.position
	person.seat = person.home
	person.facing = rig.frame.basis.get_euler().y
	person.rotation.y = person.facing
	person.collision_layer = PhysicsLayers.TARGET
	person.collision_mask = PhysicsLayers.NONE
	person.monitoring = false
	var shape := CapsuleShape3D.new()
	shape.height = 1.58
	shape.radius = WORKER_RADIUS
	var box := CollisionShape3D.new()
	box.shape = shape
	box.position.y = 0.79
	person.add_child(box)
	person.add_solid(box, 4.0, &"wood")
	if rig.character:
		# Keep the den and kiln approach clear as before.
		person.set_solid(false)
	person.encounter.attach(person, Encounter.Kind.HUMAN, 1.35)
	person.attacked.connect(_threat)
	var sign := person.sign
	person.add_child(sign)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position.y = 1.99
	sign.font_size = 46
	sign.pixel_size = 0.0034
	sign.outline_size = 10
	sign.modulate = Color("ffcf7c")
	sign.visibility_range_end = 13.0
	person.ai.register(&"report", func(): return 100.0, _report.bind(person), func(): return person.calling > 0)
	person.ai.register(&"shelter", func(): return 90.0, _shelter.bind(person), func(): return person.evacuated > 0)
	person.ai.register(&"investigate", func(): return 70.0, _investigate.bind(person), func(): return person.checking > 0)
	person.ai.register(&"talk", func(): return 50.0, _talk.bind(person), func(): return person.chat > 0)
	for activity: StringName in [&"meal", &"rest", &"work"]:
		person.ai.register(activity, func(): return 10.0, _daily.bind(person), func(): return person.period == activity)


## Authored in the same site frame as the workers. A walkable patch can
## still be the only turn into a house, so keep it free of standing actors.
func _blocks_access(a: Vector3, b: Vector3) -> bool:
	var strip := Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs().grow(WORKER_RADIUS)
	for landing in _landings:
		if landing.intersects(strip, true):
			return true
	return false


func _choose_seats() -> void:
	_seats_pending = false
	for p in workers:
		if p.rig.character or p.rig.role == &"DRINK":
			continue
		for direction: Vector3 in [-p.basis.z, p.basis.x, -p.basis.x]:
			var seat := Routine.walkable(self, p.home, p.home + direction * 0.82)
			if not seat.is_finite() or _blocks_access(seat, seat):
				continue
			if not workers.any(func(other): return other != p and other.seat.distance_to(seat) < 0.85):
				p.seat = seat
				break


func _station() -> void:
	_post_pending = false
	for worker in workers:
		for direction: Vector3 in [Vector3.BACK, Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD]:
			var start := Routine.walkable(self, worker.home, worker.home + direction * 2.2)
			if not start.is_finite() or workers.any(func(p): return p.home.distance_to(start) < 1.1):
				continue
			var end := Routine.walkable(self, start, start + direction * 2.3)
			if not end.is_finite() or _blocks_access(start, end):
				continue
			guard = Watch.new()
			guard.name = "Watch"
			add_child(guard)
			guard.post(_bag.terrain.course.colony, [start, end])
			return


func _body_changed(_id: String, body: Node3D) -> void:
	_body_frame = Engine.get_physics_frames()
	body.landed.connect(_landed)


func _landed(speed: float) -> void:
	if speed > 3.0 and Engine.get_physics_frames() != _body_frame:
		noise(_bag.player.body.body_center(), 3.8)


func _eat(at: Vector3, _digested: bool) -> void:
	noise(at, 2.7)


func _spit(item: RigidBody3D) -> void:
	noise(item.global_position, 3.5)


func noise(at: Vector3, reach: float) -> void:
	for person in workers:
		if person.calling > 0 or person.evacuated > 0 or not person.can_process():
			continue
		if Routine.audible(person, at, reach):
			_end_chat(person)
			person.focus = to_local(at)
			person.checking = 3.6


func _threat(victim: Worker) -> void:
	var origin := victim.global_position + Vector3.UP * 1.25
	for person in workers:
		if person == victim or (person.can_process() and Routine.audible(person, origin, 5.5)):
			_end_chat(person)
			person.focus = victim.position
			person.checking = 0.0
			person.calling = 8.0


func _end_chat(person: Worker) -> void:
	if person.partner:
		person.partner.chat = 0
		person.partner.partner = null
		person.partner = null
	person.chat = 0


func _free(person: Worker) -> bool:
	return person.can_process() and person.cooldown <= 0 and person.calling <= 0 \
			and person.evacuated <= 0 and person.checking <= 0 and person.chat <= 0


func _meet() -> void:
	for i in workers.size():
		var a := workers[i]
		if not _free(a):
			continue
		for j in range(i + 1, workers.size()):
			var b := workers[j]
			if not _free(b) or not Routine.audible(a, b.global_position + Vector3.UP * 1.25, 3.6):
				continue
			a.partner = b
			b.partner = a
			a.first = true
			b.first = false
			for person in [a, b]:
				person.chat = 4.0
				person.cooldown = 48.0
			return


func _physics_process(delta: float) -> void:
	if _seats_pending:
		_choose_seats()
	if _post_pending:
		_station()
	var hour: float = _bag.terrain.weather.hour()
	_next_pair -= delta
	if _next_pair <= 0.0 and hour >= 13 and hour < 17:
		_meet()
		_next_pair = 5.0
	var center: Vector3 = _bag.player.body.body_center()
	for p in workers:
		if not p.can_process():
			continue
		p.clock += delta
		p.cooldown = maxf(0.0, p.cooldown - delta)
		p.period = Routine.period(fposmod(hour + 0.055 * (p.get_index() % 4), 24.0))
		if p.chat > 0 and (p.period != &"work" or not p.partner.can_process()):
			_end_chat(p)
		var quiet := p.calling <= 0 and p.checking <= 0 and p.evacuated <= 0 and p.chat <= 0
		var routine := quiet and p.ai.current == p.period and p.recoil.is_zero_approx()
		var reuse := not p.lod.begin(delta, center, not routine)
		p.rig.pose_interval = p.lod.pose_interval
		if p.rig.pose_sleeping and not p.lod.sleeping:
			p.rig.next_pose = 0.0
		p.rig.pose_sleeping = p.lod.sleeping
		if reuse and p.motion.phase == Motion.Phase.IDLE and p.rig.role != &"COURIER" \
				and is_equal_approx(p.rotation.y, p.facing) and p.walk_velocity.is_zero_approx():
			continue
		p.turn = p.facing
		var before := p.position
		if not reuse:
			p.caption = ""
			p.destination = p.position
			p.lod.decide(p.ai, delta)
			# Clearing the label before choosing the same caption queues a mesh rebuild every tick.
			if p.sign.text != p.caption:
				p.sign.text = p.caption
		elif p.rig.role == &"COURIER":
			_daily(delta, p)
		_move(p, delta)
		_pose(p, before, delta)


func _talk(delta: float, p: Worker) -> void:
	_look(p, p.partner.position)
	if p.first == (p.chat > 2.0):
		p.caption = tr("Busy today?") if p.first else tr("Since dawn!")
	p.chat = maxf(0.0, p.chat - delta)
	if p.chat <= 0:
		p.partner = null


func _look(p: Worker, point: Vector3) -> void:
	var offset := point - p.position
	if Vector2(offset.x, offset.z).length() > 0.01:
		p.turn = atan2(offset.x, offset.z)


func _daily(_delta: float, p: Worker) -> void:
	p.destination = p.home if p.period == &"work" else p.seat
	if p.period == &"meal":
		p.caption = tr("Meal break")
	elif p.period == &"rest":
		p.caption = tr("Zzz")
	elif p.rig.role == &"COURIER":
		var end := p.home + p.rig.frame.basis.z * Rig.STRIDE * Rig.STEPS
		p.destination = end if fmod(p.clock, 8.0) < 4.0 else p.home


func _investigate(delta: float, p: Worker) -> void:
	p.caption = "?"
	p.checking = maxf(0, p.checking - delta)
	_look(p, p.focus)
	if p.position.distance_to(p.focus) > 1.1:
		p.destination = p.home + (p.focus - p.home).slide(Vector3.UP).limit_length(1.8)


func _report(delta: float, p: Worker) -> void:
	p.calling = maxf(0.0, p.calling - delta)
	p.caption = tr("Guards!")
	if not guard and _neighbors:
		guard = _neighbors.guard
	if guard and not guard.people.is_empty():
		var listener: Node3D = guard.people[0].body
		_look(p, to_local(listener.global_position))
		if guard.alarm > 0 or guard.heard_call(guard.to_local(p.global_position), guard.to_local(to_global(p.focus))):
			p.calling = 0
		else:
			var gap := (to_local(listener.global_position) - p.position).slide(Vector3.UP)
			p.destination += gap.limit_length(maxf(0.0, gap.length() - 1.25))
	if p.calling <= 0:
		p.evacuated = 4.0


func _shelter(delta: float, p: Worker) -> void:
	p.caption = "!"
	p.evacuated = maxf(0, p.evacuated - delta)
	_look(p, p.focus)


func _move(p: Worker, delta: float) -> void:
	var offset := (p.destination - p.position).slide(Vector3.UP)
	var urgent := p.ai.current == &"report"
	var drive := p.motion.travel(p.ai.current, offset.length() > 0.04, 0.0 if urgent else 0.14, delta)
	if drive > 0.0:
		_look(p, p.destination)
	p.rotation.y = rotate_toward(p.rotation.y, p.turn, delta * 5.5)
	if drive <= 0 or not p.recoil.is_zero_approx() or p.rig.character:
		return
	var pace := 2.5 if urgent else 1.38
	var step := p.motion.stride(offset.length(), pace * drive * maxf(0, p.basis.z.dot(offset.normalized())), 8.0, delta)
	if step < 0.00001:
		return
	var goal := Routine.walkable(self, p.position, p.position + offset.normalized() * step)
	if goal.is_finite():
		p.position = goal
	else:
		p.motion.speed = 0.0


func _pose(p: Worker, before: Vector3, delta: float) -> void:
	var rig := p.rig
	p.walk_velocity = (p.position - before) / delta
	var distance := p.position.distance_to(before)
	rig.activity = p.ai.current
	rig.moving = distance > 0.00001
	rig.feet = 2.0 * Rig.STEP_TIME + fposmod(rig.feet + distance * Rig.STEP_TIME / Rig.STRIDE, 2.0 * Rig.STEP_TIME)
	p.encounter.visible = p.period != &"rest" or p.ai.current != &"rest"
	if rig.pose_sleeping:
		return
	var scale_factor := rig.frame.basis.get_scale()
	var pose := Transform3D(p.basis.scaled_local(scale_factor), p.position)
	if rig.activity == &"rest":
		pose.basis *= Basis(Vector3.RIGHT, 0.13)
	if rig.activity == &"talk" and not p.sign.text.is_empty():
		pose.basis *= Basis(Vector3.RIGHT, 0.045 * sin(p.clock * 5.0))
	rig.body = rig.frame.affine_inverse() * pose
	if rig.character:
		rig.character.rotation.y = p.rotation.y
