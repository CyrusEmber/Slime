extends CanvasLayer

const Slot := preload("res://scripts/slime_forms/inventory_slot.gd")
const TEXT := Color("eef8fa")
const PANEL := Color("172f39f5")
const ACCENT := Color("78bfeb")

var _player: Node3D
var _resources: Node3D
var _energy: ProgressBar
var _energy_value: Label
var _menu := CenterContainer.new()
var _grid := GridContainer.new()
var _slots: Array[Slot] = []
var _game_hud: CanvasLayer
var _hud_was_visible := false
var _markers: Array[Label3D] = []
var _energy_card: PanelContainer
var _previous_mouse_mode: Input.MouseMode


func setup(player: Node3D, resources: Node3D, game_hud: CanvasLayer) -> void:
	_player = player
	_resources = resources
	_game_hud = game_hud


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_energy()
	_build_inventory()
	_player.form_changed.connect(_update_energy)
	_resources.inventory_changed.connect(_update_inventory)
	_resources.capacity_changed.connect(_refresh_energy)
	_update_energy(_player.form_id, _player.body)
	_update_inventory(_resources.inventory_summary())


func _input(event: InputEvent) -> void:
	if get_tree().paused and not _menu.visible:
		return
	if event.is_action_pressed("inventory_toggle") or (
			_menu.visible and event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_set_inventory_open(not _menu.visible)


func _set_inventory_open(open: bool) -> void:
	var gm := get_node_or_null("../SlimePhysics")
	if open and gm != null and gm.get_node("Overlay").visible:
		gm._close()
	_menu.visible = open
	_energy_card.visible = not open
	get_tree().paused = open
	if open:
		_hud_was_visible = _game_hud != null and _game_hud.visible
		if _hud_was_visible:
			_game_hud.hide()
		for marker: Label3D in get_parent().find_children("*", "Label3D", true, false):
			if marker.is_visible_in_tree():
				_markers.append(marker)
				marker.hide()
		_previous_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		if _hud_was_visible:
			_game_hud.show()
		for marker in _markers:
			if is_instance_valid(marker):
				marker.show()
		_markers.clear()
		Input.mouse_mode = _previous_mouse_mode


func _update_energy(_form: String, _body: Node3D) -> void:
	_refresh_energy()


func _refresh_energy() -> void:
	_energy.max_value = roundi(float(_resources.settings.maximum_volume) * 100.0)
	_energy.value = roundi(_player.volume_ratio * 100.0)
	_energy_value.text = "%d / %d" % [int(_energy.value), int(_energy.max_value)]


func _update_inventory(summary: Dictionary) -> void:
	for i in _slots.size():
		var kind: String = summary.kinds[i] if i < summary.used else ""
		_slots[i].set_item(kind, _resources.settings.types.get(kind, {}))


func _build_energy() -> void:
	var card := _panel()
	_energy_card = card
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	card.offset_left = 20
	card.offset_right = 254
	card.offset_top = -88
	card.offset_bottom = -20
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	card.add_child(content)
	var heading := HBoxContainer.new()
	content.add_child(heading)
	var title := _label("Energy" if _resources.food_override.is_empty() else "Volume", 16)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_energy_value = _label("", 16)
	_energy_value.name = "EnergyValue"
	heading.add_child(_energy_value)
	_energy = ProgressBar.new()
	_energy.name = "EnergyBar"
	_energy.show_percentage = false
	_energy.custom_minimum_size.y = 10
	_energy.add_theme_stylebox_override("background", _style(Color("294754"), 5, 0))
	_energy.add_theme_stylebox_override("fill", _style(ACCENT, 5, 0))
	content.add_child(_energy)


func _build_inventory() -> void:
	_menu.name = "InventoryMenu"
	_menu.hide()
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid.name = "Grid"
	_grid.columns = 3
	_menu.add_child(_grid)
	for i in 9:
		var slot := Slot.new()
		slot.is_core = i == 4
		if not slot.is_core:
			_slots.append(slot)
		_grid.add_child(slot)
	get_viewport().size_changed.connect(_size_grid)
	_size_grid()


func _size_grid() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var side := roundf(minf(viewport.x, viewport.y) * 0.12)
	var gap := roundi(side * 0.055)
	_grid.add_theme_constant_override("h_separation", gap)
	_grid.add_theme_constant_override("v_separation", gap)
	for slot: Control in _grid.get_children():
		slot.custom_minimum_size = Vector2.ONE * side


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := _style(PANEL, 12, 14)
	style.set_border_width_all(1)
	style.border_color = Color("4c707d")
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _style(color: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		style.set_content_margin(side, padding)
	return style


func _label(value: String, font_size: int, color := TEXT) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
