extends Node3D

## Sight is sampled by the actor's owner, never by a score or a second physics loop.
enum Kind { ANIMAL, HUMAN, SLIME }

const GROUP := &"island_encounters"
const SIGHT := 12.5
const SLIME_SIGHT := 4.25
const LOOK_SECONDS := 1.25
const SAMPLE_SECONDS := 0.12

var kind: Kind
var dangerous := false
var target: Node3D
var threat := Vector3.INF
var _scan := 0.0
var _staggered := false
var _left := 0.0
var _cooldown := 0.0
var _answered := false


func attach(actor: Node3D, role: Kind, height: float) -> void:
	kind = role
	dangerous = role == Kind.HUMAN
	name = "Encounter"
	position.y = height
	actor.add_child(self)
	add_to_group(GROUP)


func interested() -> bool:
	return _left > 0.0 and is_instance_valid(target) and target.is_visible_in_tree() \
			and target.can_process() and not target.is_queued_for_deletion()


func answer() -> bool:
	if _answered or not interested():
		return false
	_answered = true
	return true


func sense(delta: float, attentive := true, remote := false) -> void:
	_left = maxf(0.0, _left - delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	_scan -= delta
	if not attentive:
		_left = 0.0
		_scan = 0.0
		target = null
		threat = Vector3.INF
		return
	if _scan > 0.0:
		return
	_scan = SAMPLE_SECONDS
	# First scan stays immediate. Shorten only the first remote interval.
	if remote and not _staggered:
		_staggered = true
		_scan *= float(1 + get_instance_id() % 8) / 8.0
	threat = Vector3.INF
	var nearest: Node3D
	var closest := INF
	var danger := INF
	var here := global_position
	var world := get_world_3d()
	for other: Node3D in get_tree().get_nodes_in_group(GROUP):
		if other.kind == kind or not other.is_visible_in_tree() or not other.can_process() \
				or other.is_queued_for_deletion() or other.get_world_3d() != world:
			continue
		var there := other.global_position
		var reach := SLIME_SIGHT if kind == Kind.SLIME or other.kind == Kind.SLIME else SIGHT
		var distance := here.distance_squared_to(there)
		var unsafe: bool = kind == Kind.ANIMAL and other.dangerous
		if absf(here.y - there.y) > 2.0 or distance > reach * reach:
			continue
		# Finish a greeting even if another passerby moves slightly closer.
		var attention := distance * 0.65 if other == target and _left > 0.0 else distance
		if attention >= closest and (not unsafe or distance >= danger):
			continue
		var ray := PhysicsRayQueryParameters3D.create(here, there, PhysicsLayers.WORLD)
		if not world.direct_space_state.intersect_ray(ray).is_empty():
			continue
		if unsafe and distance < danger:
			danger = distance
			threat = other.get_parent().global_position
		if attention < closest:
			nearest = other
			closest = attention
	if nearest == target:
		return
	target = nearest
	# A different visitor can receive the remainder of the same glance.
	if not target:
		_left = 0.0
	if target and _cooldown <= 0.0:
		_left = LOOK_SECONDS
		_cooldown = 4.0
		_answered = false
