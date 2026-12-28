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


func _run() -> void:
	var service := Runtime.new()
	var island := Node.new()
	var actor := Node.new()
	root.add_child(island)
	island.add_child(actor)
	service.attach(island)
	_check("owner", Runtime.find(actor) == service and not Runtime.find(root))
	_check("audit off", service.snapshot().audit.is_empty())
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
