extends SceneTree

const Runtime := preload("res://scripts/activity/runtime.gd")
const Stream := preload("res://scripts/gen/model_stream.gd")
const Residency := preload("res://scripts/activity/residency.gd")
var passed := true


class Delayed extends Stream.Reader:
	var wait := 0

	func begin() -> void:
		wait = 3
		elapsed_ms = 300

	func busy() -> bool:
		wait -= 1
		return wait > 0

	func take() -> Dictionary:
		return {"resource": BoxMesh.new()}


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, condition: bool) -> void:
	if not condition:
		passed = false
		push_error(label)


func _run() -> void:
	var memory := Residency.new()
	memory.high = Vector2i(100, 100)
	memory.low = Vector2i(50, 50)
	var shared := Resource.new()
	var other := Resource.new()
	var bytes := Vector2i(55, 48)
	memory.track(shared, bytes)
	memory.track(shared, bytes)
	_check("dedup", memory.resident == bytes)
	memory.reserve(Vector2i(10, 60))
	_check("gpu pressure", memory.pressure and not memory.can_prefetch(Vector2i.ONE))
	memory.finish(Vector2i(10, 60))
	_check("hysteresis", memory.pressure)
	shared = null
	memory.collect(true)
	_check("low", not memory.pressure and memory.reclaimed == bytes)
	memory.track(other, Vector2i(101, 0))
	_check("cpu pressure", memory.pressure)
	other = null
	memory.collect(true)
	_check("drained", memory.resident == Vector2i.ZERO and not memory.pressure)
	var on_time := []
	var waste := []
	for mode in 3:
		var ready := 0
		var wasted := 0
		var peak := 0
		for i in range(1, 13):
			var result: Dictionary = await _travel(mode, i * 0.5)
			ready += result.hits
			peak = maxi(peak, result.peak_cpu)
		for i in range(1, 11):
			var result: Dictionary = await _travel(mode, i * 0.1, true)
			wasted += result.wasted
		print("STREAM mode=", mode, " ready=", ready, "/12 wasted_reservation_bytes=", wasted, " peak_cpu=", peak)
		on_time.append(ready)
		waste.append(wasted)
	_check("fixed distance", on_time[0] > 0 and on_time[0] < on_time[1])
	_check("no later than long lead", on_time[1] >= on_time[2])
	_check("less overfetch on turn", waste[1] < waste[2])
	await _pressure()
	await _starvation()
	print("PASS_activity_stream=", passed)
	quit(0 if passed else 1)


func _travel(mode: int, step: float, reverse := false) -> Dictionary:
	var owner := Node3D.new()
	root.add_child(owner)
	var service := Runtime.new()
	service.attach(owner)
	var stream := Stream.new()
	stream.activity = service
	var anchor := Node3D.new()
	anchor.position.x = 35
	owner.add_child(anchor)
	var ticket := stream.register(anchor, Delayed.new())
	for i in 32:
		var at := Vector3.RIGHT * (i * step if not reverse or i < 2 else (2 - i) * step)
		var velocity := Vector2.RIGHT * step * 10.0 * (-1 if reverse and i >= 2 else 1)
		var lead := stream.predict(velocity, 0.1) if mode else Vector2.ZERO
		if mode == 2:
			lead = (velocity * 3.0).limit_length(32)
		stream.update(at, at + Vector3.RIGHT * lead.x)
		if ticket.visual:
			break
	_check("mount", (ticket.visual != null) != reverse)
	_check("teleport", stream.predict(Vector2.RIGHT * 1000, 0.1).is_zero_approx())
	stream.update(Vector3.BACK * 100, Vector3.BACK * 100)
	_check("retiring", reverse or service.residency.metrics().cpu == 4096)
	await process_frame
	await process_frame
	var data := service.residency.metrics()
	_check("released", data.resources == 0 and data.reserved_cpu == 0)
	data.hits = stream.hits
	data.misses = stream.misses
	data.predictions = stream.predictions
	data.wasted = stream.wasted.x
	stream.close()
	owner.free()
	return data


func _pressure() -> void:
	var owner := Node3D.new()
	root.add_child(owner)
	var service := Runtime.new()
	service.attach(owner)
	var stream := Stream.new()
	stream.activity = service
	var anchor := Node3D.new()
	anchor.position.x = 35
	owner.add_child(anchor)
	var ticket := stream.register(anchor, Delayed.new())
	var here := Vector3.ZERO
	var near := Vector3.RIGHT * 35
	service.residency.reserve(Residency.HIGH)
	stream.update(here, near)
	_check("no speculative reads", not ticket.reading)
	var start := Time.get_ticks_usec()
	for i in 8:
		for j in 5:
			stream.update(near, near)
		_check("critical", ticket.visual != null)
		stream.update(here + Vector3.LEFT * 4, here)
		_check("reclaim", ticket.visual == null)
		await process_frame
		await process_frame
		service.residency.collect(true)
		_check("no accumulation", service.residency.resident == Vector2i.ZERO)
	service.residency.finish(Residency.HIGH)
	_check("resume", not service.residency.pressure)
	stream.update(here, near)
	_check("ahead", ticket.reading)
	stream.close()
	_check("close", service.residency.in_flight == Vector2i.ZERO)
	print("CROSSINGS count=8 us=", Time.get_ticks_usec() - start, " stats=", service.residency.metrics())
	owner.free()

## Saturate the shared deadline deliberately. Use the same owners, order and
## callback paths as the loading screen and three updates within a frame.
func _starvation() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var service := Runtime.new()
	service.attach(host)
	var loader := preload("res://scripts/gen/world_load.gd").new()
	host.add_child(loader)
	loader.set_process(false)
	loader.set_physics_process(false)
	loader.activity = service
	loader.landing = Vector3.ZERO
	var calls := []
	var seen := {}
	var record := func(kind: StringName):
		calls.append(kind)
		seen[kind] = Engine.get_process_frames()
	loader.queue_setup(record.bind(&"setup"))
	loader.queue_navigation(func():
		record.call(&"navigation")
		return true)
	loader.queue_actor(host, record.bind(&"actors"))
	loader.queue_landmark(host, AABB(), record.bind(&"landmark"))
	loader.queue_detail(Vector2.ZERO, record.bind(&"detail"))
	var ticket := loader.models.register(host, Delayed.new())
	ticket.prepared = {"resource": BoxMesh.new()}
	ticket.changed.connect(func(node): record.call(&"mount" if node else &"release"))
	var done := false
	var begin := Engine.get_process_frames()
	var frames := 0
	for f in 24:
		if f:
			await process_frame
		service.deadline()
		service._deadline = Time.get_ticks_usec() - 1
		for step in 3:
			var current := loader.entry_ready()
			if current:
				done = true
				break
		frames += 1
		if done:
			break
	_check("shared grant issued once per frame", service.frames == frames)
	_check("saturated entry completes", done and calls == [&"setup", &"navigation", &"mount", &"actors", &"landmark", &"detail"])
	if done and seen.size() == 6:
		_check("no budget reset", seen.setup - begin == Runtime.MAX_DEFERRAL and seen.navigation > seen.setup
				and seen.landmark > seen.actors and seen.detail > seen.landmark)
		for f in Runtime.MAX_DEFERRAL + 1:
			await process_frame
			service.deadline()
			service._deadline = Time.get_ticks_usec() - 1
			var away := Vector3.RIGHT * 100
			loader.models.update(away, away, null, service._deadline)
			_check("critical opening stays responsive", service.allow(&"door", true))
		_check("bounded release", not ticket.visual and calls.count(&"release") == 1)
	_check("bounded wait", service.max_wait == Runtime.MAX_DEFERRAL and service.over_budget > 0)
	var budget: Dictionary = service.snapshot().budget
	for name in [&"setup", &"navigation", &"model", &"actors", &"landmark", &"detail", &"release"]:
		_check("budget attribution " + name, budget.has(name) and budget[name].forced == 1
				and budget[name].late == 0 and budget[name].max_wait == Runtime.MAX_DEFERRAL)
	_check("one overrun per actual forced call", service.over_budget == 7)
	await _ready_ahead(service, host)
	print("SATURATION frames=", frames, " deferrals=", service.deferred, " over=", service.over_budget,
			" max_wait=", service.max_wait, " calls=", calls)
	host.free()

func _ready_ahead(service: Runtime, host: Node3D) -> void:
	var stream := Stream.new()
	stream.activity = service
	var first := Node3D.new()
	var next := Node3D.new()
	host.add_child(first)
	host.add_child(next)
	first.position.x = 31
	next.position.x = 32
	var prepared := stream.register(first, Delayed.new())
	prepared.prepared = {"resource": BoxMesh.new()}
	var pending := stream.register(next, Delayed.new())
	for f in Runtime.MAX_DEFERRAL + 1:
		await process_frame
		service.deadline()
		service._deadline = Time.get_ticks_usec() - 1
		stream.update(Vector3.ZERO, Vector3.ZERO, null, service._deadline)
	_check("an idle prepared item cannot consume the one overdue grant", pending.reads == 1 and not prepared.visual)
	stream.close()
