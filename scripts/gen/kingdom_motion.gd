@tool
extends RefCounted

## Rigid pivots inside the existing surface MultiMeshes. Keep only the moving
## pieces after generation. A hand and its tool always share the same pivot.
enum Action { SAILS, LOOK, OFFER, SIP, STRIKE, LOAD, WALK, BOOT, LEG, GRAZE, FLICK, CAT, TAIL }

const Pool := preload("res://scripts/activity/pose_pool.gd")
const STRIDE := 0.52
const STEPS := 6
const STEP_TIME := 0.43
const LEG_TIME := (STEPS + 1) * STEP_TIME
const PIVOTS := 4
const TURN_STEP_TIME := 0.22
const TRIP := LEG_TIME + (PIVOTS + 1) * TURN_STEP_TIME + 0.36
const STANCE := 0.124

var joints: Array[Joint] = []
var time := 0.0
var rotation := 0.0
var awaiting_batches := false
var awaiting_workers := false
var workers: Array[Worker] = []
var worker: Worker
var _loose: Array[Joint] = []
var _people: Array[Parts] = []
var _phases: Dictionary[float, Pool.Slot] = {}
var shared_strides := 0
var stationary_skips := 0
var sampled := 0


## The actor writes a local pose. The batch retains the existing geometry
## and per-piece joint indices, including the tools held in each hand.
class Worker:
	var frame: Transform3D
	var role: StringName
	var body := Transform3D.IDENTITY
	var activity := &"work"
	var feet := 0.0
	var boots: Array[Transform3D] = []
	var moving := false
	var character: Node3D
	var pose_interval := 0.0
	var pose_sleeping := false
	var next_pose := 0.0
	var update_pose := true
	var detail: Pool.Slot
	var priority := Pool.Priority.ASLEEP
	var requested := 0
	var next_gesture := 0.0

	func commit_travel(intent: StringName, distance: float) -> void:
		activity = intent
		moving = distance > 0.00001
		feet = 2.0 * STEP_TIME + fposmod(feet + distance * STEP_TIME / STRIDE, 2.0 * STEP_TIME)


class Parts:
	var actor: Worker
	var lower: Array[Joint] = []
	var upper: Array[Joint] = []
	var standard := false
	var initialized := false
	var last_activity := &""


func begin_worker(frame: Transform3D, role: StringName) -> void:
	worker = Worker.new()
	worker.frame = frame
	worker.role = role
	workers.append(worker)


class Piece:
	var group: String
	var mesh: MultiMesh
	var index: int
	var local: Transform3D


class Joint:
	var worker: Worker
	var action: Action
	var offset: float
	var parent: Joint
	var rest: Transform3D
	var inverse: Transform3D
	var pose: Transform3D
	var pieces: Array[Piece] = []

	func include(group: String, transforms: Array[Transform3D]) -> void:
		var piece := Piece.new()
		piece.group = group
		piece.index = transforms.size() - 1
		piece.local = inverse * transforms.back()
		pieces.append(piece)


func pivot(action: Action, frame: Transform3D, at: Vector3, offset := 0.0, parent: Joint = null) -> Joint:
	var joint := Joint.new()
	joint.worker = worker
	joint.action = action
	joint.offset = offset
	joint.parent = parent
	joint.pose = frame.translated_local(at)
	joint.rest = parent.inverse * joint.pose if parent else joint.pose
	joint.inverse = joint.pose.affine_inverse()
	joints.append(joint)
	return joint


## Split only the render copy, after cache lookup and district partitioning.
## Remap the remaining joints too when a material is shared with a windmill.
func extract_workers(groups: Dictionary) -> Dictionary:
	var moving := {}
	var required := {}
	for joint in joints:
		for piece in joint.pieces:
			moving.get_or_add(piece.group, {})[piece.index] = piece
			if joint.worker:
				required.get_or_add(piece.group, {})[piece.index] = true
	var residents := {}
	for key: String in required:
		var source: Dictionary = groups[key]
		var id := "Residents_" + key
		var fixed := _empty_batch(source)
		var people := _empty_batch(source)
		for i in source.poses.size():
			var worker_slot: bool = required[key].has(i)
			var dest := people if worker_slot else fixed
			var piece: Piece = moving[key].get(i)
			if piece:
				piece.group = id if worker_slot else key
				piece.index = dest.poses.size()
			dest.poses.append(source.poses[i])
			dest.tints.append(source.tints[i])
			if source.has("custom_data") and i < source.custom_data.size():
				dest.custom_data.append(source.custom_data[i])
		residents[id] = people
		if fixed.poses.is_empty():
			groups.erase(key)
		else:
			groups[key] = fixed
	awaiting_workers = not residents.is_empty()
	return residents


static func _empty_batch(source: Dictionary) -> Dictionary:
	return {"mesh": source.mesh, "family": source.family, "poses": [] as Array[Transform3D],
			"tints": PackedColorArray(), "custom_data": PackedColorArray()}


func bind(surface: Node3D, workers_only := false) -> void:
	if workers_only:
		awaiting_workers = false
	else:
		awaiting_batches = false
	for joint in joints:
		if (workers_only and not joint.worker) or (joint.worker and awaiting_workers):
			continue
		for piece in joint.pieces:
			var batch := surface.get_node(piece.group) as MultiMeshInstance3D
			piece.mesh = batch.multimesh
	_partition()


## Compile each worker's hierarchy after every streamed bind, including recipes
## restored from disk. Keep unowned blades, animals and custom gaits independent.
func _partition() -> void:
	_people.clear()
	_loose.clear()
	_phases.clear()
	var mapped := {}
	for actor in workers:
		var parts := Parts.new()
		parts.actor = actor
		if actor.detail:
			actor.detail.stationary = false
		actor.next_pose = 0.0
		mapped[actor] = parts
		_people.append(parts)
	for joint in joints:
		if not joint.worker:
			_loose.append(joint)
			continue
		var parts: Parts = mapped[joint.worker]
		if joint.action in [Action.WALK, Action.BOOT, Action.LEG]:
			parts.lower.append(joint)
		else:
			parts.upper.append(joint)
	for parts in _people:
		var line := parts.lower
		parts.standard = line.size() == 5 and line[0].action == Action.WALK \
				and line[1].action == Action.BOOT and line[1].offset == -1.0 \
				and line[2].action == Action.LEG and line[2].offset == -1.0 \
				and line[3].action == Action.BOOT and line[3].offset == 1.0 \
				and line[4].action == Action.LEG and line[4].offset == 1.0


func advance(delta: float, wind_speed: float) -> void:
	if awaiting_batches:
		return
	time += delta
	# Integrate the hub angle so a wind change cannot jump the blades.
	rotation = fposmod(rotation + delta * clampf(wind_speed * 0.2, 0.0, 1.22), TAU)
	if not workers.is_empty() and _people.is_empty():
		_partition()
	for joint in (joints if workers.is_empty() else _loose):
		joint.pose = joint.rest * _motion(joint)
		if joint.parent:
			joint.pose = joint.parent.pose * joint.pose
		for piece in joint.pieces:
			piece.mesh.set_instance_transform(piece.index, joint.pose * piece.local)
	if awaiting_workers or _people.is_empty():
		return
	_phases.clear()
	for parts in _people:
		var actor := parts.actor
		actor.update_pose = not actor.pose_sleeping and (actor.pose_interval == 0.0 or time >= actor.next_pose)
		if not actor.update_pose:
			continue
		actor.next_pose = time + actor.pose_interval
		var seat := actor.detail
		var independent := actor.priority == Pool.Priority.CRITICAL
		var reduced := not seat and actor.priority > Pool.Priority.ASLEEP and actor.priority < Pool.Priority.NEAR
		var old_root := parts.lower[0].pose if reduced and parts.standard else Transform3D.IDENTITY
		if seat and seat.stationary and not independent and not actor.moving and actor.body == seat.body:
			stationary_skips += 1
		else:
			actor.boots.clear()
			var stride: Pool.Slot
			if seat:
				seat.stationary = not actor.moving and not independent
				seat.body = actor.body
				if actor.moving and parts.standard and not independent:
					stride = _stride(actor.feet, seat)
			_lower(parts, stride)
		# Only background gestures can yield a slot. Keep every root, foot
		# contact, near or urgent presentation at the original cadence.
		if reduced and parts.standard:
			if parts.initialized and time < actor.next_gesture and not actor.moving \
					and old_root == parts.lower[0].pose and actor.activity == parts.last_activity:
				continue
			actor.next_gesture = time + actor.pose_interval * 2.0
			parts.last_activity = actor.activity
		for joint in parts.upper:
			var pose := joint.rest * _motion(joint)
			if joint.parent:
				pose = joint.parent.pose * pose
			if parts.initialized and joint.pose == pose:
				continue
			joint.pose = pose
			for piece in joint.pieces:
				piece.mesh.set_instance_transform(piece.index, joint.pose * piece.local)
		parts.initialized = true


func _stride(phase: float, seat: Pool.Slot) -> Pool.Slot:
	var previous: Pool.Slot = _phases.get(phase)
	if previous:
		shared_strides += 1
		return previous
	# Exact phase, this rig version and this advance only. Both shins
	# reuse the corresponding boot solution, never a rounded phase.
	var clock := time
	time = phase
	var left := _walk(Action.BOOT, -1.0)
	var right := _walk(Action.BOOT, 1.0)
	time = clock
	if seat.gait.is_empty():
		seat.gait.resize(4)
	seat.gait[0] = left
	seat.gait[1] = _shin(left.basis, left.origin)
	seat.gait[2] = right
	seat.gait[3] = _shin(right.basis, right.origin)
	_phases[phase] = seat
	sampled += 1
	return seat


func _lower(parts: Parts, stride: Pool.Slot) -> void:
	var i := 0
	for joint in parts.lower:
		var motion := stride.gait[i - 1] if stride and i else _motion(joint)
		i += 1
		joint.pose = joint.rest * motion
		if joint.parent:
			joint.pose = joint.parent.pose * joint.pose
		if joint.action == Action.BOOT:
			parts.actor.boots.append(joint.pose)
		for piece in joint.pieces:
			piece.mesh.set_instance_transform(piece.index, joint.pose * piece.local)


# Ease into a gesture, keep the pose for a moment and let it settle.
static func _gesture(t: float, rise: float, hold: float, end: float) -> float:
	return smoothstep(0, rise, t) - smoothstep(hold, end, t)


func _motion(joint: Joint) -> Transform3D:
	var t := time + joint.offset
	var turn := Basis.IDENTITY
	var actor := joint.worker
	if actor:
		if joint.action == Action.WALK:
			return actor.body
		if joint.action in [Action.LEG, Action.BOOT]:
			if not actor.moving:
				return Transform3D.IDENTITY
			var clock := time
			time = actor.feet
			var foot := _walk(joint.action, joint.offset)
			time = clock
			return foot
		if actor.activity != &"work":
			if joint.action == Action.LOOK:
				var tilt := 0.41 if actor.activity == &"rest" else 0.18 * sin(t * 4.2)
				return Transform3D(Basis(Vector3.RIGHT, tilt), Vector3.ZERO)
			if actor.activity == &"meal" and joint.action in [Action.SIP, Action.OFFER]:
				var bite := _gesture(fposmod(t, 3.5), 0.75, 1.55, 2.24)
				return Transform3D(Basis(Vector3.RIGHT, -0.94 * bite), Vector3.ZERO)
			return Transform3D.IDENTITY
	match joint.action:
		Action.SAILS:
			turn = Basis(Vector3.FORWARD, rotation + 0.085 * sin(rotation))
		Action.LOOK:
			var glance := _gesture(fposmod(t, 5.7), 0.66, 1.64, 2.38)
			var nod := _gesture(fposmod(t, 3.77), 0.25, 0.48, 0.86)
			turn = Basis(Vector3.UP, 0.38 * glance - 0.12 + 0.12 * sin(t * 1.61))
			turn *= Basis(Vector3.RIGHT, 0.21 * nod + 0.05 * sin(2.2 * t))
		Action.OFFER:
			var offer := _gesture(fposmod(t, 3.86), 0.64, 1.38, 2.07)
			turn = Basis(Vector3.RIGHT, -0.67 * offer)
		Action.SIP:
			var sip := _gesture(fposmod(t, 5.38), 0.77, 1.48, 2.27)
			turn = Basis(Vector3.UP, 0.43 * sip - 0.15) * Basis(Vector3.RIGHT, 0.32 - 0.7 * sip)
		Action.STRIKE:
			# Two blows, then a pause to check the iron. The rest pose is contact.
			var cycle := fposmod(t, 3.14)
			var lift := _gesture(cycle, 0.61, 0.74, 0.96) + 0.84 * _gesture(cycle - 1.14, 0.46, 0.53, 0.73)
			turn = Basis(Vector3.BACK, 0.25 * lift) * Basis(Vector3.RIGHT, -1.03 * lift)
		Action.LOAD:
			var lean := _gesture(fposmod(t, 4.55), 0.97, 1.31, 2.41)
			turn = Basis(Vector3.RIGHT, 0.23 * lean - 0.042)
		Action.WALK, Action.BOOT, Action.LEG:
			return _walk(joint.action, joint.offset)
		Action.GRAZE:
			# Lower the muzzle around the base of the neck, then nibble.
			var eat := _gesture(fposmod(t, 5.9), 0.82, 3.61, 4.43)
			turn = Basis(Vector3.UP, 0.31 * sin(1.62 * t))
			turn *= Basis(Vector3.RIGHT, -0.33 + eat * (1.28 + 0.074 * sin(t * 9.2)))
		Action.FLICK:
			var flick := _gesture(fposmod(t, 2.73), 0.14, 0.16, 0.4)
			turn = Basis(Vector3.RIGHT, 0.92 * flick)
		Action.CAT:
			var watch := _gesture(fposmod(t, 6.12), 0.76, 2.02, 2.59)
			turn = Basis(Vector3.UP, -0.57 * watch + 0.2 * sin(t * 1.49))
			turn *= Basis(Vector3.RIGHT, 0.19 * sin(t * 1.81))
		Action.TAIL:
			turn = Basis(Vector3.RIGHT, 0.64 * sin(2.71 * t) + 0.22 * sin(4.26 * t))
	return Transform3D(turn, Vector3.ZERO)


# The porter follows a short, clear line between the hay cart and the arch.
# Start and finish with a half step. Only the swinging foot advances over
# the ground. Its partner stays planted until the next transfer of weight.
func _walk(action: Action, side: float) -> Transform3D:
	var clock := fposmod(time, TRIP * 2.0)
	var back := clock >= TRIP
	var leg := fposmod(clock, TRIP)
	var turning := leg >= LEG_TIME
	var count := PIVOTS if turning else STEPS
	var progress := maxf(0, leg - LEG_TIME - 0.18) / TURN_STEP_TIME if turning else leg / STEP_TIME
	var step := mini(floori(progress), count)
	var u := minf(1, progress - step)
	var along := step - 0.5 + u
	if step == 0:
		along = 0.5 * u * u
	elif step == count:
		along = count - 0.5 * (1.0 - u) * (1.0 - u)
	var rise := sin(PI * u)
	var bob := (0.021 if turning else 0.041) * rise * rise
	if action == Action.WALK:
		var angle := PI if back else 0.0
		if turning:
			angle += PI * along / PIVOTS
		var travel: float = STEPS if turning else along
		return Transform3D(Basis(Vector3.UP, angle),
				Vector3(0, bob, (STEPS - travel if back else travel) * STRIDE))
	var swing := (step % 2 == 0) == (side > 0)
	var foot := float(step)
	if swing:
		foot = lerpf(maxf(0, step - 1), minf(count, step + 1), smoothstep(0, 1, u))
	var lift := (0.115 * rise if swing else 0.0) - bob
	var ankle := Vector3(0, lift, (foot - along) * STRIDE)
	var toe := Basis.IDENTITY
	if turning:
		toe = Basis(Vector3.UP, (foot - along) * PI / PIVOTS)
		ankle = (toe.x - Vector3.RIGHT) * (side * STANCE) + Vector3.UP * lift
	if action == Action.BOOT:
		return Transform3D(toe, ankle)
	return _shin(toe, ankle)


static func _shin(toe: Basis, ankle: Vector3) -> Transform3D:
	var shin := toe.inverse() * (Vector3.UP * 0.41 - ankle)
	var tilt := Basis(Quaternion(Vector3.UP, shin.normalized()))
	return Transform3D(tilt.scaled_local(Vector3(1, shin.length() / 0.41, 1)), Vector3.ZERO)
