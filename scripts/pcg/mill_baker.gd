extends "res://scripts/pcg/croft_resident.gd"

## Distances along the shop lane are measured from the counter toward the porch.
const Guard := preload("res://scripts/pcg/croft_guard.gd")
const ActorLOD := preload("res://scripts/ai/actor_lod.gd")
const Routine := preload("res://scripts/ai/human_routine.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const NightRoute := preload("res://scripts/ai/night_route.gd")
const MEETING := Vector3(0.18, 0, 4.0)
const WELL := Vector3(-0.83, 0, 6.0)

var encounter := Encounter.new()
var travel := Motion.new()
var lane := Curve3D.new()
var guard: Guard
var night: NightRoute
var _along := 0.0
var _well := 0.0
var _end := 0.0
var _hour := 0.0
var _round := 0.0
var _noise := Vector3.ZERO
var _listen := 0.0
var _incident := Vector3.ZERO
var _report := 0.0
var _visit := false
var _reply := false
var _chat := false
var _caption := ""


func open(library: RefCounted, patrol: Guard, counter: Vector3, scheduler: Node = null) -> void:
	guard = patrol
	setup(library, true, scheduler)
	encounter.attach(self, Encounter.Kind.HUMAN, 1.41)
	position = counter
	lane.add_point(counter)
	lane.add_point(WELL)
	_well = lane.get_baked_length()
	lane.add_point(MEETING)
	_end = lane.get_baked_length()
	threatened.connect(func(): report(position if night and night.along > 0 else lane.sample_baked(_along)))
	ai.register(&"report", func(): return 100.0, _seek_guard, func(): return _report > 0)
	ai.register(&"shelter", func(): return 90.0, _shelter, func(): return guard.alarm > 0)
	ai.register(&"investigate", func(): return 60.0, _search, func(): return _listen > 0)
	ai.register(&"talk", func(): return 50.0, _talk, func(): return _chat)
	ai.register(&"rest", func(): return 40.0, _rest, func(): return Routine.period(_hour) == &"rest")
	ai.register(&"meal", func(): return 35.0, _meal, func(): return Routine.period(_hour) == &"meal")
	ai.register(&"visit", func(): return 30.0, _visit_yard, func(): return _visit)
	ai.register(&"work", func(): return 10.0, _serve)


func hear(point: Vector3, reach: float) -> void:
	if _report > 0 or guard.alarm > 0 or not guard.audible(point, position, reach):
		return
	_noise = point
	_listen = 3.6


func report(incident: Vector3) -> void:
	if guard.alarm > 0 or _report > 0:
		return
	_incident = incident
	_listen = 0.0
	_report = 8.0


func available() -> bool:
	return can_process() and _report <= 0 and _listen <= 0 and guard.alarm <= 0 and position.is_equal_approx(MEETING)


func step(delta: float, hour: float, visit: bool, chat: bool, reply: bool, center: Vector3) -> void:
	if not can_process():
		return
	var before := global_position
	var changed := _visit != visit or Routine.period(hour) != Routine.period(_hour)
	_hour = hour
	_visit = visit
	_chat = chat
	_reply = reply
	_round = fposmod(_round + delta, 14.0)
	if guard.alarm > 0:
		_report = 0.0
		_listen = 0.0
	_caption = ""
	gait.working = false
	gait.eating = false
	gait.speaking = false
	gait.resting = false
	var routine := not changed and _report <= 0.0 and _listen <= 0.0 and guard.alarm <= 0.0 \
			and not chat and ai.current in [&"work", &"visit", &"rest", &"meal"]
	if lod.begin(delta, center, not routine, null, ActorLOD.Mode.ACTIVE):
		lod.decide(ai, delta)
	else:
		ai.execute(delta)
	sign.text = _caption
	encounter.visible = not gait.resting
	animate(delta, before, gait.resting, 0.0)


func _face(offset: Vector3, delta: float) -> void:
	if offset.length_squared() > 0.0001:
		rotation.y = rotate_toward(rotation.y, atan2(offset.x, offset.z), 5.5 * delta)


func _go(stop: float, delta: float, urgent := false) -> bool:
	if not recoil.is_zero_approx():
		travel.cancel()
		return false
	if night and night.along > 0.0:
		night.advance(self, delta, false, 2.65)
		return false
	var distance := absf(stop - _along)
	var speed := 2.65 if urgent else 1.58
	var drive := travel.travel(ai.current, distance > 0.0, 0.0 if urgent else 0.16, delta)
	if distance == 0:
		position = lane.sample_baked(stop)
		return true
	_along = move_toward(_along, stop, travel.stride(distance, speed * drive, 8.0, delta))
	var next := lane.sample_baked(_along)
	_face(next - position, delta)
	position = next
	return false


func _seek_guard(delta: float) -> void:
	_caption = tr("Guards!")
	_go(_end, delta, true)
	if guard.heard_call(position, _incident):
		_report = 0.0
	else:
		_report = maxf(0.0, _report - delta)


func _shelter(delta: float) -> void:
	_caption = "!"
	# Keep clear of the patrol heading toward the reported site.
	_go(_end if guard.destination.z > 4.0 else _well, delta, true)


func _search(delta: float) -> void:
	_caption = "?"
	if _go(lane.get_closest_offset(_noise), delta):
		_face(_noise - position, delta)
	_listen = maxf(0.0, _listen - delta)


func _visit_yard(delta: float) -> void:
	if _go(_end, delta):
		_face(Vector3.RIGHT, delta)


func _talk(delta: float) -> void:
	_visit_yard(delta)
	gait.speaking = _reply
	if _reply:
		_caption = tr("A fresh batch this morning!")


func _serve(delta: float) -> void:
	if _go(0.0 if _round < 10.0 else 1.65, delta):
		_face(Vector3.LEFT if _round < 10.0 else Vector3.FORWARD, delta)
		gait.working = true


func _meal(delta: float) -> void:
	if _go(_well, delta):
		_face(Vector3.LEFT, delta)
		gait.eating = true


func _rest(delta: float) -> void:
	if not night or (night.along == 0.0 and not _go(_well, delta)):
		return
	night.advance(self, delta, true, 2.65)
	if night.asleep:
		sleeping_pose = night.bed
		gait.resting = true
		_caption = tr("Zzz")
