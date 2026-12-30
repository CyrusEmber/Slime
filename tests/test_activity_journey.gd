extends "res://tests/test_mainland_play.gd"
const Snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd")
const Slot := preload("res://scripts/slime_forms/survival_slot.gd")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")


func _world() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	island = entry.get_node("Islet")
	# This journey also checks the distant cape solver.
	island.pilgrim_armor = true
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "world")
	var data := plan.draft()
	data.valley.mode = "mainland"
	_check(plan.parse(data), "mainland")
	if "--real" not in OS.get_cmdline_user_args():
		plan.valley.mainland.provider = Provider
	island.pcg_plan = plan
	island.playable = true
	island.weather_seed_override = 2485
	root.add_child(entry)
	current_scene = entry
	frame = plan.valley.mainland.cave.frame
	body = island.course.player_state.body


func _advance(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or args[0] != "cache" or not DirAccess.dir_exists_absolute(args[1]):
		push_error("Run via verify.ps1 activity_journey or pass -- cache <scratch>")
		quit(1)
		return
	_world()
	var service: Runtime = island.activity
	var profile := service.profile
	await _advance(16)
	_check(_local().z > 5.0 and not island.opening.responded, "sheltered start")
	if RenderingServer.get_rendering_device():
		var hero: Node3D = island.course.get_node("Hero1")
		var person: Node3D = island.course.get_node("DailyLife").workers[0]
		var enabled := OS.get_environment("SLIME_CAPE_LOD") != "0"
		_check(person.rig.character == hero and person.lod.sleeping and hero.wind_receiver
				and hero.wind_receiver.cape.is_processing() != enabled, "distant resident solver")
		_check(hero.is_physics_processing() and hero.wind_receiver.is_processing(), "resident and wind alive")
	if not await _walk(Vector2(0, -22)):
		quit(1)
		return
	_check(island.opening.responded, "climbed the stairs")
	_check(not island.weather._rig.prepare_entry_view(), "outdoor camera receives sunlight")
	var start: Vector3 = body.body_center()
	var city: Node3D = island.course.colony.kingdom
	var gate := city.to_global(Vector3(0, 0.85, Surface.WAYPOST.y))
	var save := Snapshot.new(island.course)
	var crops: RefCounted = save.world.crops
	var bag: Node3D = save.bag
	var keys: Array[String] = []
	# Harvest the existing fields within the gate's activation boundary
	# while the player is still at the exit. Leave all authoritative timers live.
	crops._sync_seats()
	for plot in save.world._plots.values():
		var at: Vector3 = crops._view.to_global(plot.at)
		if not plot.visual.has_node("Heads") or plot.items.is_empty() \
				or at.distance_to(gate) > 60.0 or at.distance_to(start) <= 64.0 \
				or not plot.visual.is_visible_in_tree():
			continue
		keys.append(plot.identity)
		for item in plot.items:
			_check(bag.consume_loose(item), "gate harvest")
	if keys.size() < 4:
		push_error("gate has only %d loaded fields" % keys.size())
		quit(1)
		return
	await _advance(2)
	for key in keys:
		var plot: RefCounted = save.world._plots[key]
		_check(plot.wait > 0.0 and crops.unload_growth(plot), "release " + key)
	var before := service.version
	_check(service.request({"growth": [10, 4, 1, 0, 0], "routine": [60, 12, 4, 1, 0],
			"resident_limit": 8}), "accepted profile")
	_check(not service.request({"routine": [60, 0, 1, 0, 0]}), "reject malformed update")
	var slot := Slot.new(args[1], save.valid)
	if not slot.write(save.capture()):
		push_error("in-flight save failed")
		quit(1)
		return
	var hash_before := FileAccess.get_sha256(slot.path)
	var away: Dictionary = slot.read()
	_check(away.world.opening and not away.has("profile") and not away.world.has("profile"),
			"save excludes debug settings")
	var returning: int = crops.returns
	var saved_clock: float = crops._clock.now
	service.watch(&"journey", true)
	save.player.spawn("primitive", gate)
	body = save.player.body
	island.camera.arrive(gate, gate + Vector3.FORWARD * 3.0)
	await _advance(5)
	var report: Dictionary = service.snapshot().audit
	var visits := 0
	var wakes := 0
	for channel in report.owners.values():
		visits += channel.visits
		wakes += channel.wakes
	_check(visits == report.routine.visits and wakes == report.routine.wakes,
			"arrival decisions attributed to gameplay owners")
	_check(report.growth.visits > 0 and report.pickups.batches > 0 and report.habitats.batches > 0,
			"live growth, pickup and habitat sampling at gate")
	print("CHANNELS owners=", report.owners.keys(), " growth=", report.growth.visits,
			" pickups=", report.pickups.batches, " habitats=", report.habitats.batches)
	print("ARRIVAL fields=", keys.size(), " returned=", crops.returns - returning,
			" actors=", report.routine.visits, " wakes=", report.routine.wakes)
	_check(crops.returns - returning == keys.size() and report.routine.wakes > 0,
			"one return per distant field and prompt actor wakes")
	_check(body.body_center().distance_to(gate) < 3.0 and service.version == before + 1
			and service.profile.resident_limit == 8 and service.profile.routine[1] == 12,
			"arrived with a complete version")
	_check(service.undo(), "stage rollback")
	await _advance(3)
	_check(service.profile == profile and service.version == before + 2
			and FileAccess.get_sha256(slot.path) == hash_before, "rollback and unchanged save")
	# Colony waits one physics step for Jolt to publish the new body on
	# spawn. All seven subsequent colony ticks must advance each timer once.
	var elapsed: float = crops._clock.now - saved_clock
	print("CLOCK physics_steps=8 colony_seconds=", elapsed)
	_check(is_equal_approx(elapsed, 7.0 / Engine.physics_ticks_per_second), "colony steps")
	for key in keys:
		var plot: RefCounted = save.world._plots[key]
		_check(plot.visual and plot.items.is_empty() and is_equal_approx(plot.wait,
				away.world.plots[key].wait - elapsed), "deadline " + key)
	_check(slot.write(save.capture()), "gate save")
	_check(service.request({"resident_limit": 4}), "queue a stale preview")
	unload_current_scene()
	await _advance(4)
	_check(not service.audit and not service.request({"resident_limit": 4}), "unloaded")
	_world()
	var next: Runtime = island.activity
	_check(next != service and next.profile == profile and next.version == 1, "no leaked profile")
	save = Snapshot.new(island.course)
	slot = Slot.new(args[1], save.valid)
	var loaded := slot.read()
	if loaded.is_empty() or slot.recovered:
		push_error("gate recovery")
		quit(1)
		return
	save.restore(loaded)
	body = save.player.body
	var actual := save.capture()
	_check(body.body_center().distance_to(gate) < 3.0 and actual.world.opening
			and actual.carried == loaded.carried and actual.space == loaded.space
			and actual.world.loose.size() == loaded.world.loose.size(), "gate reload")
	var max_wait := 0.0
	for key in keys:
		var plot: RefCounted = save.world._plots[key]
		var expected: float = loaded.world.plots[key].wait
		max_wait = maxf(max_wait, expected)
		_check(plot.identity == key and plot.items.is_empty() and is_equal_approx(plot.wait, expected),
				"restored " + key)
	await _advance(4)
	save.bag.respawn()
	body = save.player.body
	await _advance(30)
	_check(body.body_center().distance_to(save.player.checkpoint) < 3.0
			and body.body_center().distance_to(gate) > 64.0, "returned to checkpoint")
	# The lightweight provider has an open cut. Only the real survey buries the vault.
	_check(island.weather._rig.prepare_entry_view() == ("--real" in args),
			"follow camera matches vault cover after respawn")
	# Advance only the crop clock while the scene is paused. The live owner
	# has already run before and after the restore and must not run twice.
	paused = true
	save.world.crops.step(max_wait)
	save.world.crops.step(0.0)
	var seen := {}
	for key in keys:
		var plot: RefCounted = save.world._plots[key]
		_check(plot.wait == 0.0 and plot.items.size() == plot.kinds.size(), "harvest " + key)
		for item in plot.items:
			_check(not seen.has(item) and save.bag.loose.count(item) == 1, "one yield " + key)
			seen[item] = true
	print("RELOAD yields=", seen.size(), " gate=", gate, " checkpoint=", save.player.checkpoint)
	paused = false
	unload_current_scene()
	await _advance(4)
	print("PASS_activity_journey=", passed)
	quit(0 if passed else 1)
