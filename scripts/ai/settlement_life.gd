extends Node3D

## One coordinator per generated place. All report positions stay in this
## place's frame. The selector, memory and movement belong to each worker.
const Routine := preload("res://scripts/ai/human_routine.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const ActorLOD := preload("res://scripts/ai/actor_lod.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const Rig := preload("res://scripts/gen/kingdom_motion.gd")
const PosePool := preload("res://scripts/activity/pose_pool.gd")
const Watch := preload("res://scripts/ai/settlement_watch.gd")
const WORKER_RADIUS := 0.26
const WORKER_HEIGHT := 1.58
const TURN_SPEED := 5.5
const ARRIVAL := 0.04
const NightRoute := preload("res://scripts/ai/night_route.gd")


class Worker extends "res://scripts/slime_forms/impact_target.gd":
	signal attacked(person: Worker)
	var ai := Selector.new()
	var lod := ActorLOD.new()
	var motion := Motion.new()
	var sign := preload("res://scripts/ui/overhead_text.gd").new()
	var caption := ""
	var encounter := Encounter.new()
	var rig: Rig.Worker
	var home: Vector3
	var seat: Vector3
	var night: NightRoute
	# Also marks the bedside anchor after reaching the end of the night route.
	var committed := Transform3D(Basis.IDENTITY, Vector3.INF)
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

	func surface_contacts(field: Node) -> void:
		if night and night.asleep:
			return
		if rig.character:
			for side in [-1, 1]:
				field.boot(rig.character.global_transform.translated_local(
						Vector3(side * Rig.STANCE, 0.08, 0.0)))
			return
		for boot in rig.boots:
			field.boot(get_parent_node_3d().global_transform * boot)

	func water_hit(amount: int, direction: Vector3) -> void:
		impact_hit(amount, direction)

	func impact_hit(_amount: float, _direction: Vector3) -> void:
		attacked.emit(self)


var workers: Array[Worker] = []
var guard: Node3D
var watch_route: NightRoute
var _housing := preload("res://scripts/ai/settlement_housing.gd").new()
var _navigation_folder := ""
var housing_ready := false
var reuse_rest := OS.get_environment("SLIME_WORKER_REST") != "0"
var reuse_stationary := OS.get_environment("SLIME_WORKER_COMMIT") != "0"
var _neighbors: Node3D
var _bag: Node3D
var _next_pair := 0.0
var _body_frame := -1
var _post_pending := false
var _seats_pending := true
var _poses: PosePool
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
	var service := preload("res://scripts/activity/runtime.gd").find(self)
	if service:
		_poses = service.poses
	_bag = bag
	_neighbors = neighbors
	for rig in rigs:
		_add_worker(rig)
	_post_pending = not neighbors and workers.size() > 1 and is_equal_approx(global_basis.get_scale().x, 1.0)
	var scheduler: Node = bag.terrain.get_node_or_null("WorldLoad")
	_navigation_folder = scheduler.cache_folder if scheduler else bag.terrain.get_meta(&"resident_cache_folder", "")
	if scheduler:
		scheduler.queue_setup(_prepare_site.bind(scheduler))
	else:
		_prepare_site.call_deferred(null)
	set_process(false)
	_bag.swallowed.connect(_eat)
	_bag.spat.connect(_spit)
	_bag.player.form_changed.connect(_body_changed)
	_body_changed(_bag.player.form_id, _bag.player.body)


func _add_worker(rig: Rig.Worker) -> void:
	var person := Worker.new()
	person.name = String(rig.role).capitalize() + str(workers.size())
	add_child(person)
	workers.append(person)
	preload("res://scripts/activity/runtime.gd").attach_actor(
			person, person.lod, [rig.role, rig.frame.origin], &"resident")
	person.rig = rig
	person.add_to_group(&"surface_walkers")
	person.position = rig.frame.origin
	person.home = person.position
	person.seat = person.home
	person.facing = rig.frame.basis.get_euler().y
	person.rotation.y = person.facing
	person.collision_layer = PhysicsLayers.TARGET
	person.collision_mask = PhysicsLayers.NONE
	person.monitoring = false
	var shape := CapsuleShape3D.new()
	shape.height = WORKER_HEIGHT
	shape.radius = WORKER_RADIUS
	var box := CollisionShape3D.new()
	box.shape = shape
	box.position.y = WORKER_HEIGHT * 0.5
	person.add_child(box)
	person.add_solid(box, 4.0, &"wood")
	if rig.character:
		# Keep the den and kiln approach clear as before.
		person.set_solid(false)
	person.encounter.attach(person, Encounter.Kind.HUMAN, 1.35)
	person.attacked.connect(_threat)
	var sign := person.sign
	person.add_child(sign)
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
			if watch_route:
				watch_route.lane.set_point_position(0, start)
				guard.night = watch_route
				guard.paired_watch = true
				guard.late_shift = true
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
			if _poses and not person.rig.character:
				_poses.assign(person.rig, PosePool.Priority.CRITICAL)
				person.rig.pose_sleeping = false
				person.rig.next_pose = 0.0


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


func _prepare_site(scheduler: Node) -> void:
	if _seats_pending:
		_choose_seats()
	if _post_pending:
		_station()

	_housing.setup(self, _navigation_folder)
	if scheduler:
		scheduler.queue_navigation(_finish_housing)
	else:
		set_process(true)


func _finish_housing() -> bool:
	housing_ready = _housing.poll()
	return housing_ready


func _process(_delta: float) -> void:
	if _finish_housing():
		set_process(false)


func _exit_tree() -> void:
	for person in workers:
		if is_instance_valid(person):
			_set_pose_sleeping(person.rig, false)
			if _poses:
				_poses.release(person.rig)
	_housing.close()


func _set_pose_sleeping(rig: Rig.Worker, sleeping: bool) -> void:
	if not sleeping:
		rig.next_pose = 0.0
	rig.pose_sleeping = sleeping
	if is_instance_valid(rig.character) and rig.character.has_method(&"set_pose_sleeping"):
		rig.character.set_pose_sleeping(sleeping)


func _physics_process(delta: float) -> void:
	var hour: float = _bag.terrain.weather.hour()
	_next_pair -= delta
	if _next_pair <= 0.0 and hour >= 13 and hour < 17:
		_meet()
		_next_pair = 5.0
	var center: Vector3 = _bag.player.body.body_center()
	var local_center := to_local(center)
	var view := Schedule.capture(get_viewport())
	# Four staggered starts span less than the shortest daily period.
	var period := Routine.period(fposmod(hour, 24.0))
	var staggered := period != Routine.period(fposmod(hour + 0.055 * 3, 24.0))
	for p in workers:
		if not p.can_process():
			if _poses and p.rig.detail:
				_poses.release(p.rig)
			continue
		p.clock += delta
		p.cooldown = maxf(0.0, p.cooldown - delta)
		p.period = Routine.period(fposmod(hour + 0.055 * (p.get_index() % 4), 24.0)) if staggered else period
		if p.chat > 0 and (p.period != &"work" or not p.partner.can_process()):
			_end_chat(p)
		var quiet := p.calling <= 0 and p.checking <= 0 and p.evacuated <= 0 and p.chat <= 0
		var routine := quiet and p.ai.current == p.period and p.recoil.is_zero_approx()
		var commuting := p.night != null and (p.night.along > 0 or p.period == &"rest")
		var mode := ActorLOD.Mode.ACTIVE if commuting else ActorLOD.Mode.PAUSABLE
		var reuse := not p.lod.begin(delta, center, not routine, view, mode)
		p.rig.pose_interval = p.lod.pose_interval
		var pose_changed := p.rig.pose_sleeping != p.lod.sleeping
		if pose_changed:
			_set_pose_sleeping(p.rig, p.lod.sleeping)
		if _poses and not p.rig.character:
			var rank := PosePool.Priority.NEAR - p.lod.visual_level if routine or p.lod.sleeping else PosePool.Priority.CRITICAL
			if rank != p.rig.priority or (not p.rig.detail and rank and p.rig.requested != _poses.generation):
				_poses.assign(p.rig, rank)
		if p.lod.level == Schedule.Level.DORMANT:
			p.walk_velocity = Vector3.ZERO
			continue
		if reuse:
			if commuting:
				# The first motionless step publishes zero velocity and the bed
				# hitbox. Preserve selection, recoil, wake and external movement.
				if reuse_rest and routine and p.night.asleep and p.period == &"rest" \
						and p.walk_velocity == Vector3.ZERO and p.transform == p.committed:
					continue
			elif p.motion.phase == Motion.Phase.IDLE and p.rig.role != &"COURIER" and p.walk_velocity.is_zero_approx():
				var yaw := p.rotation.y
				if is_equal_approx(yaw, p.facing):
					continue
				# Returning from bed can leave the same orientation a full turn
				# away. Only skip a turn if the value written to Node3D is identical.
				if reuse_rest and routine and p.walk_velocity == Vector3.ZERO \
						and (p.destination - p.position).slide(Vector3.UP).length() <= ARRIVAL:
					var next := p.rotation
					next.y = rotate_toward(yaw, p.facing, delta * TURN_SPEED)
					if next.y == yaw:
						continue
		p.turn = p.facing
		var before := p.position
		if not reuse:
			p.caption = ""
			p.destination = p.position
			# The four interrupt timers are clear and exactly one daily leaf
			# matches the period. Still run it for couriers and live captions.
			if routine:
				p.ai.reuse_once = true
			p.lod.decide(p.ai, delta)
			# Clearing the label before choosing the same caption queues a mesh rebuild every tick.
			if p.sign.text != p.caption:
				p.sign.text = p.caption
		elif p.rig.role == &"COURIER":
			_daily(delta, p)
		_move(p, delta, local_center)
		# Selection and movement still run. Publish the first stopped tick and
		# refresh the pose after visibility changes, even at the same position.
		if reuse_stationary and routine and not pose_changed and not p.rig.character \
				and not p.rig.moving and p.rig.activity == p.ai.current \
				and p.walk_velocity == Vector3.ZERO and p.position == before and p.transform == p.committed \
				and p._lying == (p.night != null and p.night.asleep):
			continue
		_commit_body(p, before, delta)
		_pose(p)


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
		if p.night and p.night.asleep:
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


## Wait before crossing the player's space. Always allow a step away.
func _crosses_player(p: Worker, offset: Vector3, local_center: Vector3) -> bool:
	var gap := local_center - p.position
	if gap.dot(offset) <= 0.0:
		return false
	var player = _bag.player
	var radius: float = player.body_radius(player.form_id, player.volume_ratio) / global_basis.x.length()
	if gap.y < -radius or gap.y > WORKER_HEIGHT + radius:
		return false
	var closest := Geometry3D.get_closest_point_to_segment(gap, Vector3.ZERO, offset)
	var clearance := WORKER_RADIUS + radius + 0.15
	return gap.slide(Vector3.UP).distance_squared_to(closest) < clearance * clearance


func _move(p: Worker, delta: float, local_center: Vector3) -> void:
	if p.night and (p.ai.current == &"rest" or p.night.along > 0):
		if p.recoil.is_zero_approx():
			if reuse_rest and p.night.asleep and p.ai.current == &"rest" and p.transform == p.committed:
				return
			p.night.advance(p, delta, p.ai.current == &"rest", 2.5 if p.calling > 0 else 1.38)
		return
	var offset := (p.destination - p.position).slide(Vector3.UP)
	if offset == Vector3.ZERO and p.motion.phase == Motion.Phase.IDLE and p.rotation.y == p.turn:
		return
	if offset.length_squared() > ARRIVAL * ARRIVAL and p.ai.current in [&"work", &"meal"] \
			and _crosses_player(p, offset, local_center):
		offset = Vector3.ZERO
		if p.rig.role == &"COURIER" and p.ai.current == &"work":
			# Resume the interrupted leg instead of reversing while waiting.
			p.clock -= delta
	var drive := p.motion.resident_drive(p.ai.current, offset.length() > ARRIVAL, delta)
	if drive > 0.0:
		_look(p, p.destination)
	p.rotation.y = rotate_toward(p.rotation.y, p.turn, delta * TURN_SPEED)
	if drive <= 0 or not p.recoil.is_zero_approx() or p.rig.character:
		return
	var step := p.motion.resident_stride(p.ai.current, offset.length(), drive,
			p.basis.z.dot(offset.normalized()), delta)
	if step < 0.00001:
		return
	var goal := Routine.walkable(self, p.position, p.position + offset.normalized() * step)
	if goal.is_finite():
		p.position = goal
	else:
		p.motion.speed = 0.0


func _commit_body(p: Worker, before: Vector3, delta: float) -> void:
	var rig := p.rig
	p.committed = p.transform
	p.walk_velocity = (p.position - before) / delta
	var distance := p.position.distance_to(before)
	rig.commit_travel(p.ai.current, distance)
	if p.night:
		p.encounter.visible = not p.night.asleep
		p.pose_hurtbox(p.night.asleep, p.night.bed)
		p.set_solid(not p.night.asleep and not p.rig.character)
		p.sign.position = p.transform.affine_inverse() * (p.night.bed * Vector3(0, 1.36, 0.4)) \
				if p.night.asleep else Vector3.UP * 1.99
	else:
		p.encounter.visible = p.period != &"rest" or p.ai.current != &"rest"


func _pose(p: Worker) -> void:
	var rig := p.rig
	if rig.pose_sleeping and not rig.character:
		return
	var scale_factor := rig.frame.basis.get_scale()
	var pose := Transform3D(p.basis.scaled_local(scale_factor), p.position)
	if p.night and p.night.asleep:
		pose = p.night.bed.scaled_local(scale_factor)
	if rig.activity == &"talk" and not p.sign.text.is_empty():
		pose.basis *= Basis(Vector3.RIGHT, 0.045 * sin(p.clock * 5.0))
	rig.body = rig.frame.affine_inverse() * pose
	if rig.character:
		rig.character.transform = pose
