extends CanvasLayer

const TEXT := Color("eef8fa")
const MUTED := Color("a5c4cd")
const PANEL := Color("172f39f5")
const ACCENT := Color("78bfeb")

var _player: Node3D
var _resources: Node3D
var _energy: ProgressBar
var _energy_value: Label
var _menu: ColorRect
var _slots: Label
var _empty: Label
var _rows: Dictionary = {}
var _item_counts: Dictionary = {}
var _previous_mouse_mode: Input.MouseMode


func setup(player: Node3D, resources: Node3D) -> void:
	_player = player
	_resources = resources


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
	if event.is_action_pressed("inventory_toggle") or (
			_menu.visible and event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_set_inventory_open(not _menu.visible)


func _set_inventory_open(open: bool) -> void:
	_menu.visible = open
	get_tree().paused = open
	if open:
		_previous_mouse_mode = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = _previous_mouse_mode


func _update_energy(_form: String, _body: Node3D) -> void:
	_refresh_energy()


func _refresh_energy() -> void:
	_energy.max_value = roundi(float(_resources.settings.maximum_volume) * 100.0)
	_energy.value = roundi(_player.volume_ratio * 100.0)
	_energy_value.text = "%d / %d" % [int(_energy.value), int(_energy.max_value)]


func _update_inventory(summary: Dictionary) -> void:
	for kind in _rows:
		var count: int = summary.counts.get(kind, 0)
		_rows[kind].visible = count > 0
		_item_counts[kind].text = str(count)
	var used: int = summary.used
	_slots.text = "%d / %d slots" % [used, summary.slots]
	_empty.visible = used == 0


func _build_energy() -> void:
	var card := _panel()
	add_child(card)
	card.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	card.offset_left = 20
	card.offset_right = 254
	card.offset_top = -111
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
	content.add_child(_label("Tab  Backpack", 13, MUTED))


func _build_inventory() -> void:
	_menu = ColorRect.new()
	_menu.name = "InventoryMenu"
	_menu.color = Color("07171db8")
	_menu.hide()
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_menu.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := _panel()
	card.custom_minimum_size.x = 350
	center.add_child(card)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	card.add_child(content)
	var heading := HBoxContainer.new()
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(heading)
	var title := _label("Backpack", 27)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	_slots = _label("", 15, MUTED)
	_slots.name = "Slots"
	heading.add_child(_slots)
	content.add_child(HSeparator.new())
	_empty = _label("Your backpack is empty", 16, MUTED)
	_empty.name = "Empty"
	content.add_child(_empty)
	for kind: String in _resources.settings.types:
		var row := HBoxContainer.new()
		row.name = kind.capitalize()
		row.add_theme_constant_override("separation", 10)
		content.add_child(row)
		_rows[kind] = row
		row.add_child(_label("●", 15, Color(_resources.settings.types[kind].color)))
		var item_name := _label(_resources.item_label(kind), 17)
		item_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(item_name)
		var count := _label("", 17)
		count.name = "Count"
		row.add_child(count)
		_item_counts[kind] = count
	var close := Button.new()
	close.text = "Tab  Close"
	close.focus_mode = Control.FOCUS_NONE
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(_set_inventory_open.bind(false))
	content.add_child(close)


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
