extends "res://tools/probe_survival.gd"

## Fresh play entry per run. Use --fixed-fps 60 and -- --family for family-first.
var family: Node3D
var fire: Node3D
var start_frame: int
var plot: Dictionary
var completed := false


func _run() -> void:
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	start_frame = Engine.get_physics_frames()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--round="):
			var folder := "res://screenshots/islet/" + arg.trim_prefix("--round=").validate_filename()
			_check("motion_folder", DirAccess.make_dir_recursive_absolute(folder) == OK)
			physics_frame.connect(_record.bind(folder))
	await _ticks(35)
	route = entry.get_node("Islet").course
	state = route.player_state
	bag = route.resources
	family = route.colony
	garden = family.garden
	fire = family.campfire
	for crop in garden.crops.plots:
		if crop.id == "oil_fruit":
			plot = crop
	_check("fresh", state.form_id == "primitive" and not fire.built and family.home == null)
	if "--family" in OS.get_cmdline_user_args():
		await _family_first()
	else:
		await _player_first()
	_stamp("finished")
	quit(0 if _passed and completed else 1)


func _record(folder: String) -> void:
	var frame := Engine.get_physics_frames() - start_frame
	if frame % 6 or not is_instance_valid(family):
		return
	var actor := "family" if family.home else "player"
	var oil: RefCounted = family.home.oil_reaction if family.home else bag.oil_reaction
	if not oil.digesting and family._serving == null and _count("oil_fruit") == 0:
		return
	if oil.elapsed > 12 and not oil.burning:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_jpg("%s/%s_%05d.jpg" % [folder, actor, frame], 0.94) != OK:
		_check("motion_frame", false)


func _stamp(label: String) -> void:
	var seconds := float(Engine.get_physics_frames() - start_frame) / Engine.physics_ticks_per_second
	print("%.3fs " % seconds, label, " player=", state.volume_ratio, " home=", family.home.volume if family.home else 0, " lit=", fire.lit)


func _until(label: String, condition: Callable, seconds: float) -> bool:
	for i in ceili(seconds * Engine.physics_ticks_per_second):
		if condition.call():
			_stamp(label)
			return true
		await physics_frame
	_stamp("timeout " + label)
	print("visit=", family.visit, " cooldown=", family.visit_cooldown, " plot=", plot.items.size(), " at=", _at(), " cargo=", bag.inventory_summary().counts)
	_check(label, false)
	return false


func _player_first() -> void:
	var oil: RefCounted = bag.oil_reaction
	await _go(2.25, 4.85)
	for i in 2:
		await _press(&"cargo_collect")
	_check("carriage", _count("oil_fruit") == 2 and not oil.digesting and plot.items.is_empty())
	_stamp("harvest")
	await _go(0, 4.45)
	await _press(&"campfire_toggle")
	_check("clean", fire.lit and not oil.digesting)
	await _press(&"cargo_eat")
	_check("drops", oil.digesting and not oil.exposed() and _count("oil_fruit") == 1)
	_stamp("meal")
	if not await _until("film", oil.exposed, 4):
		return
	var full: float = state.volume_ratio
	Input.action_press("move_back")
	var ignited := await _until("ignition", func(): return oil.burning, 2)
	Input.action_release("move_back")
	if not ignited:
		return
	await _go(0, 4.45)
	_check("escaped", oil.burning and not fire.warm_at(state.body.body_center()))
	_stamp("escape")
	if not await _until("burnout", func(): return oil.scorched and not oil.burning, 5):
		return
	await _ticks(6)
	_check("shrink", is_equal_approx(state.volume_ratio, full - 4 * oil.settings.loss_per_tick))
	if not await _until("regrown", func(): return plot.items.size() == 2, 20):
		return
	await _go(2.25, 4.85)
	await _press(&"cargo_collect")
	_check("second_harvest", _count("oil_fruit") == 2 and plot.items.size() == 1)
	_stamp("second harvest")
	await _go(0, 4.45)
	await _press(&"cargo_eat")
	if not await _until("second film", oil.exposed, 4):
		return
	await _press(&"campfire_toggle")
	await _go(0, 6.25)
	_check("cold_site", not fire.lit and oil.exposed())
	await _until("expiry", oil.can_eat, 19)
	_check("prevented", oil.burn_elapsed == 0 and family.home == null)
	completed = true


func _cross(outbound: bool) -> void:
	await _go(1.92, 1.45 if outbound else -4.85)
	await _go(1.92, -4.85 if outbound else 1.45)


func _berries_ready() -> bool:
	var ripe := 0
	for item in bag.loose:
		if item.kind == "berry" and item.position.distance_to(state.body.body_center()) < 1.0:
			ripe += 1
	return ripe >= 3


func _family_first() -> void:
	await _cross(true)
	await _go(-0.6, -4.85)
	await _press(&"cargo_collect")
	_check("clay", _count("clay") == 1)
	await _go(0.96, -4.85)
	for i in 2:
		await _press(&"cargo_eat")
		await _ticks(25)
	_check("growth", is_equal_approx(state.volume_ratio, family.settings.initial_limit))
	await _cross(false)
	await _go(1.05, 3.2)
	await _press(&"den_interact")
	if not await _until("fired", func(): return _loose_shells(route) == 1, 5):
		return
	await _press(&"cargo_collect")
	await _go(-0.6, 3.8)
	await _press(&"bowl_interact")
	_check("bowl", family.bowl_ready)
	for i in 3:
		await _press(&"core_interact")
	if not await _until("split", func(): return family.home != null, 2):
		return
	for trip in 3:
		if trip == 2:
			await _go(-1.7, 1.6)
			await _go(-1.7, -4.1)
			await _go(-3.38, -3.55)
		else:
			await _cross(true)
			await _go(0.96, -4.85)
		if not await _until("ripe berries", _berries_ready, 15):
			return
		for i in 3:
			await _press(&"cargo_collect")
		_check("berries", _count("berry") == 3)
		if not _passed:
			return
		if trip == 2:
			await _go(-1.7, -4.1)
			await _go(-1.7, 1.6)
		else:
			await _cross(false)
		await _go(-0.6, 3.8)
		for i in 3:
			await _press(&"bowl_interact")
			if not await _until("feed", func(): return not family.bowl_full or family.home.adult, 6):
				return
	if not await _until("adult", func(): return family.home.adult, 2):
		return
	await _go(0, 4.45)
	await _press(&"campfire_toggle")
	var home: Node3D = family.home
	var oil: RefCounted = home.oil_reaction
	if not await _until("warm", func(): return family._warmed, 20):
		return
	if not await _until("harvest", func(): return family.dinner_cargo.size() == 2, 55):
		return
	if not await _until("presentation", func(): return family._serving != null, 10):
		return
	if not await _until("meal", func(): return oil.digesting, 5):
		return
	_check("family_first", bag.oil_reaction.elapsed == 0 and family.leftovers.size() == 1 and not oil.exposed())
	var full: float = home.volume
	if not await _until("film", oil.exposed, 4):
		return
	if not await _until("ignition", func(): return oil.burning, 10):
		return
	_check("window", oil.elapsed >= oil.settings.film_onset_s + oil.settings.intervention_s)
	if not await _until("escape", func(): return not fire.warm_at(home.position) and oil.burning, 4):
		return
	if not await _until("burnout", func(): return oil.scorched and not oil.burning, 5):
		return
	_check("shrink", fire.lit and home.adult and is_equal_approx(home.volume, full - 4 * oil.settings.loss_per_tick))
	if not await _until("leftover meal", func(): return family.leftovers.is_empty() and oil.digesting, 50):
		return
	if not await _until("second film", oil.exposed, 4):
		return
	await _ticks(60)
	await _press(&"campfire_toggle")
	_stamp("doused")
	_check("intervene", not fire.lit and oil.exposed())
	await _until("expiry", oil.can_eat, 19)
	_check("prevented", oil.burn_elapsed == 0)
	await _press(&"campfire_toggle")
	completed = await _until("second harvest", func(): return family.dinner_cargo.size() == 2, 45)
