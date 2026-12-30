extends Node3D

## Residents keep their own activity clocks between shared games.
enum Game { FREE, GATHER, TOWER }
enum Activity { WANDER, BALL, NAP, BOUNCE, CUDDLE, LEAP, RIDE, DOWN, STACK, DAZED, SOCIAL }

const HeadPlay := preload("res://scripts/slime_forms/head_play.gd")
const Companion := preload("res://scripts/slime_forms/companion.gd")
const FLIGHT := 0.72
const INTERVAL := 1.05
const HOLD := 2.1
const FIRE_RANGE := 6.0
const PLAY_OFFSET := Vector3(-1.65, 0, 0.84)
const Mood := Companion.Mood


class Intent:
	var activity := Activity.WANDER
	var time := 0.0
	var duration := 0.0
	var feet := Vector3.ZERO
	var goal := Vector3.ZERO
	var start := Vector3.ZERO
	var settled := 0.0
	var on_mat := false
	var turn_at := INF
	var energy := 1.0
	var affection := 0.0
	var choices := 0
	var retried := false
	var ride: HeadPlay
	var playmate: Companion
	var rng := RandomNumberGenerator.new()

	## Only current participants spend or recover energy. Select before advancing.
	func advance(child: Companion, delta: float) -> void:
		time += delta
		affection = minf(1.0, affection + delta * (0.08 if child.eager else 0.055))
		if (activity == Activity.NAP and settled > 0.0) or (ride and ride.asleep) \
				or (activity == Activity.SOCIAL and child.mood == Mood.ASLEEP):
			energy = minf(1.0, energy + delta * 0.3)
		else:
			energy = maxf(0.0, energy - delta * (0.045 if child.eager else 0.07))


var group: Array[Companion] = []
var social := preload("res://scripts/slime_forms/home_social.gd").new()
var game := Game.FREE
var elapsed := 0.0
var toy: MeshInstance3D
var visitor: Companion
var minds: Dictionary[Companion, Intent] = {}
var _stack: Array[Companion] = []
var _invite_in := 6.2
var _round := 0
var _center: Vector3
var _pad := {}
var _mat := {}
var _away_time := 0.0
var _greeting := false
var _leader: Vector3
var _body: Node3D
var _mass_per_volume: float
var _safe := false
var _den: Vector3
var _ball_ready := false
var _visit_pause := 0.0


func prepare(family: Node3D, delta: float, temperature: float) -> void:
	_den = family._den
	_center = _den + PLAY_OFFSET
	if family.garden:
		_pad = family.garden.sites.nearest(["spring_pad"], _den, 6.0)
		_mat = family.garden.sites.nearest(["nap_mat"], _den, 6.0)
	# An unattended nursery has no visitor to greet, ride or follow.
	_body = family.player.body if family.player else null
	if _body:
		_mass_per_volume = family.player.profiles.primitive.body.mass_kg
	_leader = _body.body_center() if _body else _den
	var distance := _leader.distance_to(_den) if _body else INF
	_safe = _body != null and distance <= 2.65 and family.player.form_id != "fire" and not family.resources.oil_reaction.burning
	_visit_pause = maxf(0.0, _visit_pause - delta)
	var returned := _away_time >= 0.12 and distance < 2.5
	if distance > 6.0:
		_away_time += delta
		_greeting = false
	elif distance < 2.5:
		_greeting = _greeting or returned
		_away_time = 0.0
	var previous := group
	group = []
	for child: Companion in family.residents:
		if not family.in_nursery(child):
			child.fire = null
			continue
		_check_cold(child, family, temperature, delta)
		if child.fire == null:
			group.append(child)
	for child in previous:
		if child not in group:
			if child == visitor:
				visitor = null
			if child in _stack:
				_end_stack()
			# Meals and warming pause play without resetting preferences or fatigue.
			_start(minds[child], Activity.WANDER, 0.0)
	for child in group:
		if child not in previous:
			if not minds.has(child):
				var fresh := Intent.new()
				fresh.rng.seed = 9137 + 73 * child.birth_order
				fresh.affection = 0.25 * child.birth_order
				minds[child] = fresh
			var mind := minds[child]
			mind.feet = _feet_of(child)
			if mind.choices == 0 and child.birth_order == 2 and not _safe:
				# The new body can report an empty sample for a tick after splitting.
				_start(mind, Activity.WANDER, 0.18)
				mind.goal = _den + Vector3.LEFT * 0.7
				mind.affection = 1.0
			else:
				_choose(child, mind)
		minds[child].advance(child, delta)
	if returned and _safe and social.kind != social.Kind.NONE:
		social.release(self)
	if _greeting and _safe and visitor == null:
		var nearest: Companion
		for child in group:
			if child.adult or minds[child].activity in [Activity.STACK, Activity.NAP, Activity.DOWN]:
				continue
			if nearest == null or child.position.distance_to(_leader) < nearest.position.distance_to(_leader):
				nearest = child
		if nearest != null:
			_start_visit(nearest)
		elif family.all_grown():
			_greeting = false
	if is_instance_valid(toy) and not _busy(Activity.BALL):
		toy.position = toy.position.move_toward(_center + Vector3(-0.95, toy.scale.y, 0.85), delta * 2.0)
	_coordinate_stack(delta)
	social.prepare(self, family, returned, delta)


func _feet_of(child: Companion) -> Vector3:
	return child.position - Vector3.UP * child._body.scale.y


func _busy(activity: Activity) -> bool:
	for child in group:
		if minds.has(child) and minds[child].activity == activity:
			return true
	return false


func _start(mind: Intent, activity: Activity, duration: float) -> void:
	mind.activity = activity
	mind.ride = null
	mind.time = 0.0
	mind.settled = 0.0
	mind.on_mat = false
	mind.turn_at = INF
	mind.duration = duration
	mind.start = mind.feet
	mind.playmate = null


func _start_visit(child: Companion) -> void:
	visitor = child
	_greeting = false
	var mind := minds[child]
	mind.retried = false
	mind.affection = 0.0
	_start(mind, Activity.CUDDLE, 3.2)


func _choose(child: Companion, mind: Intent) -> void:
	var first := mind.choices == 0
	mind.choices += 1
	var rng := mind.rng
	var can_visit := _safe and visitor == null and _visit_pause <= 0.0 and not child.adult
	if can_visit and ((first and child.birth_order == 2) or mind.affection >= 0.84):
		_start_visit(child)
	elif (first and not child.eager) or mind.energy < 0.26:
		_start(mind, Activity.NAP, rng.randf_range(3.3, 4.6))
		mind.on_mat = not _mat.is_empty()
		if mind.on_mat and not child.eager and rng.randf() >= 2.0 / 3.0:
			mind.turn_at = mind.duration
			mind.duration += 3.2
		var bed: Vector3 = _center + Vector3(-0.86, 0, 0.32) if _mat.is_empty() else _mat.at + Vector3.UP * 0.09
		mind.goal = bed + Vector3.RIGHT.rotated(Vector3.UP, child.birth_order * TAU / 3) * 0.31
	elif not _pad.is_empty() and not _busy(Activity.BOUNCE) and mind.activity != Activity.BOUNCE:
		_start(mind, Activity.BOUNCE, rng.randf_range(1.6, 2.65))
		mind.goal = _pad.at + Vector3.UP * 0.16
	elif not _busy(Activity.BALL) and (first or rng.randf() < 0.56):
		_start(mind, Activity.BALL, rng.randf_range(3.4, 5.2))
	else:
		_start(mind, Activity.WANDER, rng.randf_range(1.3, 3.2))
		mind.goal = _center + Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(0.62, 1.2)
		if child.eager and rng.randf() < 0.5:
			for peer in group:
				if peer != child and minds.has(peer) and minds[peer].activity == Activity.BALL:
					mind.playmate = peer
					break


func _coordinate_stack(delta: float) -> void:
	elapsed += delta
	if game == Game.FREE:
		if group.size() < 2:
			return
		_invite_in -= delta
		if _invite_in > 0.0 or (_greeting and _safe):
			return
		for child in group:
			if minds[child].activity in [Activity.WANDER, Activity.BALL] and minds[child].energy > 0.18:
				_stack.append(child)
		if _stack.size() < 2 or (_round == 0 and _stack.size() < group.size() and _invite_in > -1.5):
			_stack.clear()
			return
		for child in _stack:
			_start(minds[child], Activity.STACK, 0.0)
		elapsed = 0.0
		game = Game.GATHER
	elif game == Game.GATHER:
		if elapsed > 0.4 and _in_place():
			game = Game.TOWER
			elapsed = 0.0
		elif elapsed > 4.0:
			_end_stack()
	elif elapsed >= _last_landing() + HOLD + (_stack.size() - 1) * 0.85:
		_end_stack()


func _end_stack() -> void:
	for child in _stack:
		minds[child].feet = _feet_of(child)
		_start(minds[child], Activity.WANDER, 0.0)
	_stack.clear()
	game = Game.FREE
	_round += 1
	_invite_in = 13.0 + 3.0 * sin(float(_round))


func _check_cold(child: Companion, family: Node3D, temperature: float, delta: float) -> void:
	if child.adult:
		child.fire = null
		child.chill = 0.0
		return
	child.warm_timer = maxf(0.0, child.warm_timer - delta)
	if child.thermal.ai.current != &"seek_warmth" or child.warm_timer > 0.0:
		child.fire = null
		child.chill = maxf(0.0, child.chill - delta * 1.5)
		return
	# Separate thresholds keep siblings from running off at the same instant.
	var delay := 1.35 + child.birth_order * 0.38
	if child.fire != null and child.fire.lit:
		return
	child.fire = null
	child.chill = minf(1.0, child.chill + delta * clampf((12.0 - temperature) / 12.0, 0.35, 1.5) / delay)
	if child.chill < 1.0 or not family.campfire:
		return
	var closest := INF
	var fires: Array[Node3D] = [family.campfire]
	for site in family.garden.sites.placed:
		if site.id == "campfire" and site.at.distance_to(family._den) <= FIRE_RANGE:
			fires.append(site.node)
	for fire in fires:
		var distance := child.position.distance_to(fire.global_position)
		if fire.lit and distance < closest:
			closest = distance
			child.fire = fire


func _warm(child: Companion, delta: float) -> void:
	# Sit on the side opposite the sparks. Each sibling has a separate seat.
	var fire := child.fire
	var center := fire.global_position
	var seat := center + Vector3.LEFT.rotated(Vector3.UP, (child.birth_order - 1) * 0.83) * 1.19
	var feet := child.position - Vector3.UP * child._body.scale.y
	var offset := feet - center
	offset.y = 0.0
	var step := child.ground_step(feet, seat, 2.2, delta)
	var flat := step - center
	flat.y = 0.0
	var clearance: float = child._radius + fire.FLAME_RADIUS + 0.17
	if flat.length() < clearance:
		# Walk around the rim instead of cutting through the flame.
		var radial := offset.normalized() if offset.length() > 0.01 else Vector3.LEFT
		var turn := radial.signed_angle_to((seat - center).normalized(), Vector3.UP)
		step = center + radial.rotated(Vector3.UP, clampf(turn, -delta * 3.0, delta * 3.0)) * clearance
	var resting: bool = step.distance_to(seat) < 0.06 and fire.warm_at(child.position)
	if resting:
		child.chill = maxf(0.0, child.chill - delta / (3.0 + child.birth_order * 0.4))
		var breath := sin(child._time * 3.4)
		child.pose(step, 0.69 + 0.045 * breath, center - step, delta, Mood.COZY)
		if child.chill <= 0.0:
			child.warm_timer = 16.0 + child.birth_order * 2.0
			child.fire = null
	else:
		child.pose(step, 0.84 + 0.1 * sin(child._time * 15.0), seat - feet, delta, Mood.CHILLY)
		child._body.position.x = 0.012 * sin(child._time * 39.0)


func _slot(i: int) -> Vector3:
	var side := -1.0 if i == 1 else (1.0 if i == 2 else 0.0)
	var angle := sin(_round * 2.4) * 0.42
	return _center + Vector3.RIGHT.rotated(Vector3.UP, angle) * side * 1.06


func _in_place() -> bool:
	for i in _stack.size():
		var feet := _stack[i].position - Vector3.UP * _stack[i]._body.scale.y
		if feet.distance_to(_slot(i)) > 0.05:
			return false
	return true


func _last_landing() -> float:
	return (_stack.size() - 2) * INTERVAL + FLIGHT + 0.25


func _release(i: int) -> float:
	return _last_landing() + HOLD + (_stack.size() - 1 - i) * 0.85


func _tower(child: Companion, i: int, delta: float) -> void:
	var feet := _slot(i)
	var stretch := 0.84 + 0.025 * sin(elapsed * 5.0 + i)
	var face := get_viewport().get_camera_3d().global_position - feet
	var emotion := Mood.HAPPY
	var launch := 0.25 + (i - 1) * INTERVAL
	var down := _release(i)
	if i > 0:
		var base := _stack[i - 1]
		var head := base.position + Vector3.UP * base._body.scale.y
		head.x += minf(0.044, base._radius * 0.13) * sin(elapsed * 4.7 + i) * i
		var leaving := elapsed >= down
		var t := clampf((elapsed - (down if leaving else launch)) / FLIGHT, 0.0, 1.0)
		var across := smoothstep(0.0, 1.0, t)
		feet = feet.lerp(head, 1.0 - across if leaving else across)
		# Ballistic vertical motion, slowing horizontally at head contact.
		feet.y = lerpf(_center.y, head.y, 1.0 - t if leaving else t)
		feet.y += 4.0 * t * (1.0 - t) * (0.72 + 0.25 * i)
		if elapsed < launch:
			face = head - feet
			emotion = Mood.CURIOUS
		elif t > 0.0 and t < 1.0:
			emotion = Mood.SURPRISED
		elif elapsed - launch - FLIGHT < 0.17 or elapsed - down - FLIGHT < 0.17 and leaving:
			emotion = Mood.SQUISHED
		stretch += 0.24 * sin(PI * t)
		for start in [launch, down]:
			stretch -= 0.23 * _pulse(elapsed - start + 0.1, 0.12)
			stretch -= 0.22 * _pulse(elapsed - start - FLIGHT - 0.045, 0.12)
	for level in range(i + 1, _stack.size()):
		var impact := elapsed - (0.25 + (level - 1) * INTERVAL + FLIGHT)
		var weight := smoothstep(-0.07, 0.06, impact) * (1.0 - smoothstep(-0.05, 0.18, elapsed - _release(level)))
		if weight > 0.4 and impact < 0.29:
			emotion = Mood.SQUISHED
		stretch -= weight * (0.085 + 0.13 * _pulse(impact - 0.055, 0.13))
	child.pose(feet, maxf(0.48, stretch), face, delta, emotion)


func _pulse(t: float, width: float) -> float:
	return maxf(0.0, 1.0 - absf(t) / width)


func play(child: Companion, delta: float) -> void:
	if child.fire != null:
		_warm(child, delta)
		return
	if not minds.has(child):
		return
	var mind := minds[child]
	if mind.activity == Activity.SOCIAL:
		social.play(self, child, delta)
		return
	if child == visitor:
		_visit(child, mind, delta)
		return
	if mind.activity == Activity.STACK:
		var level := _stack.find(child)
		if game == Game.TOWER:
			_tower(child, level, delta)
			return
		mind.goal = _slot(level)
	if mind.activity == Activity.BALL:
		_play_ball(child, mind, delta)
	if mind.playmate != null:
		if not minds.has(mind.playmate) or minds[mind.playmate].activity != Activity.BALL:
			mind.playmate = null
		else:
			var peer := minds[mind.playmate].feet
			var gap := child._radius + mind.playmate._radius + 0.28
			mind.goal = peer + (mind.feet - peer).normalized() * gap
	var direction := mind.goal - mind.feet
	var distance := direction.length()
	var resting := mind.activity == Activity.NAP and distance < 0.07
	var bouncing := mind.activity == Activity.BOUNCE and distance < 0.1
	if resting or bouncing:
		mind.settled += delta
	if resting and mind.on_mat:
		_mat_nap(child, mind, delta)
		return
	var speed := 2.55 if child.eager else 2.1
	mind.feet = child.ground_step(mind.feet, mind.goal, speed, delta)
	var wave := absf(sin(child._time * (8.3 if child.eager else 6.8)))
	var lift := minf(distance * 2.0, 1.0)
	var stretch := 0.84 + 0.035 * sin(child._time * 4.0) + (wave - 0.5) * lift * 0.29
	var feet := mind.feet + Vector3.UP * wave * lift * 0.13
	var emotion := Mood.CURIOUS
	if resting:
		stretch = Companion.sleep_stretch(mind.settled)
		direction = get_viewport().get_camera_3d().global_position - feet
		emotion = Mood.ASLEEP
	elif child.chill > 0.72:
		emotion = Mood.CHILLY
	elif bouncing:
		feet.y += 0.8 * wave
		emotion = Mood.SURPRISED if wave > 0.5 else Mood.HAPPY
	elif mind.activity == Activity.BALL:
		direction = toy.position - feet
		emotion = Mood.HAPPY if _ball_ready else Mood.CURIOUS
	elif distance < 0.12:
		direction = _leader - feet
		if group.size() > 1 and not child.eager:
			direction = group[(group.find(child) + 1) % group.size()].position - feet
	child.pose(feet, stretch, direction, delta, emotion)
	if mind.activity == Activity.WANDER and distance < 0.12 and emotion == Mood.CURIOUS:
		child.greet_visitor(delta)
	if emotion == Mood.CHILLY:
		child._body.position.x = 0.012 * sin(child._time * 39.0)
	if mind.activity == Activity.STACK:
		return
	var progress := mind.settled if mind.activity in [Activity.NAP, Activity.BOUNCE] else mind.time
	if progress >= mind.duration:
		_choose(child, mind)


func _mat_nap(child: Companion, mind: Intent, delta: float) -> void:
	mind.feet = child.ground_step(mind.feet, mind.goal, 2.1, delta)
	var face := get_viewport().get_camera_3d().global_position - mind.feet
	var wake := mind.settled - mind.duration
	if wake < 0.0:
		child.pose(mind.feet, Companion.sleep_stretch(mind.settled), face, delta, Mood.ASLEEP)
		if mind.settled >= mind.turn_at:
			child.turn_in_sleep(mind.settled - mind.turn_at)
		return
	child.pose(mind.feet, Companion.wake_stretch(mind.duration, wake), face, delta, Companion.wake_mood(wake))
	child.wake_face(wake)
	if wake >= Companion.WAKE_SECONDS:
		_choose(child, mind)


func _play_ball(child: Companion, mind: Intent, delta: float) -> void:
	var t := mind.time
	mind.goal = _center + Vector3(0.46 * cos(t * 2.7), 0, -0.34)
	if not is_instance_valid(toy):
		toy = _blob(self, Vector3.ZERO, Vector3.ONE, Color("ffb36a"))
		toy.name = "GelBall"
	if not _ball_ready:
		var size := 0.125 * smoothstep(0.0, 1.0, t)
		toy.scale = Vector3.ONE * maxf(0.001, size)
		toy.position = child.position.move_toward(_center + Vector3.UP * size, child._radius + size)
		_ball_ready = t >= 1.0
		return
	var target := _center + Vector3(0.57 * cos(t * 2.7 + 1.05), 0.125 + 0.16 * absf(sin(5.4 * t)), 0.03)
	toy.position = toy.position.move_toward(target, 2.8 * delta)


func _jump_down(child: Companion, mind: Intent) -> void:
	_start(mind, Activity.DOWN, 0.62)
	# Use the last local position even if the leader just teleported.
	var side := (child.position - _den).slide(Vector3.UP)
	mind.goal = _den + side.limit_length(1.6) + Vector3(-0.78, 0, 0.28)


func _visit(child: Companion, mind: Intent, delta: float) -> void:
	var lost := mind.activity in [Activity.LEAP, Activity.RIDE] and _leader.distance_to(child.position) > 2.0
	if mind.activity != Activity.DOWN and (not _safe or lost):
		_jump_down(child, mind)
	var face := get_viewport().get_camera_3d().global_position - child.position
	var stretch := 0.84
	var emotion := Mood.HAPPY
	var t := clampf(mind.time / mind.duration, 0.0, 1.0)
	match mind.activity:
		Activity.CUDDLE:
			var side := Vector3(-0.86, 0, 0.5).normalized()
			var edge: float = _body.body_extent(side) + child._radius * 0.88
			var spot := _leader + side * edge
			spot.y = _den.y
			var distance := mind.feet.distance_to(spot)
			mind.feet = child.ground_step(mind.feet, spot, 2.65, delta)
			face = _leader - child.position
			if distance < 0.12:
				mind.settled += delta
				var rub := sin(mind.settled * 8.0)
				mind.feet = spot + Vector3(0.5, 0, 0.86) * 0.09 * rub
				stretch = 0.74 + 0.10 * rub
				emotion = Mood.COZY
				if mind.settled >= 0.85:
					_start(mind, Activity.LEAP, 0.62)
			else:
				emotion = Mood.CURIOUS
			if t >= 1.0 and mind.activity == Activity.CUDDLE:
				_jump_down(child, mind)
		Activity.LEAP:
			var head := _head()
			mind.feet = mind.start.lerp(head, smoothstep(0.0, 1.0, t))
			mind.feet.y = lerpf(mind.start.y, head.y, t) + 2.65 * t * (1.0 - t)
			stretch += 0.22 * sin(PI * t)
			emotion = Mood.SURPRISED
			if t >= 1.0:
				_start(mind, Activity.RIDE, 2.55)
				mind.ride = HeadPlay.new(child.birth_order)
				mind.ride.land(head, Vector3.DOWN * 2.65 / 0.62)
		Activity.RIDE:
			var ride := mind.ride
			ride.play(_body, _head(), child._radius, child.volume * _mass_per_volume, delta)
			mind.feet = ride.feet
			stretch = ride.stretch
			emotion = ride.mood
			if (ride.reach > 0.0 and not ride.asleep and not ride.waking) or (ride.asking and emotion == Mood.CURIOUS):
				face = _leader - mind.feet
			if not ride.supported and mind.feet.y <= _den.y and ride.velocity.y < 0.0:
				mind.feet.y = _den.y
				stretch = 0.56
				emotion = Mood.SQUISHED
				_start(mind, Activity.DAZED, 0.58 if child.eager else 0.88)
			elif ride.supported:
				if ride.asleep or ride.waking:
					# Give a woken rider time to regain balance before a voluntary exit.
					mind.duration = maxf(mind.duration, mind.time + 1.0)
					if ride.waking and ride.wake_time >= Companion.WAKE_SECONDS:
						_jump_down(child, mind)
				elif mind.time >= 16.0:
					_jump_down(child, mind)
				elif ride.asking or ride.brace > 0.0 or ride.player_push or ride.impact > 0.0:
					mind.duration = maxf(mind.duration, mind.time + 2.65)
				elif t >= 1.0:
					_jump_down(child, mind)
		Activity.DAZED:
			stretch = lerpf(0.56, 0.84, smoothstep(0.0, 0.7, t))
			emotion = Mood.SQUISHED if t < 0.18 or (t > 0.48 and t < 0.62) else Mood.SURPRISED
			if t >= 1.0:
				if _safe and not mind.retried and not child.adult:
					mind.retried = true
					_start(mind, Activity.CUDDLE, 3.2)
				else:
					visitor = null
					_visit_pause = 4.0
					_choose(child, mind)
		Activity.DOWN:
			mind.feet = mind.start.lerp(mind.goal, smoothstep(0.0, 1.0, t))
			mind.feet.y = lerpf(mind.start.y, mind.goal.y, t) + 1.35 * t * (1.0 - t)
			stretch -= 0.22 * _pulse(t - 0.93, 0.1)
			if t >= 1.0:
				visitor = null
				_visit_pause = 4.0
				_choose(child, mind)
	var feet := mind.feet
	if mind.activity == Activity.CUDDLE and mind.settled == 0.0:
		feet.y += 0.14 * absf(sin(mind.time * 9.0))
	child.pose(feet, stretch, face, delta, emotion)
	if mind.ride and mind.ride.supported:
		if mind.ride.waking:
			child.wake_face(mind.ride.wake_time)
		if mind.ride.asleep or mind.ride.waking:
			return
		# Shift the upper gel inwards while the feet are still slipping.
		child._body.position.z = child._radius * 0.42 * mind.ride.reach


func _head() -> Vector3:
	return _leader + Vector3.UP * _body.body_extent(Vector3.UP)


func furniture(id: String) -> Node3D:
	var base := Node3D.new()
	var pad := id == "spring_pad"
	var radius := 0.65 if pad else 0.9
	var thickness := 0.08 if pad else 0.045
	_blob(base, Vector3.UP * thickness, Vector3(radius, thickness, radius), Color("65bfae"))
	for i in 8:
		var angle := TAU * i / 8
		var edge := Vector3.RIGHT.rotated(Vector3.UP, angle) * radius * 0.79
		_blob(base, edge + Vector3.UP * thickness, Vector3(radius * 0.21, thickness, radius * 0.21), Color("a6e0c6"))
	_blob(base, Vector3.UP * thickness * 1.65, Vector3(radius * 0.69, thickness * 0.42, radius * 0.69),
			Color("ffbd74") if pad else Color("8ecce9"))
	return base


func _blob(parent: Node3D, at: Vector3, size: Vector3, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	part.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	part.material_override = mat
	preload("res://scripts/environment/survival_finish.gd").paint(part, "camp_gel", tint)
	part.position = at
	part.scale = size
	parent.add_child(part)
	return part
