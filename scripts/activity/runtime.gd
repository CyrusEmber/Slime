extends RefCounted

## Owned by one world root. Descendants resolve the service once on attachment.
const Objects := preload("res://scripts/world/world_object.gd")
const Presets := preload("res://scripts/activity/presets.gd")
const Audit := preload("res://scripts/activity/audit.gd")
const KEY := &"_world_activity"
const MAX_DEFERRAL := 3
const PHASE_FAMILIES := [&"companion", &"resident", &"depths"]
const CAPTURE := &"slime_activity"
# A debug connection can outlive a world. Nothing is sent to vanilla debuggers.
static var _observing: bool = "res://addons/world_activity/plugin.cfg" in ProjectSettings.get_setting(
		"editor_plugins/enabled", PackedStringArray())
var _listening := false
var audit: Audit
# A world keeps its initial layout. A live school never switches from a pose.
var lake_fields := LakeFields.new()
# Shared by descendants of this world only. Dedicated indexes keep their own rows.
var entities := new_store(lake_fields)
var _scheduled := entities.compile_query([&"scheduled"]) if entities else 0
var actor_query := entities.compile_query([&"agent", &"view", &"scheduled", &"actor_phase"]) if entities else 0
var phase_family := StringName(OS.get_environment("SLIME_ECS_ACTOR_PHASE")) if OS.has_environment(
		"SLIME_ECS_ACTOR_PHASE") else &"default"
var use_actor_clocks := OS.get_environment("SLIME_ECS_ACTOR_CLOCKS") == "1"
var clock_query := 0
# Synchronous scratch only. Each scheduler consumes its result before a
# behavior callback can ask the same world to advance a different actor.
var pose_output: Variant
var _observers := {}
var _preview_base := {}
var error_field := ""
var residency := preload("res://scripts/activity/residency.gd").new()
var poses := preload("res://scripts/activity/pose_pool.gd").new()
var particles := preload("res://scripts/activity/particles.gd").new()
var voices := preload("res://scripts/audio/virtual_voices.gd").new()
var profile := Presets.validated(Presets.DEFAULTS)
var version := 1
# A discarded debugger preview must never become the next GM undo target.
var _committed := profile
var _previous := {}
var _pending := {}
var _owner: WeakRef
var _frame := -1
var _deadline := 0
var _waiting: Dictionary[StringName, Vector2i] = {}
var _limits := {}
var _forced := {}
var frames := 0
var deferred := 0
var over_budget := 0
var max_wait := 0


class LakeFields:
	const SCHOOL := {&"order": 0, &"origin": Vector3.ZERO, &"member": 0, &"surface": 0.0}
	const MOTION := {&"position": Vector3.ZERO, &"speed": 0.0, &"yaw": 0.0, &"phase": 0.0}
	const BEHAVIOR := {
		&"action": 0, &"elapsed": 0.0, &"clock": 0.0, &"cooldown": 0.0, &"flee": Vector3.ZERO, &"fed": 0,
	}

	var grouped: bool
	var swans: bool
	var key: Dictionary[StringName, StringName] = {}
	var inputs := {}
	var state := {}

	func _init(use_groups := OS.get_environment("SLIME_ECS_GROUP_KOI") != "0") -> void:
		grouped = use_groups
		swans = grouped and OS.get_environment("SLIME_ECS_SWAN_MOTION") == "1"
		_map("KoiSchoolMember", SCHOOL, inputs)
		_map("LakeMotion", MOTION, state)
		_map("KoiBehavior", BEHAVIOR, state)
		key.make_read_only()
		inputs.make_read_only()
		state.make_read_only()

	func _map(component: String, defaults: Dictionary, destination: Dictionary) -> void:
		var prefix := component + "." if grouped else "koi_"
		for suffix in defaults:
			var name := StringName(prefix + suffix)
			key[suffix] = name
			destination[name] = defaults[suffix]

	func register(store: SlimeECS) -> bool:
		if grouped:
			return store.define_group(&"KoiSchoolMember", SCHOOL, 0, [&"region"]) \
					and store.define_group(&"LakeMotion", MOTION) \
					and store.define_group(&"KoiBehavior", BEHAVIOR, 0, [&"KoiSchoolMember", &"LakeMotion"])
		for field in inputs:
			if not store.define(field, inputs[field], 0, [&"region"]):
				return false
		for field in state:
			if not store.define(field, state[field], 0, [key.order]):
				return false
		return true

	func query(store: SlimeECS, filter_mode: int) -> int:
		var writes := state.keys()
		return store.compile_query([&"region"] + inputs.keys() + writes, [], [], [], writes, filter_mode)


static func new_store(lake: LakeFields = LakeFields.new()) -> SlimeECS:
	var store := SlimeECS.new()
	# Never publish a partially registered world. Keep the definition order
	# stable because dependencies must have been registered already.
	const CORE := [
		[&"agent", null, 0, []],
		[&"view", 0, 0, []],
		[&"flight_time", 0.0, 0, [&"agent", &"view"]],
		[&"player", null, 0, [&"view"]],
		[&"scheduled", 0, 0, [&"view"]],
		[&"actor_phase", 0, 0, [&"scheduled"]],
		[&"decision_tick", -1, 0, [&"actor_phase"]],
		[&"pose_elapsed", 0.0, 0, [&"actor_phase"]],
		[&"pickup", null, 0, [&"view"]],
		[&"plot_order", 0, 0, []],
		[&"dormant", 0, 0, [&"plot_order"]],
		[&"region", 0, 0, []],
		[&"order_left", 0.0, 0, [&"region"]],
		[&"order_elapsed", 0.0, 0, [&"order_left"]],
		[&"probe", 0, 0, [&"agent", &"region", &"view"]],
		[&"regrow", 0.0, 1, [&"region"]],
		[&"tree_position", Vector3.ZERO, 0, [&"regrow"]],
		[&"tree_order", 0, 0, [&"tree_position"]],
		[&"tree_shake", 0.0, 0, [&"tree_position"]],
		[&"spent", 0, 1, []],
	]
	for spec in CORE:
		if not store.define(spec[0], spec[1], spec[2], spec[3]):
			push_error("Cannot register world component %s" % spec[0])
			return null
	if not lake.register(store):
		push_error("Cannot register lake fields")
		return null
	return store


## Standalone tests and tools can run without an island.
static func store_for(node: Node) -> SlimeECS:
	var runtime := find(node)
	return runtime.entities if runtime else new_store()


## The region owns the rows. A retiring view cannot retire the logical animal.
class Animals:
	var store: SlimeECS
	var region: int
	var members := PackedInt64Array()
	var _views: Array[Objects] = []
	var _native_views := false
	var query := 0
	# An experimental range check never controls identity or lifetime.
	var use_ranges := false

	func add(node: Node3D, row: Dictionary) -> bool:
		if not store or not is_instance_valid(node):
			return false
		var host := node.get_parent()
		if not host or host.get_instance_id() != region:
			return false
		var view: Objects = Objects.unclaimed(node, host)
		if not view:
			return false
		row[&"agent"] = null
		row[&"view"] = node.get_instance_id()
		row[&"region"] = region
		var id := store.spawn(row)
		if not id:
			return false
		members.append(id)
		_views.append(view)
		view.entity = id
		view.retiring.connect(_detach.bind(store, region, id, view.node_id()), CONNECT_ONE_SHOT)
		return true

	static func _detach(world: SlimeECS, owner_id: int, id: int, node_id: int) -> void:
		if world.read(id, &"region") == owner_id and world.read(id, &"view") == node_id:
			var remove := [&"view"]
			if world.has_component(id, &"probe"):
				remove.append(&"probe")
			world.change(id, {}, remove)

	func accepts(index: int, node: Node3D) -> bool:
		if index < 0 or index >= members.size() or not is_instance_valid(node):
			return false
		var view := _views[index]
		var handle := members[index]
		if view.entity != handle:
			return false
		if _native_views:
			return store.owns_view(handle, region, node, view)
		var host := node.get_parent()
		return Objects.lookup(node) == view and host and not node.is_queued_for_deletion() and host.get_instance_id() == region \
				and store.read(handle, &"region") == region and store.read(handle, &"view") == node.get_instance_id()

	func _unbind(index: int) -> void:
		var view := _views[index]
		var handle := members[index]
		if view.entity != handle:
			return
		var cleanup := _detach.bind(store, region, handle, view.node_id())
		if view.retiring.is_connected(cleanup):
			view.retiring.disconnect(cleanup)
		view.entity = 0

	## A destroyed or transferred row no longer belongs to this region.
	func forget(index: int) -> void:
		_unbind(index)
		members.remove_at(index)
		_views.remove_at(index)

	func release() -> void:
		for i in members.size():
			_unbind(i)
		if not members.is_empty():
			store.retire_animals(region, members)
		members.clear()
		_views.clear()

	func all_asleep(owners: Array, center: Vector3) -> bool:
		return store.all_asleep(query, region, members, owners, center, Presets.Schedule.FAR_SQ)


static func animals_for(host: Node) -> Animals:
	var group := Animals.new()
	group.store = store_for(host)
	group.region = host.get_instance_id()
	return group


static func register_ranges(host: Node, owners: Array, child_actor: bool) -> Animals:
	var group := animals_for(host)
	if not group.store:
		return null
	group.query = group.store.compile_query([&"agent", &"region", &"view", &"probe"])
	if not group.query:
		return null
	group.use_ranges = OS.get_environment("SLIME_ECS_ANIMAL_RANGES") == "1"
	for owner: Node3D in owners:
		if not is_instance_valid(owner):
			group.release()
			return null
		var point: Node3D = owner.actor if child_actor else owner
		if not is_instance_valid(point) or not group.add(owner, {&"probe": point.get_instance_id()}):
			group.release()
			return null
	return group


func uses_actor_phase(family: StringName) -> bool:
	return family in PHASE_FAMILIES if phase_family == &"default" else family != &"" and family == phase_family


func actor_clock_query() -> int:
	if not clock_query:
		var writes := [&"decision_tick", &"pose_elapsed"]
		clock_query = entities.compile_query([&"agent", &"view", &"scheduled", &"actor_phase"] + writes,
				[], [], [], writes)
		if clock_query:
			pose_output = [0.0]
	return clock_query if clock_query != actor_query else 0


func schedulers() -> Array[Node]:
	var result: Array[Node] = []
	for batch in entities.project(_scheduled):
		for id in batch.columns.scheduled:
			var notifier := instance_from_id(id) as Node
			if notifier and notifier.is_inside_tree() and not notifier.is_queued_for_deletion():
				result.append(notifier)
	return result


static func find(node: Node) -> RefCounted:
	while node:
		if node.has_meta(KEY):
			return node.get_meta(KEY)
		node = node.get_parent()
	return null


## Logical ownership is established before attaching the pose scheduler.
static func attach_actor(actor: Node3D, scheduler: Node, parts: Array, family := &"") -> void:
	if not Objects.lookup(actor) and not Objects.bind(actor, actor, StringName(parts[0]), parts):
		push_error("Invalid actor identity: %s" % [parts])
		return
	if family != &"":
		scheduler.phase_family = family
	scheduler.attach(actor, parts, true)


static func attach_view(logic: Objects, actor: Node3D, scheduler: Node) -> bool:
	var runtime := find(actor)
	return runtime != null and logic._attach_view(runtime.entities, actor, scheduler)


func register_actor(actor: Node3D, scheduler: Node, phase := -1, clocks := 0, previous := -1) -> Objects:
	var binding: Objects = Objects.lookup(actor)
	if not binding or (binding.entity and entities.alive(binding.entity)):
		return null
	if clocks:
		if clocks != clock_query or clocks == actor_query:
			return null
		binding.entity = entities.spawn_actor(clocks, scheduler, phase, previous)
	elif phase >= 0:
		binding.entity = entities.spawn_actor(actor_query, scheduler, phase)
	else:
		binding.entity = entities.spawn({&"agent": null, &"view": actor.get_instance_id(), &"scheduled": scheduler.get_instance_id()})
	if not binding.entity:
		return null
	var cleanup := _retire_actor.bind(actor, entities, binding.entity)
	actor.tree_exiting.connect(cleanup, CONNECT_ONE_SHOT)
	binding.retiring.connect(cleanup, CONNECT_ONE_SHOT)
	return binding


static func _retire_actor(actor: Node3D, store: SlimeECS, handle: int) -> void:
	store.destroy(handle)
	var cleanup := _retire_actor.bind(actor, store, handle)
	var binding: Objects = Objects.lookup(actor)
	if binding and binding.entity == handle:
		binding.entity = 0
		if binding.retiring.is_connected(cleanup):
			binding.retiring.disconnect(cleanup)
	# Bound arguments do not distinguish signal connections. An old callback
	# must never disconnect a newer generation's exit handler.
	elif not binding and actor.tree_exiting.is_connected(cleanup):
		actor.tree_exiting.disconnect(cleanup)


func attach(owner: Node) -> void:
	if not entities or not _scheduled or not entities.configure_actors(actor_query,
			Presets.Schedule.NEAR_SQ, Presets.Schedule.FAR_SQ, profile):
		push_error("Cannot attach an incomplete world store")
		return
	_owner = weakref(owner)
	poses.configure(profile.resident_limit)
	particles.configure(profile.particle_limit)
	voices.configure(profile.ambient_voices)
	owner.set_meta(KEY, self)
	owner.tree_exiting.connect(_close, CONNECT_ONE_SHOT)
	if OS.has_feature("editor") and OS.is_debug_build() and EngineDebugger.is_active() \
			and not EngineDebugger.has_capture(CAPTURE):
		EngineDebugger.register_message_capture(CAPTURE, _receive)
		_listening = true
		if _observing:
			watch(&"editor", true)
			_report()


func _close() -> void:
	entities.destroy_many(entities.select(entities.compile_query([])))
	if _listening:
		EngineDebugger.unregister_message_capture(CAPTURE)
		_listening = false
	_observers.clear()
	audit = null
	_preview_base = {}
	var node: Node = _owner.get_ref()
	if node:
		var tree := node.get_tree()
		if tree and tree.physics_frame.is_connected(_publish):
			tree.physics_frame.disconnect(_publish)
		node.remove_meta(KEY)
	_owner = null
	_pending = {}
	_previous = {}
	_waiting.clear()
	_forced.clear()
	poses.configure(0)
	particles.clear()
	voices.clear()
	version += 1


func request(values: Variant) -> bool:
	var next := Presets.validated(values)
	error_field = "" if not next.is_empty() else Presets.problem(values)
	if not _stage(next):
		return false
	_preview_base = {}
	return true


func reload_file(path := Presets.PREVIEW) -> bool:
	error_field = "activity_preview.json"
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > 8192:
		return false
	var data := JSON.new()
	return data.parse(file.get_as_text()) == OK and request(data.data)


func undo() -> bool:
	error_field = ""
	if not _preview_base.is_empty():
		return _undo_preview()
	if not _pending.is_empty():
		_pending = {}
		return profile == _committed or _stage(_committed)
	return _stage(_previous)


func _stage(next: Dictionary) -> bool:
	var node: Node = _owner.get_ref() if _owner else null
	if not node or not node.is_inside_tree() or next.is_empty():
		return false
	_pending = next
	var tree := node.get_tree()
	if not tree.physics_frame.is_connected(_publish):
		tree.physics_frame.connect(_publish, CONNECT_ONE_SHOT)
	return true


func _publish() -> void:
	if _pending.is_empty():
		return
	if profile != _pending and not entities.configure_actors(actor_query,
			Presets.Schedule.NEAR_SQ, Presets.Schedule.FAR_SQ, _pending):
		push_error("Cannot publish actor schedule")
		_pending = {}
		return
	if _preview_base.is_empty() and _committed != _pending:
		_previous = _committed
		_committed = _pending
	if profile != _pending:
		profile = _pending
		poses.configure(profile.resident_limit)
		particles.configure(profile.particle_limit)
		voices.configure(profile.ambient_voices)
		version += 1
	_pending = {}
	if _listening and _observing:
		_report()


func _undo_preview() -> bool:
	if _preview_base.is_empty():
		return false
	var base := _preview_base
	_preview_base = {}
	return _stage(base)


## No polling, editor classes or saved overrides in the game.
func debug_command(message: String, data: Array) -> bool:
	match message:
		"inspect":
			return data.is_empty()
		"preview":
			if data.size() != 1:
				return false
			var next := Presets.validated(data[0])
			if next.is_empty():
				error_field = Presets.problem(data[0])
				return false
			if _preview_base.is_empty():
				_preview_base = _committed if _pending.is_empty() else _pending
			error_field = ""
			return _stage(next)
		"undo":
			return data.is_empty() and _undo_preview()
	return false


## Two independent readers share one sampling window. Closing either must
## not reset the other. Ordinary gameplay has no audit buffers or clocks.
func watch(source: StringName, enabled: bool) -> void:
	if enabled and _owner and _owner.get_ref():
		_observers[source] = true
		if not audit:
			audit = Audit.new()
	else:
		_observers.erase(source)
		if _observers.is_empty():
			audit = null


func snapshot() -> Dictionary:
	var owner: Node = _owner.get_ref() if _owner else null
	return {"world": str(owner.get_path()) if owner else "", "version": version,
		"residency": residency.metrics(), "poses": poses.metrics(), "particles": particles.metrics(),
		"voices": voices.metrics(), "audit": audit.snapshot() if audit else {},
		"profile": profile, "deferred": deferred, "max_wait": max_wait, "over_budget": over_budget,
		"budget": _limits.duplicate(true),
		"pending": not _pending.is_empty(), "preview": not _preview_base.is_empty()}


func _receive(message: String, data: Array) -> bool:
	if message == "detach" and data.is_empty():
		_observing = false
		watch(&"editor", false)
		_undo_preview()
		return true
	_observing = true
	watch(&"editor", true)
	var accepted := debug_command(message, data)
	_report("" if accepted else (error_field if error_field != "" else message))
	return true


func _report(problem := "") -> void:
	EngineDebugger.send_message("slime_activity:stats", [snapshot(), problem])


## A common absolute deadline across all presentation queues. Critical work
## always bypasses it. Count forced submissions instead of hiding starvation.
func deadline() -> int:
	var frame := Engine.get_process_frames()
	if _frame != frame:
		_frame = frame
		_deadline = Time.get_ticks_usec() + int(profile.frame_usec)
		frames += 1
	return _deadline


func _limit(channel: StringName) -> Dictionary:
	if not _limits.has(channel):
		_limits[channel] = {"late": 0, "forced": 0, "deferred": 0, "max_wait": 0}
	return _limits[channel]


func allow(channel: StringName, critical := false, cutoff := 0) -> bool:
	var end := deadline()
	if cutoff:
		end = mini(end, cutoff)
	if critical or Time.get_ticks_usec() < end:
		_waiting.erase(channel)
		return true
	# A canceled queue does not transfer its age to a later request.
	var wait: Vector2i = _waiting.get(channel, Vector2i(_frame, _frame))
	if wait.y < _frame - 1:
		wait.x = _frame
	wait.y = _frame
	var lag := _frame - wait.x
	max_wait = maxi(max_wait, lag)
	var row := _limit(channel)
	row.max_wait = maxi(row.max_wait, lag)
	if lag >= MAX_DEFERRAL and _forced.get(channel, -1) != _frame:
		_forced[channel] = _frame
		_waiting.erase(channel)
		row.forced += 1
		over_budget += 1
		return true
	_waiting[channel] = wait
	row.deferred += 1
	deferred += 1
	return false


func complete(channel: StringName = &"other") -> void:
	if _frame == Engine.get_process_frames() and Time.get_ticks_usec() > _deadline \
			and _forced.get(channel, -1) != _frame:
		var row := _limit(channel)
		row.late += 1
		over_budget += 1
