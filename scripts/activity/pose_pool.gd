extends RefCounted

## The world owns only temporary presentation state. Neither the actor's identity,
## his transforms on the map nor MultiMesh/material references enter the pool.
enum Priority { ASLEEP, FAR, VISIBLE, NEAR, CRITICAL }


class Slot:
	var owner: WeakRef
	var body := Transform3D.IDENTITY
	var gait: Array[Transform3D] = []
	var stationary := false

	func clear() -> void:
		var actor: RefCounted = owner.get_ref() if owner else null
		if actor:
			actor.detail = null
			actor.next_pose = 0.0
			actor.next_gesture = 0.0
		owner = null
		gait.clear()
		body = Transform3D.IDENTITY
		stationary = false


var limit := 32
var generation := 1
var denied := 0
var bypassed := 0
var reuses := 0
var _slots: Array[Slot] = []
var _free: Array[Slot] = []


func configure(capacity: int) -> void:
	if capacity == limit:
		return
	for slot in _slots:
		slot.clear()
	_slots.clear()
	_free.clear()
	limit = capacity
	generation += 1


func release(actor: RefCounted) -> void:
	if actor.detail:
		_free.append(actor.detail)
		actor.detail.clear()
		generation += 1
	actor.priority = Priority.ASLEEP
	actor.requested = 0


## Owners only bid on a tier change or when a seat becomes available.
## Stable ties keep the incumbent. An urgent overflow still draws in full.
func assign(actor: RefCounted, rank: int) -> void:
	if rank == Priority.ASLEEP:
		release(actor)
		return
	if actor.detail and actor.priority > rank:
		generation += 1
	actor.priority = rank
	actor.requested = generation
	if actor.detail:
		return
	var seat: Slot
	if not _free.is_empty():
		seat = _free.pop_back()
	elif _slots.size() < limit:
		seat = Slot.new()
		_slots.append(seat)
	else:
		var lowest := rank
		for slot in _slots:
			var current: RefCounted = slot.owner.get_ref()
			if not current:
				seat = slot
				break
			if current.priority < lowest:
				lowest = current.priority
				seat = slot
		if not seat:
			if rank == Priority.CRITICAL:
				bypassed += 1
			else:
				denied += 1
			return
		seat.clear()
		reuses += 1
	seat.owner = weakref(actor)
	actor.detail = seat
	actor.next_pose = 0.0


func metrics() -> Dictionary:
	return {"capacity": limit, "allocated": _slots.size(), "in_use": _slots.size() - _free.size(),
			"denied": denied, "critical_overflow": bypassed, "preemptions": reuses}
