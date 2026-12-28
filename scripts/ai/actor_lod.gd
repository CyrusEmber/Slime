extends VisibleOnScreenNotifier3D

## Owned by the actor. Never disable the actor's physics or use camera visibility for sight.
const Selector := preload("res://scripts/ai/utility_selector.gd")
const GROUP := &"island_ai_lod"
const Schedule := preload("res://scripts/activity/schedule.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")
const Queries := preload("res://scripts/activity/physics_batch.gd")
const DEFAULT_RATES := {"pose": Schedule.POSE, "routine": Schedule.ROUTINE}
const NEAR_SQ := Schedule.NEAR_SQ
const FAR_SQ := Schedule.FAR_SQ

## LEGACY uses the closer observer for both channels. ACTIVE and PAUSABLE
## separate player-driven decisions from camera-driven pose updates.
enum Mode { LEGACY, ACTIVE, PAUSABLE }
enum Step { NEARBY = 1, DECIDE = 2, POSE = 4, REFRESH = 8 }

var visual_level := Schedule.Level.FULL
var near := true
## Simulation level. Sleeping only describes pose suppression.
var level := Schedule.Level.FULL
var identity := 0
var sleeping := false
var pose_due := true
var pose_delta := 0.0
var pose_interval := 0.0
var last_tick := -1
var decisions := 0
var decision_usec := 0
var _elapsed := 0.0
var _phase := 0
var _runtime: Runtime
var _source := ""
var _scheduled := false
var _last_decision := -1
var _added_draw := -1
var _profile_version := -1
var _pose_level := -1
var _pose_hz := 0
var _routine_hz := 0


## _ready reads the scheduling identity immediately when the actor is in the tree.
func attach(actor: Node3D, identity_parts: Array) -> void:
	identity = hash(identity_parts)
	const WorldObject := preload("res://scripts/world/world_object.gd")
	if not WorldObject.lookup(actor):
		WorldObject.bind(actor, actor, StringName(identity_parts[0]), identity_parts)
	actor.add_child(self)


func _ready() -> void:
	add_to_group(GROUP)
	_phase = Schedule.phase(identity if identity else hash(get_parent().name))
	_runtime = Runtime.find(self) as Runtime
	_profile_version = -1
	aabb = AABB(Vector3(-1.2, -1.0, -1.2), Vector3(2.4, 3.6, 2.4))
	_added_draw = Engine.get_frames_drawn()


## A true result requests selection. Only PAUSABLE owners may suspend
## movement, after checking their own live interrupt conditions.
func begin(delta: float, player: Vector3, urgent: bool, view: Schedule.View = null,
		mode := Mode.LEGACY) -> bool:
	var start := Time.get_ticks_usec() if _runtime and _runtime.audit else 0
	if not view:
		view = Schedule.capture(get_viewport())
	# Combine both decisions using the live interrupt state. Keep the owners'
	# clocks here so audit and reference steps can resume on any tick.
	if Queries.actors and not start:
		var result: Vector4i = Queries.actors.actor_step(self, view, player, urgent, mode, NEAR_SQ, FAR_SQ,
				_runtime.profile if _runtime else DEFAULT_RATES, _added_draw, last_tick, _last_decision,
				_phase, level, visual_level)
		last_tick = view.tick
		# An unchanged dormant result already has zero accumulated time,
		# no pose due, and FAR pose rates. Profile edits still refresh them.
		if result.x == Schedule.Level.DORMANT and level == result.x \
				and _profile_version == (_runtime.version if _runtime else 0):
			return false
		var before := level
		near = bool(result.w & Step.NEARBY)
		level = result.x
		visual_level = result.y
		sleeping = visual_level == Schedule.Level.BACKGROUND
		pose_due = bool(result.w & Step.POSE)
		if result.z < 0:
			_pose_level = -1
			pose_interval = 0.0
		else:
			_refresh_rates(before, result.z, _runtime.version if _runtime else 0)
		if sleeping:
			_elapsed = 0.0
		else:
			_elapsed = delta if result.w & Step.REFRESH else _elapsed + delta
			if pose_due:
				pose_delta = _elapsed
				_elapsed = 0.0
		return bool(result.w & Step.DECIDE)
	var point := global_position
	var player_sq := point.distance_squared_to(player)
	var eye_sq := point.distance_squared_to(view.eye)
	var distance := minf(player_sq, eye_sq)
	var tick := view.tick
	var gap := last_tick != tick - 1
	last_tick = tick
	near = distance <= NEAR_SQ
	var previous := level
	var previous_visual := visual_level
	# Guard contact and attack timing read live bones and animation time.
	if near or urgent:
		level = Schedule.Level.FULL
		visual_level = Schedule.Level.FULL
		sleeping = false
		_pose_level = -1
		pose_interval = 0.0
		pose_delta = delta
		_elapsed = 0.0
		pose_due = true
		if start:
			_observe(start, _last_decision != tick, urgent, gap or previous != level)
		return _last_decision != tick
	sleeping = view.visibility_known and view.draw > _added_draw and not is_on_screen()
	var split := mode != Mode.LEGACY
	var pose_distance := eye_sq if split and view.camera_id else distance
	var base := Schedule.Level.MEDIUM if pose_distance <= FAR_SQ else Schedule.Level.FAR
	visual_level = Schedule.Level.BACKGROUND if sleeping else base
	if sleeping:
		level = Schedule.Level.DORMANT if mode == Mode.PAUSABLE and distance > FAR_SQ else Schedule.Level.BACKGROUND
	elif split:
		level = Schedule.Level.MEDIUM if player_sq <= FAR_SQ else Schedule.Level.FAR
	else:
		level = base
	var wake := gap or level < previous
	var version := _runtime.version if _runtime else 0
	_refresh_rates(previous, base, version)
	var rate := Engine.physics_ticks_per_second
	var due := level != Schedule.Level.DORMANT and Schedule.due(tick, _phase, _routine_hz, rate, _last_decision, wake)
	pose_due = false
	if sleeping:
		_elapsed = 0.0
	else:
		var refresh := gap or visual_level < previous_visual
		_elapsed = delta if refresh else _elapsed + delta
		pose_due = refresh or Schedule.due(tick, _phase, _pose_hz, rate)
		if pose_due:
			pose_delta = _elapsed
			_elapsed = 0.0
	if start:
		_observe(start, due, urgent, wake)
	return due


func _refresh_rates(previous: int, base: int, version: int) -> void:
	if previous != level or _pose_level != base or _profile_version != version:
		_profile_version = version
		_pose_level = base
		_pose_hz = _runtime.profile.pose[base] if _runtime else Schedule.POSE[base]
		_routine_hz = _runtime.profile.routine[level] if _runtime else Schedule.ROUTINE[level]
		pose_interval = 1.0 / _pose_hz


func _observe(start: int, due: bool, urgent: bool, wake: bool) -> void:
	var elapsed := Time.get_ticks_usec() - start
	_scheduled = due
	if _source.is_empty():
		# Inner classes and generated rigs have no script path. Use the
		# nearest named script in the owner hierarchy once per observer.
		var parent := get_parent()
		while parent:
			var script: Script = parent.get_script()
			if script and not script.resource_path.is_empty():
				_source = script.resource_path.get_file()
				break
			parent = parent.get_parent()
		if _source.is_empty():
			_source = get_parent().get_class()
	_runtime.audit.decision(_source, level, due, pose_due, urgent, wake, elapsed, visual_level)


## Preserve BTPlayer's manual tick, leaf lifecycle and updated signal on reuse.
func tick_tree(brain: BTPlayer, selector: Selector, delta: float, select: bool) -> void:
	if select:
		decide(brain, delta)
	else:
		selector.reuse_once = true
		brain.update(delta)


## Includes the selected action on decision ticks, excludes reused actions and skinning.
func decide(controller: Object, delta: float) -> void:
	var previous := _last_decision
	_last_decision = last_tick
	var start := Time.get_ticks_usec()
	if controller is BTPlayer:
		controller.update(delta)
	else:
		controller.step(delta)
	var elapsed := Time.get_ticks_usec() - start
	decision_usec += elapsed
	decisions += 1
	if _runtime and _runtime.audit:
		var after := maxi(_runtime.audit.start, previous)
		_runtime.audit.delivered(_source, elapsed, maxi(0, last_tick - after), _scheduled)
