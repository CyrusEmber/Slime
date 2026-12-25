extends RefCounted

## One shared invitation. Passive targets keep control of their own activity.
const Companion := preload("res://scripts/slime_forms/companion.gd")
const Mood := Companion.Mood
enum Kind { NONE, NUZZLE, TAG, COPY, SNUGGLE, TRAIL, SHARE, GREET, COMFORT }

var kind := Kind.NONE
var members: Array[Companion] = []
var partner: Companion
var elapsed := 0.0
var tags := 0
var _duration := 0.0
var _pause := 2.2
var _last := Kind.NONE
var _runner := 0
var _turn := 0.0
var _spot := Vector3.ZERO
var _worker: Companion
var _welcomed_fruit := false


func release(yard: Node3D) -> void:
	for child in members:
		var mind = yard.minds[child]
		if mind.activity == yard.Activity.SOCIAL:
			yard._start(mind, yard.Activity.WANDER, 0.0)
	members.clear()
	partner = null
	kind = Kind.NONE
	_pause = 1.8


func _start(yard: Node3D, what: Kind, seconds: float, guests: Array, target: Companion = null) -> void:
	release(yard)
	kind = what
	partner = target
	elapsed = 0.0
	_duration = seconds
	tags = 0
	_runner = 0
	_turn = 0.0
	for child: Companion in guests:
		members.append(child)
		yard._start(yard.minds[child], yard.Activity.SOCIAL, seconds)
	if what in [Kind.NUZZLE, Kind.TAG, Kind.COPY]:
		_last = what
		_spot = yard.minds[members[0]].feet.lerp(yard.minds[members[1]].feet, 0.5)


func _free(yard: Node3D, young_only := false) -> Array[Companion]:
	var free: Array[Companion] = []
	for child: Companion in yard.group:
		var mind = yard.minds[child]
		if child == yard.visitor or (young_only and child.adult) or child.chill > 0.72:
			continue
		if mind.activity in [yard.Activity.WANDER, yard.Activity.BALL, yard.Activity.SOCIAL]:
			free.append(child)
	return free


func _valid(yard: Node3D) -> bool:
	for child in members:
		if child not in yard.group or yard.minds[child].activity != yard.Activity.SOCIAL or child.chill > 0.72:
			return false
	match kind:
		Kind.GREET:
			return yard._safe
		Kind.TRAIL, Kind.SHARE:
			return partner == _worker
		Kind.SNUGGLE:
			return partner in yard.group and partner.mood == Mood.ASLEEP
		Kind.COMFORT:
			return partner == yard.visitor and yard.minds[partner].activity == yard.Activity.DAZED
	return true


func _working(family: Node3D) -> Companion:
	if family.care.enabled:
		return family.care.picker if family.care.picker else family.care.courier
	var first: Companion = family.home
	if first.adult and first != family.outing.adult and family.visit == family.Visit.IDLE \
			and (family.foraging.cargo or family.foraging.can_gather()):
		return first
	return null


func prepare(yard: Node3D, family: Node3D, returned: bool, delta: float) -> void:
	_pause = maxf(0.0, _pause - delta)
	elapsed += delta
	_worker = _working(family) if family.foraging else null
	if _worker and (_worker.thermal.ai.current == &"flee_fire" or _worker == family.outing.adult):
		_worker = null
	if not family.foraging or not family.foraging.cargo:
		_welcomed_fruit = false
	if kind != Kind.NONE and (elapsed >= _duration or not _valid(yard)):
		release(yard)
	if yard.visitor and yard.minds[yard.visitor].activity == yard.Activity.DAZED:
		if kind != Kind.COMFORT:
			var helpers := _free(yard)
			if not helpers.is_empty():
				var closest := helpers[0]
				for child in helpers:
					if child.position.distance_to(yard.visitor.position) < closest.position.distance_to(yard.visitor.position):
						closest = child
				var fallen = yard.minds[yard.visitor]
				fallen.duration = maxf(fallen.duration, fallen.time + 1.45)
				_start(yard, Kind.COMFORT, 1.6, [closest], yard.visitor)
		return
	if returned and yard._safe:
		var welcome := _free(yard)
		if not welcome.is_empty():
			_start(yard, Kind.GREET, 2.65, welcome)
		return
	if kind == Kind.GREET:
		return
	if _worker and family.foraging.cargo and not _welcomed_fruit:
		var kids := _free(yard, true)
		if not kids.is_empty():
			_welcomed_fruit = true
			_start(yard, Kind.SHARE, 2.7, kids, _worker)
			return
	if kind == Kind.TAG:
		_tag(yard)
	if kind != Kind.NONE or _pause > 0.0:
		return
	if _worker and not family.foraging.cargo:
		var followers := _free(yard, true)
		if not followers.is_empty():
			_start(yard, Kind.TRAIL, 3.2, [followers[0]], _worker)
			return
	if yard.game == yard.Game.FREE and yard._invite_in > 3.1:
		_invite(yard)


func _invite(yard: Node3D) -> void:
	var free := _free(yard)
	if free.is_empty():
		return
	for sleeper: Companion in yard.group:
		if sleeper.mood != Mood.ASLEEP or yard.minds[sleeper].activity != yard.Activity.NAP:
			continue
		for child in free:
			if yard.minds[child].energy < 0.52 and child != sleeper:
				_start(yard, Kind.SNUGGLE, 3.2, [child], sleeper)
				return
	if free.size() < 2:
		return
	var a := free[0]
	var b := free[1]
	var energy := minf(yard.minds[a].energy, yard.minds[b].energy)
	if energy < 0.26:
		return
	var pair := [a, b]
	if energy < 0.46 or (_last != Kind.NUZZLE and not b.eager):
		_start(yard, Kind.NUZZLE, 2.45, pair)
	elif _last != Kind.TAG and energy > 0.62 and yard._invite_in > 5.0:
		if free.size() == 3 and yard.minds[free[2]].energy > 0.62:
			pair.append(free[2])
		_start(yard, Kind.TAG, 4.8, pair)
	else:
		_start(yard, Kind.COPY, 2.8, pair)


func _tag(yard: Node3D) -> void:
	var a := members[0]
	var b := members[1]
	if tags >= 3 or elapsed < _turn + 0.48 or a.position.distance_to(b.position) > a._radius + b._radius + 0.09:
		return
	_runner = 1 - _runner
	_turn = elapsed
	tags += 1
	if tags >= 3:
		_duration = elapsed + 0.68


func play(yard: Node3D, child: Companion, delta: float) -> void:
	var mind = yard.minds[child]
	var i := members.find(child)
	var goal: Vector3 = mind.feet
	var face: Vector3 = yard._leader - goal
	var mood := Mood.HAPPY
	var stretch := 0.84
	var lift := 0.0
	var speed := 2.6
	var side := 1.0 if i % 2 else -1.0
	var hop := 0.0
	match kind:
		Kind.NUZZLE, Kind.COPY, Kind.TAG:
			var peer := members[1 - i] if i < 2 else members[_runner]
			var gap := child._radius + peer._radius
			var other: Vector3 = yard.minds[peer].feet
			face = other - goal
			if kind == Kind.NUZZLE:
				goal = _spot + Vector3.RIGHT * side * gap * 0.49
				if mind.feet.distance_to(goal) < 0.08:
					mood = Mood.COZY
					stretch = 0.75 + 0.045 * cos(elapsed * 8.0)
					goal.z += 0.044 * side * sin(elapsed * 8.0)
			elif kind == Kind.COPY:
				goal = _spot + Vector3.RIGHT * side * (gap * 0.5 + 0.21)
				hop = _hop(elapsed - 0.68 - i * 0.32, 0.85)
			elif tags == 0 or tags >= 3:
				if i != _runner:
					goal = other + Vector3.RIGHT * side * gap * 0.94
				if tags >= 3:
					mood = Mood.COZY
					stretch = 0.72
			elif i == _runner:
				goal = yard._center + Vector3(side * 1.25, 0.0, 0.35 * side)
				speed = 2.4
			else:
				goal = other + Vector3.BACK * (gap if i == 2 else 0.0)
				speed = 1.6 if elapsed - _turn < 0.42 else 3.25
		Kind.SNUGGLE, Kind.COMFORT:
			var at: Vector3 = yard.minds[partner].feet
			face = at - goal
			var approach := Vector3.LEFT if face.x > 0.0 else Vector3.RIGHT
			goal = at + approach * (partner._radius + child._radius)
			if mind.feet.distance_to(goal) < 0.08:
				mind.settled += delta
				if kind == Kind.SNUGGLE:
					mood = Mood.ASLEEP
					stretch = Companion.sleep_stretch(mind.settled)
				else:
					mood = Mood.COZY
					goal.z += sin(elapsed * 10.0) * 0.06
					stretch = 0.74
		Kind.GREET, Kind.SHARE, Kind.TRAIL:
			var greeting := kind == Kind.GREET
			var center: Vector3 = yard._leader if greeting else partner.position
			var radius: float = yard._body.body_extent(Vector3.BACK) if greeting else partner._radius
			var direction := Vector3(side * 0.78, 0, 0.63) if i < 2 else Vector3.BACK
			if kind == Kind.TRAIL:
				direction = (goal - center).slide(Vector3.UP).normalized()
				if direction.is_zero_approx():
					direction = Vector3.BACK
			goal = center + direction * (radius + child._radius + 0.18)
			goal.y = yard._den.y
			face = center - mind.feet
			if elapsed < i * 0.28:
				goal = mind.feet
			elif kind != Kind.TRAIL and mind.feet.distance_to(goal) < 0.26:
				hop = _hop(elapsed - i * 0.28, 0.64)
	var moving: bool = mind.feet.distance_to(goal) > 0.08
	mind.feet = child.ground_step(mind.feet, goal, speed, delta)
	if moving:
		lift = 0.09 * absf(sin(child._time * 10.0))
		stretch += lift
	elif hop > 0.0:
		lift = hop * 0.4
		stretch += 0.16 * hop
	child.pose(mind.feet + Vector3.UP * lift, stretch, face, delta, mood)


func _hop(t: float, period: float) -> float:
	if t < 0.0:
		return 0.0
	var phase := minf(1.0, fmod(t, period) / 0.46)
	return 4.0 * phase * (1.0 - phase)
