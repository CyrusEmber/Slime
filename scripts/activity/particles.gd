extends RefCounted

## Per world. Owners ask only when an emitter starts, stops or changes size.
## Exact hit feedback can exceed the limit. Cosmetic grants never do.
enum Tier { HIT, LOCAL, CONTACT, WORLD, WEATHER }
const POOL_LIMIT := 8


class Claim:
	var demand: int
	var granted := -1
	var tier: int
	var apply: Callable


var limit := 0
var requested := 0
var used := 0
var protected := 0
var allocations := 0
var throttled := 0
var peak := 0
var reused := 0
var _claims: Array[Array] = [[], [], [], [], []]
var _pool: Array[MultiMesh] = []


func configure(count: int) -> void:
	if limit == count:
		return
	limit = count
	_allocate()


func register(owner: Node, tier: int, count: int, apply := Callable()) -> Claim:
	var ticket := Claim.new()
	ticket.tier = tier
	ticket.demand = count
	ticket.apply = apply
	_claims[tier].append(ticket)
	# Bound arguments do not participate in Godot signal identity.
	# One owner can have both a contact grid and a falling field.
	owner.tree_exiting.connect(func(): _remove(ticket), CONNECT_ONE_SHOT)
	_allocate()
	return ticket


func resize(ticket: Claim, count: int) -> void:
	if ticket and ticket.demand != count:
		ticket.demand = count
		_allocate()


## Commit simultaneous demand changes before publishing any grant.
func resize_pair(first: Claim, a: int, second: Claim, b: int) -> void:
	first.demand = a
	second.demand = b
	_allocate()


func _remove(ticket: Claim) -> void:
	_claims[ticket.tier].erase(ticket)
	ticket.apply = Callable()
	_allocate()


func _allocate() -> void:
	allocations += 1
	used = 0
	requested = 0
	protected = 0
	for tier in _claims.size():
		for ticket: Claim in _claims[tier]:
			requested += ticket.demand
			var count := mini(ticket.demand, maxi(0, limit - used))
			if tier == Tier.HIT:
				count = ticket.demand
				protected += count
			elif tier == Tier.CONTACT and count < ticket.demand:
				# A partial impact grid would leave one side of the camera dry.
				count = 0
			used += count
			if ticket.granted != count:
				ticket.granted = count
				if ticket.apply.is_valid():
					ticket.apply.call(count)
	peak = maxi(peak, requested)
	if used < requested:
		throttled += 1


## Recycle detached, transform-only hit batches. The effect owns motion,
## shader choice, lifetime and the visible prefix. Never share a live buffer.
func take(count: int) -> MultiMesh:
	for i in _pool.size():
		if _pool[i].instance_count == count:
			reused += 1
			return _pool.pop_at(i)
	return null


func recycle(batch: MultiMesh) -> void:
	if _pool.size() >= POOL_LIMIT:
		return
	batch.visible_instance_count = 0
	var empty := PackedFloat32Array()
	empty.resize(batch.instance_count * 12)
	batch.buffer = empty
	_pool.append(batch)


func clear() -> void:
	_pool.clear()
	for group in _claims:
		group.clear()
	_allocate()


func metrics() -> Dictionary:
	return {"limit": limit, "requested": requested, "used": used, "protected": protected,
			"overflow": maxi(0, used - limit), "peak": peak, "allocations": allocations,
			"throttled": throttled, "pooled": _pool.size(), "reused": reused}
