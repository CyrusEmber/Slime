extends Node

## Gameplay-only controls around the shared soft-body and jump editors.
const FORMS := {"water": "Water", "stone": "Armor", "rock": "Rock", "resonance": "Resonance"}

var _menu: CanvasLayer
var _player: Node3D
var _course: Node3D
var _island: Node3D
var _forms := HBoxContainer.new()
var _tools := HBoxContainer.new()
var _restart: Button
var _water_title := Label.new()
var _slider := HSlider.new()


func setup(menu: CanvasLayer, player: Node3D) -> void:
	_menu = menu
	_player = player
	_course = player.get_parent()
	_island = _course.get_parent()
	var page := menu.get_node("Overlay/Center") as CenterContainer
	page.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	page.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	page.grow_vertical = Control.GROW_DIRECTION_END
	page.offset_left = -20
	page.offset_bottom = 20
	page.offset_right = -20
	page.offset_top = 20
	var content := page.get_node("Panel/Content") as VBoxContainer
	content.get_node("Header/Title").text = "Slime GM"
	content.get_node("Header/TestPreset").hide()
	content.get_node("Header/Defaults").text = "Defaults"
	menu.get_node("%ShowPhysics").text = "Slime GM"
	menu.get_node("Overlay").visibility_changed.connect(_sync_help)
	_insert(content, _forms, 1)
	for id: String in FORMS:
		_button(_forms, id, FORMS[id], _select.bind(id))
	_insert(content, _tools, 2)
	_button(_tools, "Crawl", "Crawl", _course.toggle_crawl)
	_tools.get_node("Crawl").toggle_mode = true
	_button(_tools, "Weather", "Weather", _weather)
	_button(_tools, "Sea", "Sea", _toggle_sea)
	_button(_tools, "HUD", "HUD", _toggle_hud)
	_restart = _button(_tools, "Restart", "Restart", _confirm_restart)
	_insert(content, HSeparator.new(), 3)
	_water_title.add_theme_color_override("font_color", Color("8cd9ec"))
	_insert(content, _water_title, 4)
	var bar := HBoxContainer.new()
	_insert(content, bar, 5)
	_slider.name = "Pressure"
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.tooltip_text = menu.BODY_PARAMETERS.pressure_coefficient[5]
	bar.add_child(_slider)
	var field: SpinBox = menu._body_fields.pressure_coefficient
	field.share(_slider)
	_button(bar, "ResetPressure", "Reset", _reset_pressure).size_flags_horizontal = Control.SIZE_SHRINK_END
	for property in menu._body_fields:
		menu._body_fields[property].value_changed.connect(_preview.bind(property))
	player.switch_blocked.connect(_blocked)
	get_viewport().size_changed.connect(_fit)
	_fit()


func _sync_help() -> void:
	if is_instance_valid(_course.colony) and is_instance_valid(_course.colony.hud):
		_course.colony.hud.get_node("TopLeft/Controls").visible = not _menu.get_node("Overlay").visible


func _fit() -> void:
	var size := get_viewport().get_visible_rect().size
	var overlay := _menu.get_node("Overlay") as Control
	overlay.pivot_offset = Vector2(size.x, 0)
	overlay.scale = Vector2.ONE * clampf(minf(size.y / 850.0, size.x / 1380.0), 0.6, 2.0)
	var panel := overlay.get_node_or_null("SeaPanel") as Control
	if panel:
		panel.position.x = size.x - 1320


func _insert(content: VBoxContainer, control: Control, index: int) -> void:
	content.add_child(control)
	content.move_child(control, index)


func _button(row: Control, id: String, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = id
	button.text = title
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	row.add_child(button)
	return button


func refresh() -> void:
	var water: bool = _player.form_id == "water"
	for id: String in FORMS:
		var button := _forms.get_node(id) as Button
		button.disabled = not _player.profiles.has(id) or id == _player.form_id
		button.text = ("● " if id == _player.form_id else "") + FORMS[id]
		button.tooltip_text = "" if _player.profiles.has(id) else "Unlock this form at the den."
	_tools.get_node("Crawl").set_pressed_no_signal(_course.anchor_crawl)
	_tools.get_node("Crawl").disabled = not water
	_restart.text = "Restart"
	_water_title.text = "Water  /  Pressure    ·    Live" if water else "Select Water to tune physics"
	_slider.get_parent().visible = water
	_menu._fields.visible = water
	_menu._engine.get_parent().visible = water
	_menu._apply_button.visible = water
	_menu.get_node("%ShowJump").visible = water
	_menu.get_node("%Defaults").visible = water
	_menu._status.hide()


func _select(id: String) -> void:
	if _player.profiles.has(id):
		_player.pending_form = id


func _blocked(_id: String) -> void:
	_menu._status.text = "Not enough space to change form."
	_menu._status.show()


func _toggle_sea() -> void:
	var overlay := _menu.get_node("Overlay")
	var panel := overlay.get_node_or_null("SeaPanel")
	if panel == null:
		var sea = _island.get_node_or_null("Water/Sea")
		if not sea or (not sea.profile and not (sea.crest_preview and sea.crest_preview.ready)):
			_menu._status.text = "Sea controls require an active FFT simulation."
			_menu._status.show()
			return
		var editor: Control
		if sea.crest_preview:
			editor = preload("res://scripts/crest_panel.gd").new()
			editor.setup_crest(sea.crest_preview)
		else:
			editor = preload("res://scripts/sea_panel.gd").new()
			editor.setup(sea.profile, sea.get_parent().material_override)
		editor.name = "SeaPanel"
		overlay.add_child(editor)
		editor.position.x = overlay.pivot_offset.x - 1320
	else:
		panel.visible = not panel.visible


func _weather() -> void:
	_island.set_weather("rainy" if _island.weather_preset == "sunset" else "sunset")


func _toggle_hud() -> void:
	var hud: CanvasLayer = _course.colony.hud
	hud.visible = not hud.visible


func _confirm_restart() -> void:
	if _restart.text == "Restart":
		_restart.text = "Confirm?"
	else:
		_menu._close()
		_island._restart()


func _reset_pressure() -> void:
	_slider.value = _menu._body_defaults.pressure_coefficient


func _preview(value: float, property: String) -> void:
	if _player.form_id != "water":
		return
	_menu._status.hide()
	if property == "pressure_coefficient":
		_player.profiles.water.body.pressure = value
		_menu._slime.set_configured_pressure(value)
	elif property == "damping_coefficient":
		_player.profiles.water.body.damping = value
		_menu._slime.damping_coefficient = value
	_menu._update_apply_button(_menu._engine.selected)
