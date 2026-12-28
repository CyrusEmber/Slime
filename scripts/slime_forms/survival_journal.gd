extends CanvasLayer

const Slot := preload("res://scripts/slime_forms/survival_slot.gd")
const Snapshot := preload("res://scripts/slime_forms/survival_snapshot.gd")
const UI := preload("res://scripts/ui/gm_theme.gd")
const Sounds := preload("res://data/GameAudio.tres")
const LocalizedText := preload("res://scripts/ui/localized_text.gd")
const INTERVAL := 60.0
const STAGES := ["01    Settle in", "02    Raise a colony", "03    Bring technology home"]
const GOALS := [
	"Learn the water form",
	"Build a gel nest and a feeding bowl",
	"Build a storage sac and a mushroom bed",
	"Awaken the core and split at the nest",
	"Feed a young slime until it grows up",
	"Have your home slime bring a berry to the leaf",
	"Recover the resonance plans at the outpost",
	"Craft the resonance form at the den",
	"Bring a sealed pod’s fruit home",
]

var slot: Slot
var snapshot: Snapshot
var choosing := false
var handoff_ms := 0
var menu: Control
var played := 0.0
var _elapsed := 0.0
var _previous: Input.MouseMode
var _content := VBoxContainer.new()
var _message := Label.new()
var _actions := HBoxContainer.new()
var _total := Label.new()
var _stages := VBoxContainer.new()
var _shade := ColorRect.new()
var _marks: Array[Label] = []
var _waiting_water: Node
var _waiting_models: Node
var _wait_start := 0
var _world_drawn := false


func setup(folder: String, scheduler: CanvasLayer = null) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 110
	hide()
	snapshot = Snapshot.new(get_parent())
	_build()
	_shade.hide()
	choosing = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	if scheduler:
		menu = scheduler.menu
		menu.attach_course(self, folder)
		var selected: int = scheduler.index
		var data: Dictionary = {} if scheduler.creating else menu.records[selected]
		if not scheduler.creating and data.is_empty():
			menu.retry(true)
		elif not enter(menu.slots[selected], data):
			menu.retry(false)
		return
	menu = preload("res://scripts/slime_forms/start_menu.gd").new()
	add_child(menu)
	menu.setup(self, folder)


func enter(selected: Slot, data: Dictionary) -> bool:
	if not choosing or not menu or _waiting_water or _waiting_models:
		return false
	slot = selected
	if data.is_empty():
		if not save(true):
			return false
	else:
		snapshot.restore(data)
		played = data.get("played", 0.0)
	var water: Node = snapshot.course.get_parent().get_node_or_null("WaterLoad")
	var scheduler := snapshot.course.get_parent().get_node_or_null("WorldLoad")
	var at: Vector3 = snapshot.player.checkpoint if data.is_empty() else snapshot.course._vector(data.at)
	if scheduler:
		scheduler.track(snapshot.player, at)
		if not scheduler.entry_ready():
			_waiting_models = scheduler
	if water and water.needs_water(at):
		_waiting_water = water
		water.request_support(at, snapshot.player.body)
	if _waiting_water or _waiting_models:
		_wait_start = Time.get_ticks_msec()
		menu.busy()
		return true
	_prepare_game()
	return true


func _prepare_game() -> void:
	if DisplayServer.get_name() == "headless":
		_resume_game()
		return
	var island := snapshot.course.get_parent()
	var wet := false
	if island.water_load and island.water_load.support_frame >= 0:
		var sea := island.get_node("Water/Sea")
		sea.prepare_waterline()
		wet = sea.contacts.wet
	var rig: Node = island._weather_rig
	var sheltered: bool = rig.prepare_entry_view()
	if sheltered and not wet:
		var host := island.get_node_or_null("Water/Sea")
		if host and host.has_method(&"warm_air_view"):
			host.warm_air_view()
	await menu.draw_world_behind_loading(sheltered, wet)
	# Let the next paused physics batch absorb the GPU wait before handoff.
	_world_drawn = true


func _resume_game() -> void:
	choosing = false
	# Island cloud shadows use global shader uniforms. Rebind the playable sun
	# after the title rig has cleared its own cloud state on exit.
	var rig: Node = snapshot.course.get_parent()._weather_rig
	menu.tree_exited.connect(rig.resume_cloud_shadows, CONNECT_ONE_SHOT)
	menu.hide()
	menu.queue_free()
	menu = null
	hide()
	_shade.show()
	handoff_ms = Time.get_ticks_msec()
	get_tree().paused = false
	snapshot.course.camera._capture_mouse.call_deferred()


func _process(delta: float) -> void:
	if _world_drawn:
		_world_drawn = false
		# Finish this paused idle pass before enabling gameplay. Otherwise
		# only nodes after the journal consume the loading frame's delta.
		_resume_game.call_deferred()
		return
	if _waiting_water or _waiting_models:
		if _waiting_models and _waiting_models.entry_ready():
			_waiting_models = null
		if _waiting_water and _waiting_water.support_ready(_waiting_models == null):
			_waiting_water = null
		elif _waiting_water and not _waiting_water.support_renewals:
			menu.advance_water()
		if not _waiting_models and not _waiting_water:
			_prepare_game()
		elif Time.get_ticks_msec() - _wait_start > 30000:
			# Restore touched the in-memory world. Reopen a clean selector
			# without autosaving a partially restored slot.
			_waiting_water = null
			_waiting_models = null
			push_error("Timed out waiting for nearby models or water support at the saved position")
			if get_tree().reload_current_scene() != OK:
				get_tree().quit(1)
		return
	if choosing or get_tree().paused:
		return
	played += delta
	_elapsed += delta
	if _elapsed >= INTERVAL:
		_elapsed = 0.0
		if not save():
			snapshot.family._notify("Autosave failed. Open the journal with {key.journal_toggle} to retry.", 6.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and snapshot and not choosing:
		if not save():
			push_warning("Survival checkpoint failed on close")


func save(replace := false) -> bool:
	if choosing and not replace:
		return false
	var data := snapshot.capture()
	data.played = played
	var success := slot.write(data, replace)
	if success:
		_elapsed = 0.0
	return success


func _input(event: InputEvent) -> void:
	if choosing or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("journal_toggle") or (visible and event.is_action_pressed("close_menu")):
		get_viewport().set_input_as_handled()
		if visible:
			_close()
		elif not get_tree().paused:
			_open()


func _open() -> void:
	get_tree().call_group(&"open_game_menu", "close_game_menu")
	_previous = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = true
	show()
	_choices()
	Sounds.play_ui(self, "ui_open")


func _close() -> void:
	Sounds.play_ui(self, "ui_close")
	hide()
	get_tree().paused = false
	Input.mouse_mode = _previous


func _return_to_menu() -> void:
	var island := snapshot.course.get_parent()
	island.switch_pcg(island.pcg_plan, true)
	if island.restart_pending:
		_close()
	else:
		_failed()


func _manual() -> void:
	if save():
		Sounds.play_ui(self, "ui_accept")
		_message.text = "Saved"
		_message.add_theme_color_override("font_color", UI.MINT)
	else:
		_failed()


func _failed() -> void:
	Sounds.play_ui(self, "ui_deny")
	_message.text = "Save failed. Check available disk space and permissions."
	_message.add_theme_color_override("font_color", Color("ffbc89"))


static func progress(data: Dictionary) -> Array:
	var built: Array = data.installed.duplicate()
	for site in data.sites:
		built.append(site.id)
	return [
		data.water,
		"gel_nest" in built and (data.bowl or "bowl" in built or "nutrient_pool" in built),
		"storage_sac" in built and "mycelium_bed" in built,
		not data.children.is_empty(),
		data.children.any(func(child): return child.adult),
		data.gathered, data.plans, data.unlocked, data.delivered,
	]


func _choices() -> void:
	for child in _actions.get_children():
		_actions.remove_child(child)
		child.queue_free()
	var data := snapshot.capture()
	_stages.visible = not data.is_empty()
	_total.visible = _stages.visible
	_message.add_theme_color_override("font_color", UI.MUTED)
	if not data.is_empty():
		var goals := progress(data)
		LocalizedText.bind_text(_total, "%d / %d goals", [goals.count(true), goals.size()])
		for i in goals.size():
			_marks[i].text = "◆" if goals[i] else "◇"
			var stage: StyleBoxFlat = _stages.get_child(i / 3).get_theme_stylebox("panel")
			if i % 3 == 0:
				stage.border_color = UI.LINE
			if goals[i]:
				stage.border_color = UI.MINT
			_marks[i].add_theme_color_override("font_color", UI.MINT if goals[i] else UI.MUTED)
		_message.text = "All goals met. Keep exploring and growing your colony." if false not in goals \
				else "Autosaves every minute and on window close."
	_button("Save and return", _return_to_menu)
	_button("Resume", _close)
	_button("Save now", _manual, true)


func _button(title: String, action: Callable, primary := false) -> void:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.x = 112
	if primary:
		button.theme_type_variation = "Primary"
	button.pressed.connect(action)
	_actions.add_child(button)


func _label(parent: Control, title: String, px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _build() -> void:
	var shade := _shade
	shade.color = UI.SHADE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.theme = UI.build(18)
	panel.add_theme_stylebox_override("panel", UI.frame(30, 24))
	center.add_child(panel)
	var fit := func():
		panel.pivot_offset = panel.size * 0.5
		var viewport := get_viewport().get_visible_rect().size
		var available := (viewport - Vector2(32, 32)) / panel.size.max(Vector2.ONE)
		var zoom := clampf(viewport.y / 1080.0, 1.0, 1.8)
		panel.scale = Vector2.ONE * minf(zoom, minf(available.x, available.y))
	center.sort_children.connect(fit)
	panel.add_child(_content)
	_content.custom_minimum_size.x = 560
	_content.add_theme_constant_override("separation", 14)
	var header := HBoxContainer.new()
	_content.add_child(header)
	var heading := _label(header, "Survival journal", 29, UI.TEXT)
	UI.title(heading, 29)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_total)
	_total.add_theme_color_override("font_color", UI.GOLD)
	_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stages.add_theme_constant_override("separation", 10)
	_content.add_child(_stages)
	for i in STAGES.size():
		var card := PanelContainer.new()
		var stage := UI.box(UI.INK, 18, 12, 4, UI.LINE)
		stage.border_width_left = 3
		card.add_theme_stylebox_override("panel", stage)
		_stages.add_child(card)
		var rows := VBoxContainer.new()
		rows.add_theme_constant_override("separation", 3)
		card.add_child(rows)
		_label(rows, STAGES[i], 19, UI.GOLD)
		for j in 3:
			var row := HBoxContainer.new()
			rows.add_child(row)
			_marks.append(_label(row, "", 16, UI.MINT))
			_label(row, GOALS[i * 3 + j], 17, UI.TEXT)
	_content.add_child(_message)
	_message.add_theme_font_size_override("font_size", 16)
	var footer := HBoxContainer.new()
	_content.add_child(footer)
	get_node("/root/Language").add_switch(footer)
	footer.add_child(_actions)
	_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_actions.alignment = BoxContainer.ALIGNMENT_END
