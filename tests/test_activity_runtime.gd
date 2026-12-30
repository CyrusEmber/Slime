extends SceneTree

const Runtime := preload("res://scripts/activity/runtime.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if not ok:
		push_error(label)
		passed = false


class BodyStub extends Node3D:
	func setup(_profile, _position, _velocity, _ratio, _water):
		pass

	func set_cargo_load(_mass):
		pass


func _player_reentry(island: Node, service: Runtime) -> void:
	const Player := preload("res://scripts/slime_forms/player.gd")
	var prior := 0
	for i in 2:
		var player := Player.new()
		player.profiles.test = {}
		player._body_scripts.test = BodyStub
		island.add_child(player)
		player.spawn("test", Vector3.ZERO)
		var handle := player.entity
		_check("registered player", handle != 0 and handle != prior and service.entities.resolve_key("player") == handle)
		player.spawn("test", Vector3.ZERO)
		_check("swap keeps handle", player.entity == handle)
		var binding: Runtime.Objects = Runtime.Objects.lookup(player.body)
		island.remove_child(player)
		_check("player detached", not service.entities.alive(handle) and not binding.valid(player))
		island.add_child(player)
		prior = player.entity
		_check("new player view", prior != handle and service.entities.alive(prior) and not binding.valid(player))
		player.free()
		_check("released player key", not service.entities.resolve_key("player"))


func _actor_views(island: Node, service: Runtime) -> void:
	var store := service.entities
	var logical := store.compile_query([&"agent"])
	var slot: Runtime.Objects = Runtime.Objects.logical_actor(store, ["rabbit", Vector3.ZERO])
	var handle := slot.entity
	var actor := Node3D.new()
	var lod := preload("res://scripts/ai/actor_lod.gd").new()
	lod.attach(actor, slot.query().key)
	_check("unmounted actor", store.select(logical) == PackedInt64Array([handle])
			and not Runtime.attach_view(slot, actor, lod))
	island.add_child(actor)
	_check("first attachment", Runtime.attach_view(slot, actor, lod) and service.schedulers() == [lod])
	var old: Runtime.Objects = Runtime.Objects.lookup(actor)
	var token := old.get_instance_id()
	_check("one binding", not Runtime.attach_view(slot, actor, lod) and old.query(actor).entity == handle)
	island.remove_child(actor)
	_check("detached logical actor", slot.valid() and old.query(actor).is_empty()
			and store.select(logical) == PackedInt64Array([handle]) and service.schedulers().is_empty())
	var other := Node.new()
	root.add_child(other)
	var second := Runtime.new()
	second.attach(other)
	other.add_child(actor)
	_check("reject foreign store", not Runtime.attach_view(slot, actor, lod) and second.schedulers().is_empty())
	other.remove_child(actor)
	other.free()
	island.add_child(actor)
	_check("same node and handle", Runtime.attach_view(slot, actor, lod))
	var fresh: Runtime.Objects = Runtime.Objects.lookup(actor)
	slot._detach_view(token)
	_check("late callback", fresh != old and not old.release(actor) and fresh.valid(actor)
			and fresh.entity == handle and service.schedulers() == [lod])
	_check("explicit unbind", fresh.release(actor) and slot.valid() and service.schedulers().is_empty())
	_check("retire mounted", Runtime.attach_view(slot, actor, lod) and slot.release()
			and not slot.release() and not Runtime.Objects.lookup(actor) and service.schedulers().is_empty())
	actor.free()
	var replacement: Runtime.Objects = Runtime.Objects.logical_actor(store, ["rabbit", Vector3.ZERO])
	_check("no slot alias", replacement.entity != handle and slot.query().is_empty() and replacement.release())


func _run() -> void:
	_check("stable graph order", Schedule.task_order([3, 1, 2, 4], {3: [1, 2], 4: [2]}) == [1, 2, 3, 4])
	_check("invalid graphs never submit a partial plan",
			Schedule.task_order([0, 1, 2], {1: [2], 2: [1]}).is_empty()
			and Schedule.task_order([1, 1], {}).is_empty()
			and Schedule.task_order([1], {1: [2]}).is_empty()
			and Schedule.task_order([1], {2: [1]}).is_empty())
	var service := Runtime.new()
	var island := Node.new()
	var actor := Node.new()
	root.add_child(island)
	island.add_child(actor)
	service.attach(island)
	_check("owner", Runtime.find(actor) == service and not Runtime.find(root))
	_check("audit off", service.snapshot().audit.is_empty())
	var host := Node3D.new()
	island.add_child(host)
	var attached := preload("res://scripts/ai/actor_lod.gd").new()
	Runtime.attach_actor(host, attached, ["hen", 2])
	var direct: Runtime.Objects = Runtime.Objects.lookup(host)
	var first_id := direct.entity
	_check("in_tree_registration", service.entities.alive(first_id) and service.schedulers() == [attached]
			and service.entities.has_component(first_id, &"agent"))
	island.remove_child(host)
	host.remove_child(attached)
	island.add_child(host)
	island.add_child(attached)
	_check("unrelated_parent_not_registered", not direct.entity and service.schedulers().is_empty())
	attached.reparent(host)
	_check("original_parent_registered_once", direct.entity != first_id and service.entities.alive(direct.entity)
			and service.schedulers() == [attached])
	host.free()
	_check("registered_host_released", service.schedulers().is_empty())
	var agent := Node3D.new()
	var lod := preload("res://scripts/ai/actor_lod.gd").new()
	Runtime.attach_actor(agent, lod, ["worker", 1])
	island.add_child(agent)
	var binding: Runtime.Objects = Runtime.Objects.lookup(agent)
	var old := binding.entity
	_check("actor_registered", service.entities.alive(old) and service.schedulers() == [lod])
	island.remove_child(agent)
	_check("actor_detached", not service.entities.alive(old))
	var second_scene := Node.new()
	root.add_child(second_scene)
	var second := Runtime.new()
	second.attach(second_scene)
	second_scene.add_child(agent)
	_check("world change", lod._runtime == second and second.schedulers() == [lod]
			and service.schedulers().is_empty() and second.entities.alive(binding.entity))
	second_scene.remove_child(agent)
	second_scene.free()
	island.add_child(agent)
	var fresh := binding.entity
	_check("actor_reentry", fresh != old and service.entities.alive(fresh))
	Runtime._retire_actor(agent, service.entities, old)
	_check("late cleanup keeps replacement", binding.entity == fresh and service.entities.alive(fresh))
	island.remove_child(agent)
	_check("late cleanup preserves replacement exit signal", not service.entities.alive(fresh))
	island.add_child(agent)
	fresh = binding.entity
	_check("actor_release", binding.release(agent) and not service.entities.alive(fresh))
	agent.free()
	_check("released scheduler excluded", service.schedulers().is_empty())
	_actor_views(island, service)
	_player_reentry(island, service)
	service.watch(&"gm", true)
	var audit := service.audit
	audit.decision("test", 1, true, false, true, true, 4)
	audit.delivered("test", 11, 2)
	var sample := service.snapshot().audit as Dictionary
	audit.decision("test", 1, false, false, false, false, 3)
	_check("independent samples", sample.routine.levels[1] == 1 and sample.routine.urgent == 1
			and sample.owners.test.schedule_us == 4 and sample.owners.test.run_us == 11
			and audit.routine.visits == 2 and audit.routine.delivered == 1)
	audit.delivered("test", 10, 1, false)
	_check("owner requested a selection", audit.routine.extra == 1 and audit.owners.test.extra == 1
			and audit.routine.delivered == 2 and sample.routine.extra == 0)
	service.watch(&"editor", true)
	service.watch(&"gm", false)
	_check("independent readers", service.audit == audit)
	service.watch(&"editor", false)
	_check("stopped", not service.audit)
	var version := service.version
	for bad in [{}, {"debug": 3}, {"routine": [60, 5, 10, 1, 0]}, {"pose": [60, 30, 5, 1, 0]},
			{"routine": [5, 5, 5, 5, 5]}, {"pose": [60, 5.5, 5, 0, 0]}, {"frame_usec": -1},
			{"frame_usec": INF}, {"resident_limit": 0}, {"ambient_voices": 3, "unknown": 1}]:
		_check("invalid", not service.request(bad) and version == service.version)
	var first := service.profile
	var rates := [60, 12, 4, 1, 0]
	_check("stage", service.request({"routine": rates, "frame_usec": 1300}))
	_check("bad pending", not service.request({"routine": [60, 0, 1, 0, 0]}) and service.error_field == "routine[1]")
	rates[1] = 0
	_check("atomic", is_same(first, service.profile) and service.version == version)
	await process_frame
	await physics_frame
	_check("applied", service.version == version + 1 and service.profile.routine[1] == 12
			and service.profile.frame_usec == 1300 and service.profile.is_read_only()
			and service.profile.routine.is_read_only())
	_check("undo", service.undo())
	await process_frame
	await physics_frame
	_check("restored", service.version == version + 2 and service.profile == first)
	var deadline := service.deadline()
	for i in 5:
		_check("one issue", service.deadline() == deadline and service.frames == 1)
	service._deadline = Time.get_ticks_usec() - 1
	_check("urgent", service.allow(&"door", true))
	_check("defer", not service.allow(&"actors"))
	var forced := 0
	for i in Runtime.MAX_DEFERRAL + 1:
		await process_frame
		service.deadline()
		service._deadline = Time.get_ticks_usec() - 1
		forced += int(service.allow(&"actors"))
	_check("bounded", forced == 1 and service.max_wait == Runtime.MAX_DEFERRAL)
	print("BUDGET grants=", service.frames, " deferred=", service.deferred, " max_wait=", service.max_wait)
	await _queue_gaps(service)
	_check("pending", service.request({"frame_usec": 1400}))
	island.free()
	await process_frame
	await physics_frame
	_check("unload", service.profile == first and not service.request({"frame_usec": 500}))
	await _debug_sessions()
	_stagger()
	print("PASS_activity_runtime=", passed)
	quit(0 if passed else 1)


func _queue_gaps(service: Runtime) -> void:
	# Expired owner deadline even though the world budget still has time.
	var cutoff := Time.get_ticks_usec() - 1
	for step in Runtime.MAX_DEFERRAL:
		await process_frame
		_check("pending read", not service.allow(&"read", false, cutoff))
	# The queue disappears. A new read must wait its own full allowance.
	await process_frame
	for step in Runtime.MAX_DEFERRAL:
		await process_frame
		_check("new read", not service.allow(&"read", false, cutoff))
	await process_frame
	_check("read at deadline", service.allow(&"read", false, cutoff))
	service.complete(&"read")
	_check("one forced read", not service.allow(&"read", false, cutoff))
	var before: Dictionary = service.snapshot().budget
	_check("read counters", before.read.forced == 1 and before.read.max_wait == Runtime.MAX_DEFERRAL
			and before.read.deferred == 2 * Runtime.MAX_DEFERRAL + 1 and before.read.late == 0)
	await process_frame
	service.deadline()
	service._deadline = Time.get_ticks_usec() + 1000000
	_check("on time", service.allow(&"read"))
	service.complete(&"read")
	_check("admitted normally", service.allow(&"read"))
	service._deadline = Time.get_ticks_usec() - 1
	service.complete(&"read")
	_check("one overrun", before.read.late == 0 and service.snapshot().budget.read.late == 1)


func _debug_sessions() -> void:
	for id in ["Basement", "Gate"]:
		var node := Node.new()
		node.name = id
		root.add_child(node)
		var service := Runtime.new()
		service.attach(node)
		var initial := service.snapshot()
		_check("scene", initial.world == "/root/" + id and initial.version == 1 and not initial.preview)
		_check("reject", not service.debug_command("preview", [{"gravity": 2}]) and service.error_field == "gravity")
		_check("preview", service.debug_command("preview", [{"frame_usec": 500}]))
		_check("cancel", service.debug_command("undo", []))
		await process_frame
		await physics_frame
		_check("cancel version", service.snapshot() == initial)
		_check("preview", service.debug_command("preview", [{"frame_usec": 600}]))
		await process_frame
		await physics_frame
		_check("inspect", service.debug_command("inspect", []) and service.snapshot().preview
				and service.snapshot().profile.frame_usec == 600 and service.version == 2)
		_check("rollback", service.debug_command("undo", []))
		await process_frame
		await physics_frame
		_check("restored", service.version == 3 and service.profile == initial.profile)
		_check("discarded preview stays discarded", not service.undo())
		_check("pending GM", service.request({"frame_usec": 1750})
				and service.debug_command("preview", [{"frame_usec": 650}]))
		await process_frame
		await physics_frame
		_check("preview over pending", service.profile.frame_usec == 650 and service.debug_command("undo", []))
		await process_frame
		await physics_frame
		_check("pending restored", service.profile.frame_usec == 1750 and service.undo())
		await process_frame
		await physics_frame
		_check("original GM history", service.profile == initial.profile)
		_check("publish before override", service.debug_command("preview", [{"frame_usec": 625}]))
		await process_frame
		await physics_frame
		_check("replace preview", service.request({"frame_usec": 925}))
		await process_frame
		await physics_frame
		_check("GM undo bypasses preview", service.profile.frame_usec == 925 and service.undo())
		await process_frame
		await physics_frame
		_check("no preview after GM", service.profile == initial.profile and not service.snapshot().preview)
		_check("gm wins", service.debug_command("preview", [{"frame_usec": 700}])
				and service.request({"frame_usec": 800}) and not service.debug_command("undo", []))
		await process_frame
		await physics_frame
		_check("detached", service.profile.frame_usec == 800 and not service.snapshot().preview)
		var start := Time.get_ticks_usec()
		for i in 10000:
			service.snapshot()
		var stats_us := (Time.get_ticks_usec() - start) / 10000.0
		start = Time.get_ticks_usec()
		for i in 2000:
			service.request(initial.profile)
		print("PREVIEW world=", id, " snapshot_us=", stats_us, " validate_queue_us=", (Time.get_ticks_usec() - start) / 2000.0)
		node.free()


func _stagger() -> void:
	var assignments := {}
	for id in 600:
		assignments[id] = Schedule.phase(id)
	var peaks := []
	for hz in [Schedule.ROUTINE[1], Schedule.GROWTH[2]]:
		var calls := 0
		var peak := 0
		var longest := 0
		var previous := PackedInt32Array()
		previous.resize(600)
		previous.fill(-1)
		for tick in 120:
			var count := 0
			for id in range(599, -1, -1):
				var offset := Schedule.phase(id)
				if tick == 0:
					_check("registration order", assignments[id] == offset)
				if Schedule.due(tick, offset, hz, 60, previous[id]):
					if previous[id] >= 0:
						longest = maxi(longest, tick - previous[id])
					previous[id] = tick
					count += 1
					_check("no reentry", not Schedule.due(tick, offset, hz, 60, previous[id], true))
			peak = maxi(count, peak)
			calls += count
		peaks.append(peak)
		_check("cadence", calls == 600 * hz * 2 and peak == 10 * hz and longest <= 60 / hz)
	_check("urgent", Schedule.due(2, 0, 1, 60, -1, true))
	print("STAGGER synchronized=600 peaks=", peaks)
