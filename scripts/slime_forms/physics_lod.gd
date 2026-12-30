extends RefCounted

## Opt-in world owner for grounded Slimes of one form. Decisions
## supply goals before step(). The original player always retains its body.
const Runtime := preload("res://scripts/activity/runtime.gd")
const Objects := preload("res://scripts/world/world_object.gd")
const Player := preload("res://scripts/slime_forms/player.gd")
const Water := preload("res://scripts/slime_forms/water.gd")
const ActorLOD := preload("res://scripts/ai/actor_lod.gd")
const MotionInput := preload("res://scripts/slime/motion_input.gd")
const Motion := preload("res://scripts/ai/action_motion.gd")
const Ground := preload("res://scripts/slime/ground_motion.gd")

# Internal hysteresis for the pilot. Never change the simulation step.
const EXIT_RATIO := 1.25
const RESIDENCE_SECONDS := 0.25

## A one-step observation from an interaction that needs exact deformation.
## Ordinary hits and nearby actors never enter this list.
class ExactContact:
	var center: Vector3
	var velocity: Vector3
	var radius: float

	func _init(at: Vector3, motion: Vector3, size: float) -> void:
		center = at
		velocity = motion
		radius = size

	func arrival(at: Vector3, motion: Vector3, size: float, horizon: float) -> float:
		if radius < 0.0 or not is_finite(radius) or not center.is_finite() or not velocity.is_finite():
			return INF
		var offset := center - at
		var relative := motion - velocity
		var closing := offset.dot(relative)
		if closing <= 0.0:
			return INF
		# First intersection of the swept spheres. Use the smaller root
		# without subtracting two nearly equal numbers near contact.
		var gap := offset.length_squared() - (size + radius) * (size + radius)
		if gap <= 0.0:
			return 0.0
		var discriminant := closing * closing - relative.length_squared() * gap
		if discriminant < 0.0:
			return INF
		var seconds := gap / (closing + sqrt(discriminant))
		return seconds if seconds <= horizon else INF


class Member:
	var logical: Objects
	var resident: Node3D
	var handle: int
	var order: int
	var body: Water
	var view: Objects
	var goal := Vector3.INF
	var action := &"Follow"
	var intent_tick := -1
	var _driver: MotionInput
	var _group: int
	var velocity := Vector3.ZERO
	var heading := 0.0
	var volume: float
	var pace: float
	var acceleration: float
	var brake: float
	var load_kg := 0.0
	var pending_impulse := Vector3.ZERO
	var recoil := Vector3.ZERO
	var stride := Motion.new()
	# The interaction owner clears its request after the constraint ends.
	var require_full: StringName
	var arrival := INF
	var last_switch := -1
	var score := INF

	func controlled() -> bool:
		return body != null and body._slime.motion_input.uses_device()

	func ready() -> bool:
		return is_instance_valid(body) and view.valid(body) and body._slime._initialized

var max_full_soft_bodies: int:
	set(value):
		max_full_soft_bodies = maxi(1, value)
var full_body_distance: float:
	set(value):
		full_body_distance = maxf(0.0, value) if is_finite(value) else 0.0
var max_transitions_per_tick: int:
	set(value):
		max_transitions_per_tick = maxi(0, value)
var full_count := 0
var switches := 0
var failed_preparations := 0
var peak_overrun := 0
var protected_reasons: Array[StringName] = []
var ground: Ground
var _player: Player
var _world: Runtime
var _profile: Dictionary
var _volume: float
var _player_radius: float
var _water: Dictionary
var _members: Array[Member] = []
var _tick := -1
var _moves := Ground.Moves.new()
var _moving: Array[Member] = []
var _origins := PackedVector3Array()


func _init(player: Player, profile: Dictionary, volume: float, limit: int, distance: float,
		transitions: int, water := {}) -> void:
	_player = player
	_world = Runtime.find(player)
	_profile = profile
	_volume = maxf(volume, Player.MIN_BODY_RATIO)
	_water = water
	max_full_soft_bodies = limit
	full_body_distance = distance
	max_transitions_per_tick = transitions
	ground = Ground.new(player.get_world_3d().direct_space_state, profile, _volume, _world.entities)
	_player_radius = player.body_radius(player.form_id, player.volume_ratio)
	ground.occupants.insert(player, player.body.body_center(), _player_radius, player.entity)


func sync_player() -> void:
	var player_radius := _player.body_radius(_player.form_id, _player.volume_ratio)
	if _player_radius != player_radius:
		_player_radius = player_radius
		ground.occupants.resize(_player.entity, player_radius)
	ground.occupants.relocate(_player.entity, _player.body.body_center())


func add(logical: Objects, order: int, center: Vector3, load_kg := 0.0, volume: float = _volume,
		resident: Node3D = null) -> Member:
	if not logical or not logical.valid(resident):
		return null
	if resident:
		if Runtime.find(resident) != _world or _world.entities.read(logical.entity, &"view") != resident.get_instance_id():
			return null
	elif logical._store != _world.entities or _world.entities.has_component(logical.entity, &"view"):
		return null
	if not center.is_finite() \
			or not is_finite(load_kg) or load_kg < 0.0 or _profile.body_type != "soft" \
			or not is_finite(volume) or volume <= 0.0:
		return null
	volume = maxf(volume, Player.MIN_BODY_RATIO)
	if not ground.occupants.insert(null, center, Water._radius(_profile, volume), logical.entity):
		return null
	var member := Member.new()
	member.logical = logical
	member.resident = resident
	member._group = get_instance_id()
	member.handle = logical.entity
	member.order = order
	member.load_kg = load_kg
	_configure(member, volume)
	_members.insert(_members.bsearch_custom(member, _acts_before), member)
	return member


func _configure(member: Member, volume: float) -> void:
	member.volume = volume
	var motion := Player.Profiles.ground_motion(_profile, volume)
	member.pace = float(_profile.control.target_speed_mps) * motion.speed
	member.acceleration = float(_profile.control.accel_mps2) * motion.start
	member.brake = float(_profile.control.brake_mps2) * motion.brake


## Apply a resident's committed growth or heat loss on its existing row.
## A blocked size change waits for support. Never introduce a second solve.
func resize(member: Member, volume: float) -> bool:
	if not _valid(member) or volume <= 0.0 or not is_finite(volume):
		return false
	volume = maxf(Player.MIN_BODY_RATIO, volume)
	if volume == member.volume:
		return true
	var before := center(member)
	var old_radius := Water._radius(_profile, member.volume)
	var radius := Water._radius(_profile, volume)
	if member.body:
		if member.controlled() or not member.ready() or member.body.touches_water():
			return false
		before = member.body.body_center()
	ground.occupants.resize(member.handle, radius)
	ground.occupants.relocate(member.handle, before + Vector3.UP * (radius - old_radius))
	var at := ground.supported_center(member.handle, member.body.body_rid() if member.body else RID())
	if not at.is_finite():
		ground.occupants.resize(member.handle, old_radius)
		ground.occupants.relocate(member.handle, before)
		return false
	var full := member.body != null
	if full:
		member.velocity = member.body.body_velocity()
		member.heading = member.body._slime.face_yaw
		member.view.release(member.body)
		member.body.free()
		member.body = null
		member.view = null
		full_count -= 1
		if member.resident:
			_world.entities.write(member.handle, &"SlimePhysics.motor", 0)
	_configure(member, volume)
	ground.occupants.relocate(member.handle, at)
	if full and not _promote(member, at):
		member.recoil = member.velocity.slide(Vector3.UP)
	return true


func _acts_before(a: Member, b: Member) -> bool:
	return a.order < b.order if a.order != b.order else a.handle < b.handle


func center(member: Member) -> Vector3:
	if not member or member._group != get_instance_id():
		return Vector3.INF
	var row := ground.occupants.current_slot(member.handle)
	return ground.occupants.positions[row] if row >= 0 else Vector3.INF


## The gameplay owner decides when to retire the logical entity.
func remove(member: Member, exiting := false) -> bool:
	if not _members.has(member):
		return false
	if is_instance_valid(member.body):
		if member.controlled() or not member.view.valid(member.body) or not member.view.release(member.body):
			return false
		if exiting:
			member.body.queue_free()
		else:
			member.body.free()
		member.body = null
		member.view = null
		full_count -= 1
	member._group = 0
	member._driver = null
	ground.occupants.remove(member.handle)
	_members.erase(member)
	return true


func _valid(member: Member) -> bool:
	if not member or member._group != get_instance_id() or not member.logical.valid(member.resident) \
			or member.logical.entity != member.handle or ground.occupants.slot(member.handle) < 0:
		return false
	if member.resident:
		return _world.entities.read(member.handle, &"view") == member.resident.get_instance_id() \
				and (not member.body or (member.view.valid(member.body) and member.view.entity == member.handle \
				and _world.entities.read(member.handle, &"SlimePhysics.motor") == member.body.get_instance_id()))
	if member.view == null:
		return not _world.entities.has_component(member.handle, &"view")
	return is_instance_valid(member.body) and member.view.valid(member.body) \
			and member.view.entity == member.handle and Runtime.find(member.body) == _world \
			and _world.entities.read(member.handle, &"view") == member.body.get_instance_id()


## Authored replay destinations remain until replaced. A live decision is
## valid for one step, on the same driver. Interrupt before submitting again.
func submit_goal(member: Member, goal: Vector3, action: StringName) -> bool:
	var tick := Engine.get_physics_frames()
	if tick == _tick or not goal.is_finite() or action == &"" or not _valid(member) \
			or member.controlled() or member.intent_tick == tick:
		return false
	if action != member.action:
		member.stride.cancel()
	member.action = action
	member.goal = goal
	member.intent_tick = tick
	member._driver = member.body._slime.motion_input if member.body else null
	return true


func interrupt(member: Member) -> bool:
	if not _valid(member) or member.controlled():
		return false
	_cancel_goal(member)
	if member.body:
		member.body._slime.motion_input.discard_for_transfer()
	return true


func _cancel_goal(member: Member) -> void:
	member.goal = Vector3.INF
	member.intent_tick = -1
	member._driver = null
	member.stride.cancel()


func _mass(member: Member) -> float:
	return float(_profile.body.mass_kg) * member.volume + member.load_kg


func _promote(member: Member, at := Vector3.INF) -> bool:
	if not at.is_finite():
		at = ground.supported_center(member.handle)
	if not at.is_finite():
		failed_preparations += 1
		return false
	var body := Water.new()
	var velocity := member.velocity + member.pending_impulse / _mass(member)
	body.setup(_profile, at, velocity, member.volume, _water)
	if not body.has_node("Slime"):
		body.free()
		failed_preparations += 1
		return false
	body.set_cargo_load(member.load_kg)
	body._slime.motion_input = MotionInput.new(MotionInput.Source.GOAL)
	body._slime.face_yaw = member.heading

	_player.get_parent().add_child(body)
	# Jolt clears vertex velocities on placement. Flush it before the first
	# controller tick applies the transferred velocity and pending impulse.
	body._slime.force_update_transform()
	if not _bind_motor(member, body):
		body.free()
		failed_preparations += 1
		return false
	member.body = body
	member.view = Objects.lookup(body)
	member.velocity = velocity
	member.recoil = Vector3.ZERO
	member.pending_impulse = Vector3.ZERO
	ground.occupants.relocate(member.handle, at)
	member.last_switch = _tick
	full_count += 1
	switches += 1
	return true


func _bind_motor(member: Member, body: Water) -> bool:
	if not member.resident:
		var scheduler := ActorLOD.new()
		scheduler.attach(body, member.logical.query().key)
		return Runtime.attach_view(member.logical, body, scheduler)
	# The living resident keeps its behavior tree and scheduled view.
	if not Objects.bind(body, body, &"companion", member.logical.query(member.resident).key):
		return false
	var lease: Objects = Objects.lookup(body)
	lease.entity = member.handle
	return _world.entities.write(member.handle, &"SlimePhysics.motor", body.get_instance_id())


func _demote(member: Member) -> bool:
	if member.body.touches_water() or not member.body._slime.can_release_ground_body():
		return false
	var at := ground.supported_center(member.handle, member.body.body_rid())
	if not at.is_finite() or not member.view.release(member.body):
		return false
	if member.resident:
		_world.entities.write(member.handle, &"SlimePhysics.motor", 0)
	# Remove the collider and its solver now. The logical actor owns its row.
	member.body.free()
	member.body = null
	member.view = null
	member.last_switch = _tick
	var horizontal := member.velocity.slide(Vector3.UP)
	if member.goal.is_finite() and not (member.goal - at).slide(Vector3.UP).is_zero_approx():
		member.stride.begin(member.action, 0.0, member.heading)
		member.stride.speed = horizontal.length()
	else:
		member.recoil = horizontal
	ground.occupants.relocate(member.handle, at)
	full_count -= 1
	switches += 1
	return true


func _earlier(a: Member, b: Member) -> bool:
	if a.arrival != b.arrival:
		return a.arrival < b.arrival
	if a.score != b.score:
		return a.score < b.score
	return _acts_before(a, b)


## Once at a physics boundary. Changing the controller is a separate operation
## after the target has initialized. The caller keeps the current driver on failure.
func step(delta: float, takeover := 0, contacts: Dictionary[int, ExactContact] = {}) -> bool:
	var tick := Engine.get_physics_frames()
	if tick == _tick or not is_instance_valid(_player) or Runtime.find(_player) != _world \
			or ground.occupants.current_slot(_player.entity) < 0 \
			or delta <= 0.0 or not is_finite(delta):
		return false
	for member in _members:
		if not _valid(member):
			return false
	_tick = tick
	switches = 0
	protected_reasons.clear()
	var focus: Vector3 = _player.body.body_center()
	sync_player()
	full_count = int(_player.body is Water)
	var pinned := full_count
	var request: Member
	for member in _members:
		if member.handle == takeover:
			request = member
		if member.intent_tick >= 0 and (member.intent_tick != tick or (member._driver != null and (
				not member.body or member.body._slime.motion_input != member._driver))):
			_cancel_goal(member)
		if member.body:
			full_count += 1
			ground.occupants.relocate(member.handle, member.body.body_center())
			member.velocity = member.body.body_velocity()
			member.heading = member.body._slime.face_yaw
			if member.controlled():
				focus = center(member)
				_cancel_goal(member)

	var required: Array[Member] = []
	var optional: Array[Member] = []
	var active: Array[Member] = []
	var dwell := ceili(Engine.physics_ticks_per_second * RESIDENCE_SECONDS)
	# One boundary to initialize, one to drive. If releasing a cage exhausts
	# this tick's budget, allow a separate step for the replacement.
	var release_first := full_count >= max_full_soft_bodies and max_transitions_per_tick == 1
	var horizon := delta * (2 + int(release_first))
	for member in _members:
		member.arrival = INF
		if member.controlled() or member.require_full != &"" or member.pending_impulse.y != 0.0:
			required.append(member)
			protected_reasons.append(&"controlled" if member.controlled() else (
					member.require_full if member.require_full != &"" else &"impulse"))
			continue
		if member == request:
			continue
		if member.last_switch >= 0 and tick - member.last_switch < dwell:
			if member.body:
				pinned += 1
			continue
		var at := center(member)
		member.score = at.distance_squared_to(focus)
		if member.body:
			member.score /= EXIT_RATIO * EXIT_RATIO
			active.append(member)
		if not contacts.is_empty() and contacts.get(member.handle) != null:
			var size := ground.occupants.radii[ground.occupants.slot(member.handle)]
			member.arrival = contacts[member.handle].arrival(at, member.velocity, size, horizon)
		if member.arrival == INF and member.score > full_body_distance * full_body_distance:
			continue
		# Bound the ranked list by the solver budget even in one dense group.
		if optional.size() >= max_full_soft_bodies and not _earlier(member, optional[-1]):
			continue
		# A blocked forecast must not displace an already working solver.
		if not member.body and member.arrival < INF:
			if max_transitions_per_tick == 0 or pinned >= max_full_soft_bodies:
				continue
			if not ground.supported_center(member.handle).is_finite():
				failed_preparations += 1
				continue
		if optional.size() >= max_full_soft_bodies:
			optional.pop_back()
		optional.insert(optional.bsearch_custom(member, _earlier), member)
	# Check clearance before evicting any optional solver for a takeover.
	var landing := Vector3.INF
	if request and request not in required and not request.body:
		landing = ground.supported_center(request.handle)
		if not landing.is_finite():
			failed_preparations += 1
			request = null
	var reserve := int(request != null and request not in required)
	var room := maxi(0, max_full_soft_bodies - pinned - required.size() - reserve)
	if optional.size() > room:
		optional.resize(room)
	active.sort_custom(_earlier)
	var optional_changes := 0
	for i in range(active.size() - 1, -1, -1):
		if optional_changes >= max_transitions_per_tick:
			break
		if active[i] not in optional and _demote(active[i]):
			optional_changes += 1
	for member in required:
		if not member.body:
			_promote(member)
	if landing.is_finite() and full_count < max_full_soft_bodies and optional_changes < max_transitions_per_tick:
		if _promote(request, landing):
			optional_changes += 1
	peak_overrun = maxi(peak_overrun, full_count - max_full_soft_bodies)
	for member in optional:
		if full_count >= max_full_soft_bodies or optional_changes >= max_transitions_per_tick:
			break
		if not member.body and _promote(member):
			optional_changes += 1
	for member in _members:
		if member.body:
			_flush_moves(delta)
		_drive(member, delta)
	_flush_moves(delta)
	return true


func _drive(member: Member, delta: float) -> void:
	var at := center(member)
	if member.body:
		var cage := member.body._slime
		if not member.pending_impulse.is_zero_approx() and cage._initialized:
			cage.apply_central_impulse(member.pending_impulse)
			member.pending_impulse = Vector3.ZERO
		if not member.controlled():
			var goal := member.goal
			if member.intent_tick == _tick:
				# A solved cage continues moving after the driver releases the
				# direction. Include braking travel in its lookahead.
				var speed := member.velocity.slide(Vector3.UP).length()
				var braking := speed * speed / (2.0 * member.brake)
				var remaining := (goal - at).slide(Vector3.UP).length()
				goal = ground.steering_goal(member.handle, goal, member.pace * delta + braking) \
						if remaining > braking else Vector3.INF
			cage.motion_input.follow(at, goal)
		return
	var offset := (member.goal - at).slide(Vector3.UP) if member.goal.is_finite() else Vector3.ZERO
	if offset.is_zero_approx() and member.pending_impulse == Vector3.ZERO and member.recoil == Vector3.ZERO:
		member.velocity = Vector3.ZERO
		member.stride.cancel()
		return
	var drive := member.stride.travel(member.action, not offset.is_zero_approx(),
			0.0 if member.action == &"Escape" else 0.10, delta)
	var distance := member.stride.stride(offset.length(), member.pace * drive, member.acceleration, delta)
	var step := offset.normalized() * distance
	# Ordinary horizontal hits use the same checked sweep as steering. A
	# vertical impulse stays pending until its required cage is available.
	if member.pending_impulse.y == 0.0 and member.pending_impulse != Vector3.ZERO:
		member.recoil += member.pending_impulse / _mass(member)
		member.pending_impulse = Vector3.ZERO
	var forced := member.recoil != Vector3.ZERO
	if forced:
		step += member.recoil * delta
		member.recoil = member.recoil.move_toward(Vector3.ZERO, member.brake * delta)
	var goal := Vector3.INF if forced else member.goal
	if member.resident and not step.is_zero_approx():
		_moves.append(member.handle, step, goal)
		_moving.append(member)
		_origins.append(at)
		return
	_finish_motion(member, at, delta, step.is_zero_approx() or ground.move(member.handle, step, goal))


func _flush_moves(delta: float) -> void:
	if _moving.is_empty():
		return
	ground.move_batch(_moves)
	for i in _moving.size():
		_finish_motion(_moving[i], _origins[i], delta, _moves.accepted[i] != 0)
	_moves.clear()
	_moving.clear()
	_origins.clear()


func _finish_motion(member: Member, at: Vector3, delta: float, moved: bool) -> void:
	if not moved:
		member.stride.cancel()
		member.recoil = Vector3.ZERO
	member.velocity = (center(member) - at) / delta
	if not member.velocity.is_zero_approx():
		member.heading = atan2(member.velocity.x, member.velocity.z)
