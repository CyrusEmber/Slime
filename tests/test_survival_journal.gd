extends "res://tests/test_build_menu.gd"

var route: Node3D
var journal: CanvasLayer
var folder: String


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if not args.is_empty() else "roundtrip"
	folder = args[1] if args.size() > 1 else "user://journal_test_%d" % OS.get_process_id()
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		quit(1)
		return
	if mode != "read":
		await _start()
		await _save_home()
		if not _passed or mode == "write":
			quit(0 if _passed else 1)
			return
		current_scene.free()
		await process_frame
	await _start()
	await _resume()
	if args.size() < 2:
		for name in ["survival.save", "survival_2.save", "survival_3.save", "preferences.cfg"]:
			for suffix in ["", ".bak", ".tmp"]:
				var path := folder.path_join(name + suffix)
				if FileAccess.file_exists(path):
					_check("cleanup", DirAccess.remove_absolute(path) == OK)
		_check("empty", DirAccess.remove_absolute(folder) == OK)
	print("PASS_survival_journal=", _passed)
	quit(0 if _passed else 1)


func _start() -> void:
	var entry := _start_at_den()
	route = entry.get_node("Islet").course
	family = route.colony
	sites = family.garden.sites
	bag = family.resources
	_check("isolated", not route.has_node("SurvivalJournal"))
	journal = route.enable_journal(folder)


func _click(title: String) -> void:
	var panel: Node = journal.menu._body if journal.choosing else journal._actions
	for button in panel.get_children():
		if button is Button and button.text == title and not button.disabled:
			button.pressed.emit()
			return
	_check("button_" + title, false)


func _save_home() -> void:
	var cues: Array[String] = []
	journal.child_entered_tree.connect(func(child: Node):
		if child is AudioStreamPlayer and child.bus == &"UI" and child.stream and child.can_process():
			cues.append(child.get_meta(&"cue", "")))
	_check("initial_menu", paused and journal.choosing and journal.menu.latest == -1)
	var art: TextureRect = journal.menu.get_node("EmberIsland")
	var before: Vector3 = art.family.residents[1].position
	var response: WeakRef = weakref(art.family.residents[1].thermal)
	var minutes: float = route.get_parent().weather._live_minutes
	_check("title_scene", art.view.world_3d != route.get_world_3d()
			and art.family.residents.size() == family.settings.home_limit
			and root.disable_3d and root.title == "Slime")
	_check("title_sun", art.coast.rig._ember.orb.visible and art.coast.rig._ember.halo.visible
			and art.coast.rig._ember.shell.shader == route.get_parent()._weather_rig._ember.shell.shader)
	for child in art.family.residents:
		_check("title_companion", child.brain.behavior_tree == family.COMPANION_TREE
				and child.shell.material_override is StandardMaterial3D and not child.adult)
	await _key(KEY_END)
	await _key(KEY_ENTER)
	_check("settings", journal.menu.page == journal.menu.Page.SETTINGS)
	_check("settings_audio", cues == ["ui_select", "ui_open"])
	cues.clear()
	_check("living_menu", art.coast.air.time > 0.0 and art.family.residents[1].position != before
			and route.get_parent().weather._live_minutes == minutes and journal.played == 0.0)
	var sliders: Array = journal.menu._body.find_children("*", "HSlider", false, false)
	sliders[1].value = 124
	sliders[1].value = 125
	await _key(KEY_ESCAPE)
	_check("slider_audio", cues == ["ui_select", "ui_close"])
	cues.clear()
	_check("camera_setting", route.camera.sensitivity == 1.25)
	await _key(KEY_ENTER)
	_check("choose", journal.menu.page == journal.menu.Page.NEW and journal.menu.slots.size() == 3)
	journal.menu._select(0)
	_check("create_audio", cues == ["ui_open", "ui_accept"])
	if journal.choosing:
		_check("create", false)
		return
	await _ticks(40)
	_check("title_released", not is_instance_valid(art) and not root.disable_3d
			and response.get_ref() == null)
	_check("fresh", not journal.visible and not paused)
	await _key(KEY_TAB)
	cues.clear()
	await _key(KEY_F9)
	_check("journal_closes_bag", journal.visible and paused
			and not route.get_node("InventoryHUD/InventoryMenu").visible)
	await _key(KEY_F9)
	_check("journal_audio", cues == ["ui_open", "ui_close"])
	var tech := route.get_node("Resonance")
	tech.has_plans = true
	journal._process(60.0)
	var saved: Dictionary = journal.slot.read()
	_check("autosave", saved.get("plans", false) and not saved.get("water", true))
	if saved.is_empty():
		return
	_check("independent", journal.progress(saved).count(true) == 1)
	var player: Node3D = route.player_state
	player.water_learned = true
	_check("growth", player.resize(family.settings.initial_limit))
	await _ticks(4)
	family._use_core()
	family._use_core()
	family._use_core()
	await _ticks(4)
	if family.home == null:
		_check("birth", false)
		return
	family.home.grow(family.settings.initial_limit - family.home.volume)
	family.outing.cycle()
	family.outing._pack(bag.add_item("grain", family._den))
	family.add_resident(family._den).grow(0.07)
	family.foraging.restore(true, true, 8.0)
	family.campfire.toggle()
	_give("gel")
	_check("line", family.garden.build("gel_nest"))
	_give("gel")
	_check("sac", family.garden.build("storage_sac"))
	_give("mycelium")
	bag.carried.back().mill_culture = true
	_check("storage", bag.store_last(family.garden.storage, 1))
	for id in ["campfire", "storage_sac", "mycelium_bed", "bowl"]:
		for kind in sites.costs(id):
			_give(kind)
		if not sites.place(id, _find(id)):
			_check("placement_" + id, false)
			return
	sites.placed[0].node.toggle()
	_give("clay")
	_check("placed_storage", bag.store_last(sites.placed[1].storage, 1))
	sites.placed[2].plot.wait = 2.0
	_give("berry")
	_check("bowl", family.garden.pour(sites.placed[3]))
	family.garden.crops.mill_culture = true
	_give("stone")
	_check("space", bag.exchange_space_item(bag.carried.back().get_instance_id(), 5))
	_give("clay")
	route.get_node("Kiln")._try_fire()
	_give("berry")
	_give("clay")
	tech._craft()
	tech._cooldown = 5.0
	tech.delivered = true
	_save_world()
	route.get_node("InventoryHUD")._layout.assign([0, 0, 0, bag.carried[0].get_instance_id(), 0, 0, 0, 0])
	await _key(KEY_F9)
	_check("open", paused and journal.visible)
	var total: Label = journal._total
	TranslationServer.set_locale("zh_CN")
	await process_frame
	var chinese := total.text
	TranslationServer.set_locale("en")
	await process_frame
	_check("language", paused and total.text != chinese and total.text.contains("9 / 9"))
	cues.clear()
	_click("Save now")
	_check("manual_audio", cues == ["ui_accept"])
	_check("manual", journal._message.text == "Saved" and journal.slot.read().get("unlocked", false))
	await _key(KEY_ESCAPE)
	_check("free_play", not paused and not journal.visible)
	# A second harvest has not reached the den yet. Closing must save this exact state.
	bag.carried[0].delivery_pending = true
	journal.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check("backup", FileAccess.file_exists(journal.slot.path + ".bak")
			and journal.slot.read().carried[0].pending)


func _save_world() -> void:
	var biomes: Node = journal.snapshot.world._biomes()
	if biomes and biomes.volcano:
		var volcano: Node = biomes.volcano
		_check("volcano_harvest_for_save", not volcano.trees.is_empty()
				and volcano.harvest(volcano.trees.keys().front()))
	if biomes:
		var normal: Node3D = bag.add_item("wood", family._den + Vector3.UP)
		normal.freeze = true
		var branch: RigidBody3D = bag.add_item("wood", family._den + Vector3.UP * 2)
		branch.freeze = true
		bag.set_branch(branch, true)
	var weather: Node = route.get_parent().weather
	weather.set_day_minute(721)
	weather.change({"rain": 0.4, "cloud": 0.8})
	route.camera._orbit_yaw = 0.75
	route._break_requested = true
	bag.visited["kingdom"] = true
	bag.visited["item/berry"] = true
	var camp := route.get_node("Outpost")
	camp.plans_available = true
	camp.people[0].body.health = 3.0
	var wheat: RefCounted = family.garden.crops.plots.filter(func(p): return p.id == "wheat")[0]
	for item in wheat.items:
		_check("wheat_harvest", bag.consume_loose(item))
	wheat.items.clear()
	wheat.wait = 15.0
	var drop: Node3D = bag.add_item("lock_token", family._den + Vector3.UP)
	drop.delivery_pending = true
	for host in journal.snapshot.world._places.values():
		var craft: Node = host.get_node_or_null("Workshop")
		if craft and craft.kind == "timber":
			craft._drop("pine_resin", Vector3.UP)
		var mill: Node = host.get_node_or_null("Threshing")
		if mill:
			mill.grinding = 1.4


func _check_world(world: Dictionary) -> void:
	var biomes: Node = journal.snapshot.world._biomes()
	if biomes:
		var kinds := {}
		for row in world.loose:
			if row.kind != "wood":
				continue
			var item: RigidBody3D = bag.pickup_for(bag.pickup_entity(row.object_key))
			kinds[row.branch] = true
			_check("wood_identity", item and item.has_meta(&"outdoor_wood") == row.branch
					and (item.get_meta(&"kind", "") == "stick") == row.branch
					and bag.branches.count(item) == int(row.branch))
		_check("mixed_supply", kinds.size() == 2)
	if biomes and biomes.volcano:
		var volcano: Node = biomes.volcano
		_check("volcano_restored_once", world.volcano_spent.size() == 1
				and volcano.spent_keys() == world.volcano_spent
				and not volcano.harvest(world.volcano_spent.keys().front()))
	else:
		_check("no_unowned_volcano_sites", world.volcano_spent.is_empty())
	var weather: Node = route.get_parent().weather
	_check("clock", is_equal_approx(weather._live_minutes, world.weather.minutes))
	var saved := preload("res://scripts/slime_forms/saved_weather.gd")
	var legacy: Dictionary = world.weather.duplicate(true)
	_check("current_deposits", legacy.surfaces.reference.size() == 4 and saved.valid(weather, legacy))
	legacy.surfaces.reference.resize(3)
	for sample in legacy.surfaces.fixed.values():
		sample.resize(3)
	_check("legacy_deposits", saved.valid(weather, legacy))
	legacy.surfaces.reference.append("bad")
	_check("invalid_absorption", not saved.valid(weather, legacy))
	_check("weather", is_equal_approx(weather.state.air.rain, 0.4)
			and str(weather.schedule.snapshot().rng) == world.weather.schedule.rng)
	_check("preferences", route.camera.sensitivity == 1.25 and is_equal_approx(route.camera._orbit_yaw, 0.75))
	_check("exploration", bag.visited.has("kingdom") and not route._break_requested)
	_check("discovered items", bag.visited.has("item/berry"))
	_check("learned buildings", sites.learned("nutrient_pool") and sites.learned("mycelium_bed")
			and sites.menu._buttons[5].visible and not bag.pickup_card.visible)
	var camp := route.get_node("Outpost")
	_check("camp", camp.plans_available and camp.people[0].body.health == 3.0)
	var wheat: RefCounted = family.garden.crops.plots.filter(func(p): return p.id == "wheat")[0]
	_check("harvest", wheat.items.is_empty() and wheat.wait > 14.0 and wheat.wait <= 15.0)
	var tokens: Array = bag.loose.filter(func(item): return item.kind == "lock_token" and item.delivery_pending)
	_check("drop", tokens.size() == 1 and tokens[0].position.distance_to(family._den + Vector3.UP) < 0.5)
	for host in journal.snapshot.world._places.values():
		var craft: Node = host.get_node_or_null("Workshop")
		if craft and craft.kind == "timber":
			_check("workshop", craft.spent and craft.reward in bag.loose and craft.reward.kind == "pine_resin")
		var mill: Node = host.get_node_or_null("Threshing")
		if mill:
			_check("mill", mill.grinding > 1.0)


func _check_slots() -> void:
	var slot: RefCounted = journal.slot
	var other := preload("res://scripts/slime_forms/survival_slot.gd").new(folder, journal.snapshot.valid, 1)
	var data: Dictionary = journal.snapshot.capture()
	var resource_state := data.duplicate(true)
	resource_state.world.volcano_spent = {"site": "bad"}
	_check("invalid volcano harvest", not journal.snapshot.valid(resource_state))
	resource_state.world.volcano_spent = {"volcano/foreign/0/0": true}
	_check("foreign volcano harvest", not journal.snapshot.valid(resource_state))
	resource_state.world.erase("volcano_spent")
	resource_state.world.erase("meadow_growth")
	for row in resource_state.world.loose:
		row.erase("branch")
	_check("legacy resources", journal.snapshot.valid(resource_state))
	resource_state.world.loose[0].branch = "invalid"
	_check("invalid branch provenance", not journal.snapshot.valid(resource_state))
	var duplicate_id := data.duplicate(true)
	duplicate_id.travel_cargo[0].object_key = duplicate_id.carried[0].object_key
	_check("duplicate_cargo_key", not journal.snapshot.valid(duplicate_id))
	var legacy := data.duplicate(true)
	legacy.carried[0].erase("object_key")
	legacy.erase("world")
	legacy.erase("saved_at")
	legacy.erase("played")
	legacy.version = 1
	var payload := JSON.stringify(legacy)
	var old := FileAccess.open(slot.path, FileAccess.WRITE)
	old.store_string(payload.sha256_text() + "\n" + payload)
	old.close()
	_check("legacy", slot.read().get("version") == 1 and not slot.recovered)
	data.played = 600.0
	_check("second", other.write(data) and slot.read().played != 600.0)


func _resume() -> void:
	_check("prompt", paused and journal.choosing and journal.menu.latest == 0)
	if not _passed:
		return
	var path: String = journal.menu.slots[0].path
	var before := FileAccess.get_sha256(path)
	_click("New game")
	journal.menu._select(0)
	_click("Cancel")
	await _key(KEY_ESCAPE)
	journal.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	_check("no_overwrite", before == FileAccess.get_sha256(path))
	var original: Dictionary = journal.menu.records[0]
	# Simulate a legacy slot with no pickup history for the traveler's gel.
	# Keep the built facilities learned so they cannot supply this discovery.
	_check("saved_traveler_cargo", original.travel_cargo[0].kind == "grain")
	original.travel_cargo[0].kind = "gel"
	for key in ["item/gel", "build/spring_pad", "build/nap_mat"]:
		original.world.visited.erase(key)
	_click("Continue")
	_check("running", not paused and not journal.choosing)
	_check_world(original.world)
	var saved_loose: Dictionary = original.world.loose[0]
	var entity: int = bag.pickup_entity(saved_loose.object_key)
	_check("loose_identity", entity != 0 and instance_from_id(bag._entities.read(entity, &"view")) in bag.loose)
	_check("location", route.player_state.body.body_center().is_equal_approx(route._vector(original.at)))
	_check("pending", bag.carried[0].delivery_pending)
	_check("growth", family.mature and family.residents.size() == 2 and family.home.adult
			and is_equal_approx(family.residents[1].volume, original.children[1].volume)
			and is_equal_approx(route.player_state.volume_ratio, original.volume))
	_check("traveler", family.outing.adult == family.home
			and family.outing.cargo.size() == 1 and family.outing.cargo[0].kind == "gel")
	_check("legacy_traveler_discovery", bag.visited.has("item/gel") and sites.learned("spring_pad")
			and sites.learned("nap_mat") and not bag.pickup_card.visible)
	_check("reserve", family.foraging.gathered and family.foraging.reserve in bag.loose)
	_check("bags", bag.space_bag[5].kind == "stone" and bag.carried.size() == 1
			and bag.carried[0].kind == "berry" and bag.carried[0] not in bag.loose)
	_check("grid", route.get_node("InventoryHUD")._layout[3] == bag.carried[0].get_instance_id())
	_check("kiln", route.get_node("Kiln").firing_state() > 0)
	_check("den", family.garden.storage[0].mill_culture and family.garden.crops.mill_culture
			and family.garden.installed.has("gel_nest") and family.campfire.lit)
	_check("placed", sites.placed.size() == 4 and not sites.placed[0].node.lit
			and sites.placed[1].storage[0].kind == "clay" and sites.placed[3].nutrition > 0
			and sites.placed[3].at.is_equal_approx(route._vector(original.sites[3].at))
			and is_equal_approx(sites.placed[2].plot.wait, original.sites[2].plot.wait))
	_check("technology", route.player_state.water_learned and route.player_state.profiles.has("resonance")
			and route.get_node("Resonance").delivered and route.get_node("Resonance")._cooldown > 0)
	await _ticks(5)
	_check("arrival", not bag.carried[0].delivery_pending)
	_check("live_ai", family.home.brain != null and sites.placed[2].plot.wait < original.sites[2].plot.wait)
	var invalid := original.duplicate(true)
	invalid.sites[1].items[0].kind = "unknown"
	_check("reject", not journal.slot.write(invalid) and before == FileAccess.get_sha256(journal.slot.path))
	var broken := FileAccess.open(journal.slot.path, FileAccess.WRITE)
	broken.store_string("truncated")
	broken.close()
	_check("recovery", journal.slot.read().get("unlocked", false) and journal.slot.recovered)
	_check("repair", journal.save() and not journal.slot.read().is_empty() and not journal.slot.recovered)
	_check_slots()
	current_scene.free()
	await process_frame
	await _start()
	_check("newest", journal.menu.latest == 1)
	_click("Select save")
	_check("manual_slot", journal.menu.records[0].version == 1 and journal.menu.records[1].played == 600)
	await _key(KEY_ESCAPE)
	_click("New game")
	journal.menu._select(0)
	_click("Replace save")
	_check("replace", not paused and journal.slot.read().get("children", [1]).is_empty()
			and not FileAccess.file_exists(journal.slot.path + ".bak"))
	broken = FileAccess.open(journal.slot.path, FileAccess.WRITE)
	broken.store_string("bad")
	broken.close()
	current_scene.free()
	await process_frame
	await _start()
	_check("unreadable", paused and journal.choosing and journal.menu.records[0].is_empty()
			and journal.menu.latest == 1 and not journal.save() and FileAccess.get_file_as_string(path) == "bad")
	_click("New game")
	journal.menu._select(0)
	_click("Replace save")
	_check("confirmed_reset", not paused and not journal.slot.read().is_empty())
	before = FileAccess.get_sha256(path)
	current_scene.free()
	await process_frame
	await _start()
	_click("Select save")
	journal.menu._select(1)
	_check("select_second", not paused and journal.slot.path.ends_with("survival_2.save")
			and family.residents.size() == 2 and journal.save() and before == FileAccess.get_sha256(path))
	await _key(KEY_F9)
	journal.played = 901.0
	_click("Save and return")
	_check("return_pending", not paused and route.get_parent().restart_pending)
	if not _passed:
		return
	await scene_changed
	route = current_scene.get_node("Islet").course
	journal = route.enable_journal(folder)
	_check("return_menu", paused and journal.choosing and journal.menu.latest == 1
			and journal.menu.records[1].played == 901.0)
	_click("New game")
	journal.menu._select(2)
	_check("third", not paused and journal.slot.path.ends_with("survival_3.save")
			and journal.slot.read().children.is_empty() and before == FileAccess.get_sha256(path))
