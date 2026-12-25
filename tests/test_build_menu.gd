extends "res://tests/test_phase_three.gd"

var family: Node3D
var sites: Node3D
var bag: Node3D


func _give(kind: String) -> void:
	_check("load_" + kind, bag.collect_item(bag.add_item(kind, family.player.body.body_center())))


func _find(id: String) -> Vector3:
	for r in [3.2, 4.5, 5.6, 2.3]:
		for i in 48:
			var at: Vector3 = family._den + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 48) * r
			at.y = bag.terrain.height_at(at.x, at.z)
			if sites.problem(id, at).is_empty():
				return at
	return Vector3.INF


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(1280, 720)
	var entry := _start_at_den()
	await _ticks(45)
	family = entry.get_node("Islet").course.colony
	sites = family.garden.sites
	var cues := []
	sites.child_entered_tree.connect(func(node): cues.append(node.get_meta(&"cue", "")))
	bag = family.resources
	family.campfire.toggle()
	await _key(KEY_M)
	var phase: float = family.campfire._phase
	await _ticks(12)
	_check("menu", not paused and sites.menu.visible and family.campfire._phase > phase)
	family.campfire.toggle()
	for i in sites.menu.IDS.size():
		await _key(KEY_1 + i)
		_check("shortcut_%d" % i, sites.menu.selected == sites.menu.IDS[i])
		_check("usage_%d" % i, not sites.menu._usage.text.is_empty())
		_check("preview_%d" % i, sites.menu._ghost.get_child_count() > 0 and sites.placed.is_empty())
	await _key(KEY_3)
	var lang := root.get_node("Language")
	var original_locale := TranslationServer.get_locale()
	var energy: Control = entry.get_node("Islet").course.get_node("InventoryHUD")._energy_card
	for code in ["en", "zh_CN"]:
		lang.set_language(code, false)
		await process_frame
		await process_frame
		var bounds: Rect2 = sites.menu._panel.get_global_rect()
		print("Build ", code, " ", bounds, " energy ", energy.get_global_rect(), " viewport ", root.get_visible_rect())
		_check("build_fit_" + code, root.get_visible_rect().encloses(bounds)
				and not bounds.intersects(energy.get_global_rect()) and sites.menu.selected == "storage_sac")
	lang.set_language(original_locale, false)
	await process_frame
	sites.menu._cursor = sites.menu._panel.get_global_rect().get_center()
	_check("panel_blocks_placement", not sites.menu._update_preview())
	_check("nest_hint", sites.menu._requirements.text.contains(tr(sites.NEST_HINT)))
	_check("empty_bag", sites.menu._requirements.text.contains("0 / 1"))
	_give("gel")
	await _ticks(3)
	_check("live_cost", sites.menu._requirements.text.contains("1 / 1"))
	await _key(KEY_ESCAPE)
	_check("cancel_keeps_gel", bag.carried.size() == 1)
	_check("clear_test_gel", bag.consume_carried("gel", 1))
	_check("cancel", not paused and sites.placed.is_empty())
	var first: Vector3 = family._den + Vector3.LEFT * 2.15
	print("first site ",sites.problem("campfire", first))
	_check("out_of_range", not sites.place("campfire", family._den + Vector3.LEFT * 15))
	_check("silent_preview", not cues.has("build"))
	for id in ["campfire", "campfire", "gel_nest", "storage_sac", "storage_sac", "mycelium_bed", "mycelium_bed", "bowl"]:
		for kind in sites.costs(id):
			_give(kind)
		var at := _find(id)
		print(id, " ",at - family._den)
		if not sites.place(id, at):
			_check("placement_" + id, false)
			quit(1)
			return
		_check("paid_" + id, bag.carried.is_empty() and not sites.place("campfire", at))
		_check("placement_sound_" + id, cues.count("build") == sites.placed.size())
	var records: Array = sites.placed
	await _key(KEY_M)
	_check("nest_unlocked", not sites.menu._requirements.text.contains(tr(sites.NEST_HINT)))
	_check("spent_gel", sites.menu._requirements.text.contains("0 / 1"))
	await _key(KEY_ESCAPE)
	records[0].node.toggle()
	_check("independent_fire", not records[0].node.lit and records[1].node.lit)
	_check("independent_beds", not is_same(records[5].plot, records[6].plot))
	_give("berry")
	_check("meal", family.garden.pour(records[7]))
	var food: int = records[7].nutrition
	_give("gel")
	_check("blocked_refund", not sites.place("storage_sac", records[3].at) and bag.carried.size() == 1)
	_check("upgrade", sites.place("nutrient_pool", records[7].at) and records.size() == 8 and records[7].nutrition == food)
	family.player.spawn("primitive", records[3].at + Vector3.UP * 0.52)
	await _ticks(6)
	_give("berry")
	await _press(&"nest_use")
	_check("separate_storage", records[3].storage.size() == 1 and records[4].storage.is_empty())
	await _press(&"nest_take")
	_check("take_back", records[3].storage.is_empty() and bag.carried.size() == 1)
	quit(0 if _passed else 1)
