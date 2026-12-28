extends RefCounted

## One owner, phase and clock per batch. Members stay in business order.
## Rebuild on registration changes, never while a handler is consuming it.
const Schedule := preload("res://scripts/activity/schedule.gd")
var members: Array = []
var visuals: Array[Node3D] = []
var notifiers: Array[VisibleOnScreenNotifier3D] = []
var slots := PackedInt32Array()
var generations := PackedInt64Array()
var elapsed := PackedFloat64Array()
var resumed := PackedByteArray()
var count := 0
var dirty := true
var _offered := PackedInt64Array()
var _tick := 0
var _rate := 0
var _native: RefCounted


func _init() -> void:
	if ClassDB.class_exists(&"SlimeActivityQuery"):
		_native = ClassDB.instantiate(&"SlimeActivityQuery")


func bind(ordered: Array) -> void:
	members = ordered
	var size := members.size()
	visuals.resize(size)
	notifiers.resize(size)
	if size > slots.size():
		slots.resize(size)
		generations.resize(size)
		elapsed.resize(size)
		resumed.resize(size)
		_offered.resize(size)
	_offered.fill(-1)
	dirty = false


func begin(tick: int, rate: int) -> void:
	_tick = tick
	_rate = rate
	count = 0


func levels(player: Vector3, eye: Vector3, visibility_known := true) -> PackedByteArray:
	if _native and visibility_known:
		return _native.view_levels(visuals, notifiers, player, eye, Schedule.NEAR_SQ, Schedule.FAR_SQ)
	var result := PackedByteArray()
	result.resize(members.size())
	for i in members.size():
		var visual := visuals[i]
		if not is_instance_valid(visual) or not visual.is_visible_in_tree():
			result[i] = Schedule.Level.DORMANT
			continue
		var base := Schedule.distance_level(visual.global_position, player, eye)
		var hidden := visibility_known and is_instance_valid(notifiers[i]) and not notifiers[i].is_on_screen()
		result[i] = Schedule.resolve(base, hidden, false)
	return result


## Coalesce spatial, urgent and periodic nominations, never authoritative
## events. The owner revalidates generation and commits the last tick on use.
func offer(slot: int, generation: int, last: int, phase: int, hz: int, wake: bool) -> void:
	if Schedule.due(_tick, phase, hz, _rate, last, wake):
		enqueue(slot, generation, last, wake)


func enqueue(slot: int, generation: int, last: int, wake: bool) -> void:
	if _offered[slot] == _tick or last == _tick:
		return
	_offered[slot] = _tick
	slots[count] = slot
	generations[count] = generation
	elapsed[count] = float(_tick - last if last >= 0 else 1) / _rate
	resumed[count] = int(wake or last < 0)
	count += 1


func payload_bytes() -> int:
	return slots.size() * (4 + 8 + 8 + 1 + 8)
