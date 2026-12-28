extends SceneTree

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const PCG := preload("res://scenes/pcg_test.tscn")
const PLAY := preload("res://scenes/play_test.tscn")
const PROBE := Vector2(-418, 193)
var passed := true


class FailedEntry extends "res://scripts/environment/islet_graybox.gd":
	var dispatched := false

	func _prepare_regions(_plan: RefCounted, _scheduler: Node) -> void:
		dispatched = true

	func _build_crest(_level: float, _scheduler: Node = null) -> void:
		dispatched = true


func _check(ok: bool, label: String) -> void:
	if not ok:
		passed = false
		push_error(label)


func _plan(data: Dictionary) -> Rules:
	var plan := Rules.new()
	_check(plan.parse(data), "parse mainland")
	plan.valley.mainland.provider = Provider
	return plan


func _survey(host: Node3D, data: Dictionary, folder: String, warm: bool) -> Rules:
	var plan := _plan(data)
	var start := Time.get_ticks_usec()
	plan.valley.prepare(0, folder)
	var ready := Time.get_ticks_usec()
	var prepared := plan.valley.field
	_check(prepared.cache_hit == warm, "expected relief cache state")
	plan.capital_island = host.is_pcg_entry()
	_check(host.generate_plan(plan, 0), "F7 survey")
	print("PCG warm=", warm, " relief_ms=", (ready - start) / 1000.0,
			" total_ms=", (Time.get_ticks_usec() - start) / 1000.0)
	_check(plan.valley.field == prepared, "consume prepared relief exactly once")
	_check(plan.valley.field.cache_hit == warm, "retain cache hit")
	_check(plan.valley.field.height(PROBE) < 0 and plan.results[999].count == 0,
			"submerged grove must not inherit outgoing dry terrain")
	return plan


func _failure(data: Dictionary, folder: String, environment: Dictionary) -> void:
	var broken := _plan(data)
	broken.valley.prepare(0, folder)
	var field := broken.valley.field
	var original := field.beds.duplicate()
	for zone in broken.regions:
		zone.full_size = false
	var host := FailedEntry.new()
	# The island starts independent beach work before it surveys the mainland.
	# Let the real scheduler join those workers even when the survey fails.
	var loader := preload("res://scripts/gen/world_load.gd").new()
	root.add_child(loader)
	loader.set_process(false)
	loader.set_physics_process(false)
	loader.cache_folder = folder
	var result := await host.build_environment(environment, {"plan": broken, "scheduler": loader})
	_check(loader._jobs.has(&"sand_contact") and loader._jobs.has(&"island_collision"), "beach jobs started")
	root.remove_child(loader)
	_check(loader._jobs.is_empty() and loader.models.tickets.is_empty(), "failed load joins workers")
	loader.free()
	_check(not result and not host.dispatched and "site=capital" in broken.valley.mainland.error,
			"failed survey stops before region and water preparation")
	_check(broken.valley.routes == null and broken.results.is_empty() and field.beds == original
			and field.heights == field.natural, "first failure leaves prepared relief clean")
	_check(broken.parse(data) and host.generate_plan(broken, 0) and broken.valley.field == field,
			"retry can consume the same prepared field")
	host.free()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "cache":
		push_error("Run ./verify.ps1 pcg_generation with an isolated cache")
		quit(1)
		return
	var source := Rules.new()
	_check(source.read_file(Rules.WORLD), "load world")
	var data := source.draft()
	data.valley.mode = "mainland"
	data.valley.terrain_seed = 2485
	var old := _plan(data)
	old.valley.prepare(0)
	_check(old.valley.field.height(PROBE) > 1, "outgoing dry terrain")
	var lab := PCG.instantiate()
	var game := PLAY.instantiate()
	var island := game.get_node("Islet")
	var environment: Dictionary = preload("res://data/environment/environment.tres").to_row()
	for host in [lab, island]:
		host._island_scale = 2.0
		host._stretch = Vector2(environment.west.stretch[0], environment.west.stretch[1])
	lab.pcg_plan = old
	data.valley.terrain_seed = 76
	data.regions.append(Rules.region(999, Rect2(PROBE - Vector2.ONE, Vector2(2, 2))))
	var cold := _survey(lab, data, args[1], false)
	var warm := _survey(lab, data, args[1], true)
	_check(cold.samples == warm.samples and cold.results == warm.results and cold.buildings == warm.buildings
			and cold.valley.field.beds == warm.valley.field.beds and cold.valley.routes.roads == warm.valley.routes.roads
			and cold.valley.mainland.lots == warm.valley.mainland.lots, "cold and warm survey agree")
	lab.pcg_plan = null
	var clean := _survey(lab, data, args[1], true)
	_check(cold.samples == clean.samples and cold.buildings == clean.buildings, "F7 matches a clean start")
	island.pcg_plan = old
	var play := _survey(island, data, args[1], true)
	island.pcg_plan = null
	var replay := _survey(island, data, args[1], true)
	_check(play.samples == replay.samples and play.valley.routes.roads == replay.valley.routes.roads,
			"play entry independent of outgoing scene")
	var live := warm.valley
	var bed := live.field.beds.duplicate()
	var road := live.field.track.duplicate()
	var samples := warm.samples.duplicate(true)
	warm.reroll(warm.regions[6])
	_check(not lab.generate_plan(warm, 0, func(_next): return false), "reject activation")
	_check(warm.valley == live and warm.draft() == live.mainland.accepted and warm.samples == samples
			and live.field.beds == bed and live.field.track == road, "rollback leaves live terrain intact")
	warm.reroll(warm.regions[6])
	var previous_field := live.field
	var isolated := func(next):
		return next.field != previous_field and next.field.cache_hit and previous_field.beds == bed
	_check(lab.generate_plan(warm, 0, isolated) and warm.valley.field == previous_field
			and warm.valley.field.cache_hit, "edit reuses isolated relief")
	var edited := _survey(lab, warm.draft(), args[1], true)
	_check(edited.valley.field.beds == warm.valley.field.beds and edited.samples == warm.samples
			and edited.valley.field.track == warm.valley.field.track, "edited grades match clean reconstruction")
	warm.capital_island = false
	_check(island.generate_plan(warm, 0) and warm.valley.field.beds == _survey(
			island, warm.draft(), args[1], true).valley.field.beds, "changing entry refreshes the bay")
	await _failure(data, args[1], environment)
	lab.free()
	game.free()
	print("PASS_PCG_GENERATION=", passed)
	quit(0 if passed else 1)
