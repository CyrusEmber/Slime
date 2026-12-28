extends Node3D

## Sight is sampled by the actor's owner, never by a score or a second physics loop.
enum Kind { ANIMAL, HUMAN, SLIME }

# Each observer only scans other species of actor in active habitats.
const CANDIDATES := [&"animal_visitors", &"human_visitors", &"slime_visitors"]
const SIGHT := 12.5
const SLIME_SIGHT := 4.25
const LOOK_SECONDS := 1.25
const SAMPLE_SECONDS := 0.12
const PhysicsBatch := preload("res://scripts/activity/physics_batch.gd")

# Per target group. A visitor becoming visible during a batch invalidates the
# roster even if the number of visitors is unchanged.
static var _revisions := [0, 0, 0]


class Observers:
	var _at := Vector3.INF
	var _kind := -1
	var _version := -1
	var _frame := -1
	var _world: World3D
	var _members: Array
	var _near: Array
	var builds := 0
	var requests := 0
	var tested := 0

	func begin() -> void:
		_kind = -1

	func candidates(observer: Node3D, kind: int, world: World3D, at: Vector3, version: int) -> Array:
		requests += 1
		var tick := Engine.get_physics_frames()
		if kind != _kind or _version != version or tick != _frame or _world != world:
			_frame = tick
			_version = version
			_world = world
			_kind = kind
			_members = observer.get_tree().get_nodes_in_group(CANDIDATES[kind])
			_at = Vector3.INF
			builds += 1
		if _members.size() <= 8:
			tested += _members.size()
			return _members
		if _at.distance_squared_to(at) > SIGHT * SIGHT:
			_at = at
			# An observer at the edge of the shared radius can see one
			# further radius. A little padding protects float boundaries.
			var reach := 2.0 * SIGHT + 0.01
			if PhysicsBatch.native and PhysicsBatch.native.has_method(&"nearby_visitors"):
				_near = PhysicsBatch.native.nearby_visitors(_members, at, reach * reach)
			else:
				_near = []
				for other: Node3D in _members:
					if at.distance_squared_to(other.global_position) <= reach * reach:
						_near.append(other)
		tested += _near.size()
		return _near


var kind: Kind
var dangerous := false
var target: Node3D
var threat := Vector3.INF
var _scan := 0.0
var _staggered := false
var _left := 0.0
var _cooldown := 0.0
var _answered := false
var _batch: Observers


## Each owner ends a batch before moving any visitors. The next call must
## begin a new one, including a second pass in the same physics step.
func begin_batch() -> Observers:
	if get_tree().get_node_count_in_group(CANDIDATES[kind]) <= 8:
		return null
	if not _batch:
		_batch = Observers.new()
	_batch.begin()
	return _batch


func _exit_tree() -> void:
	_batch = null
	for observer in CANDIDATES.size():
		if observer != kind:
			_revisions[observer] += 1


func attach(actor: Node3D, role: Kind, height: float) -> void:
	kind = role
	dangerous = role == Kind.HUMAN
	name = "Encounter"
	position.y = height
	visibility_changed.connect(_sync_candidates)
	tree_entered.connect(_sync_candidates)
	actor.add_child(self)


func _sync_candidates() -> void:
	# Scene visibility includes a sleeping range's host. Camera occlusion
	# must never blind an animal to a predator behind the player.
	var active := is_visible_in_tree()
	for observer in CANDIDATES.size():
		if observer == kind:
			continue
		var group: StringName = CANDIDATES[observer]
		if active != is_in_group(group):
			_revisions[observer] += 1
			if active:
				add_to_group(group)
			else:
				remove_from_group(group)


func interested() -> bool:
	return _left > 0.0 and is_instance_valid(target) and target.is_visible_in_tree() \
			and target.can_process() and not target.is_queued_for_deletion()


func answer() -> bool:
	if _answered or not interested():
		return false
	_answered = true
	return true


func sense(delta: float, attentive := true, remote := false, observers: Observers = null) -> void:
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
	var visitors := observers.candidates(self, kind, world, here, _revisions[kind]) if observers \
			else get_tree().get_nodes_in_group(CANDIDATES[kind])
	for other: Node3D in visitors:
		var there := other.global_position
		var distance := here.distance_squared_to(there)
		if absf(here.y - there.y) > 2.0 or distance > SIGHT * SIGHT:
			continue
		if not other.can_process() or other.is_queued_for_deletion() or other.get_world_3d() != world:
			continue
		if distance > SLIME_SIGHT * SLIME_SIGHT and (kind == Kind.SLIME or other.kind == Kind.SLIME):
			continue
		var unsafe: bool = kind == Kind.ANIMAL and other.dangerous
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
