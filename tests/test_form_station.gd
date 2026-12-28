extends "res://tests/test_phase_three.gd"

var _menu: CanvasLayer
var _state: Node3D
var _bag: Node3D


func _select(id: String) -> void:
	if not _menu.visible:
		await _press(&"cargo_collect")
	_check("open_" + id, _menu.visible)
	var tab: Control = _menu._leave if id.is_empty() else _menu._tabs[id]
	var hover := InputEventMouseMotion.new()
	hover.position = tab.get_global_transform_with_canvas() * (tab.size * 0.5)
	hover.global_position = hover.position
	root.push_input(hover, true)
	await process_frame
	_check("hover_" + id, _menu.selected == id)


func _change(id: String, after: float) -> void:
	await _select(id)
	await _press(&"cargo_collect")
	_check("changed_" + id, not _menu.visible and _state.form_id == id
			and is_equal_approx(_state.volume_ratio, after))
	await _ticks(18)


func _give(kind: String) -> void:
	_check("carry_" + kind, _bag.collect_item(_bag.add_item(kind, _state.checkpoint)))


func _run() -> void:
	var route = _start_at_den().get_node("Islet").course
	_state = route.player_state
	_bag = route.resources
	_check("full_volume", _state.resize(1.0))
	var station = _state.station
	_menu = station.menu
	var at: Vector3 = station.global_position + Vector3(0.46, 0.53, 0.75)
	await _ticks(30)
	_check("initial", not station.nearby() and not _menu.visible)
	_check("den_only", not _state.request_form("fire") and not _state.request_form("stone"))
	_state.spawn("primitive", at)
	await _ticks(30)
	_give("fired_shell")
	await _select("rock")
	_check("requires_armor", _menu.quote.reason == "Learn Armored Stone first")
	await _press(&"cargo_collect")
	_check("no_spend", _menu.visible and _bag.carried.size() == 1 and _state.volume_ratio == 1.0)
	await _select("")
	await _press(&"cargo_collect")
	_check("leave", not _menu.visible and _state.learned_forms.is_empty())
	_give("stone")
	await _select("stone")
	var language := root.get_node("Language")
	var original := TranslationServer.get_locale()
	language.set_language("en", false)
	await _ticks(3)
	var english: String = _menu._material.text
	language.set_language("zh_CN", false)
	await _ticks(3)
	_check("live_language", _menu.selected == "stone" and _menu.quote.cost == 10
			and _menu._material.text != english and _menu._material.text.contains("1 / 1"))
	language.set_language(original, false)
	await _press(&"cargo_collect")
	await _ticks(18)
	_check("armor", _state.form_id == "stone" and is_equal_approx(_state.volume_ratio, 0.9)
			and _bag.carried.size() == 1 and _bag.carried[0].kind == "fired_shell")
	await _change("rock", 0.7)
	_give("oil_fruit")
	await _change("fire", 0.5)
	_check("learned", _state.learned_forms == ["stone", "rock", "fire"] and _bag.carried.is_empty())
	await _change("primitive", 0.5)
	await _change("rock", 0.45)
	await _change("stone", 0.4)
	await _change("fire", 0.35)
	await _change("stone", 0.30)
	_check("last_five", _state.resize(0.05))
	await _ticks(18)
	await _select("fire")
	await _press(&"cargo_collect")
	_check("lethal", _menu.visible and _menu.quote.reason == "Not enough gel"
			and _state.form_id == "stone" and is_equal_approx(_state.volume_ratio, 0.05))
	await _change("primitive", 0.05)
	await _select("water")
	_state.spawn("primitive", _state.checkpoint)
	await _ticks(20)
	_check("safe_exit", not _menu.visible and not station.nearby() and _state.learned_forms.size() == 3)
	_state.unlock_variant("resonance", "stone")
	_state.volume_ratio = 0.7
	_state.spawn("primitive", at)
	await _ticks(36)
	_give("berry")
	await _change("resonance", 0.65)
	_check("resonance_keeps_cargo", _bag.carried.size() == 1 and _bag.carried[0].kind == "berry")
	await _change("primitive", 0.65)
	_bag.consume_carried("berry", 1)
	var snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd").new(route)
	_state.water_learned = true
	var saved: Dictionary = JSON.parse_string(JSON.stringify(snapshot.capture(), "", true, true))
	_check("valid_snapshot", snapshot.valid(saved))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--test-slot="):
			var slot := preload("res://scripts/slime_forms/survival_slot.gd").new(
					arg.trim_prefix("--test-slot="), snapshot.valid)
			_check("save", not slot.exists() and slot.write(saved))
			_check("read", slot.read().get("learned", []) == saved.learned)
	var legacy := saved.duplicate(true)
	legacy.erase("learned")
	_check("legacy", snapshot.valid(legacy))
	var invalid := saved.duplicate(true)
	invalid.learned.erase("stone")
	_check("reject_rock_without_armor", not snapshot.valid(invalid))
	current_scene.free()
	await process_frame
	route = _start_at_den().get_node("Islet").course
	_state = route.player_state
	snapshot = preload("res://scripts/slime_forms/survival_snapshot.gd").new(route)
	snapshot.restore(saved)
	_check("restore", _state.learned_forms == ["stone", "rock", "fire", "water"]
			and _state.water_learned and _state.form_quote("fire").cost == 5)
	_case_done(0 if _passed else 1)
