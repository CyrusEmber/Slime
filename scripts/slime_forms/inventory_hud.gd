extends CanvasLayer

const Slot := preload("res://scripts/slime_forms/inventory_slot.gd")
const Sounds := preload("res://data/GameAudio.tres")
const TEXT := Color("eef8fa")
const PANEL := Color("172f39f5")
const ACCENT := Color("78bfeb")

var _player: Node3D
var _resources: Node3D
var _energy: ProgressBar
var _energy_value: Label
var _menu := HBoxContainer.new()
var _grid := GridContainer.new()
var _slots: Array[Slot] = []
var _space_grid: GridContainer
var _space_slots: Array[Slot] = []
var _game_hud: CanvasLayer
var _hud_was_visible := false
var _markers: Array[Label3D] = []
var _energy_card: PanelContainer
var _previous_mouse_mode: Input.MouseMode
# Empty until the first manual move. Instance IDs distinguish identical pickups.
var _layout: Array[int] = []
var _details: PanelContainer
var _category: Label
var _title: Label
var _description: Label
var _stats: Label
var _uses: Label
var _core_panel: PanelContainer
var _water_info: Label
var _confirm: Button
var _quote: Dictionary = {}


func _build_core(core: Slot) -> void:
	core.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	core.tooltip_text = "Life core   ·   Inspect water"
	core.gui_input.connect(_inspect_core)
	_core_panel = _panel()
	_core_panel.name = "WaterPreview"
	add_child(_core_panel)
	_core_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_core_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_core_panel.offset_top = 12
	_core_panel.hide()
	var content := VBoxContainer.new()
	_core_panel.add_child(content)
	_water_info = _label("", 16)
	content.add_child(_water_info)
	var buttons := HBoxContainer.new()
	content.add_child(buttons)
	_confirm = Button.new()
	_confirm.pressed.connect(_confirm_water)
	buttons.add_child(_confirm)
	var later := Button.new()
	later.text = "Later"
	later.pressed.connect(_set_inventory_open.bind(false))
	buttons.add_child(later)


func _inspect_core(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		Sounds.play_ui(self, "ui_select")
		_quote = _player.water_preview()
		_core_panel.show()
		_refresh_core()
		_core_panel.reset_size()


func _process(_delta: float) -> void:
	if _core_panel and _core_panel.visible and not _quote.is_empty():
		_refresh_core()


func _refresh_core() -> void:
	var missing: String = _player.water_requirement(_quote, true)
	_water_info.text = tr("Life core   ·   Gel %.1f s   ·   Sunberry %d\n%s\n%s") % [
			_player.gel_time_left, _resources.inventory_summary().counts.get("berry", 0),
			_player.water_cost_text(), tr(missing) if not missing.is_empty() else ""]
	_confirm.text = "Rebuild Water" if _player.water_learned else "Assimilate Water"
	_confirm.disabled = not missing.is_empty()


func _confirm_water() -> void:
	if not _core_panel.visible or _confirm.disabled:
		return
	if _player.queue_water(_quote, true):
		Sounds.play_ui(self, "ui_accept")
		_set_inventory_open(false, false)
	else:
		Sounds.play_ui(self, "ui_deny")
		_confirm.disabled = true
		_water_info.text = "Inventory changed. Inspect the core again."


func setup(player: Node3D, resources: Node3D, game_hud: CanvasLayer) -> void:
	_player = player
	_resources = resources
	_game_hud = game_hud


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_energy()
	_build_inventory()
	var anchor := Control.new()
	add_child(anchor)
	anchor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.hide()
	_menu.visibility_changed.connect(func(): anchor.visible = _menu.visible)
	get_node("/root/Language").add_switch(anchor)
	_player.form_changed.connect(_update_form)
	_resources.inventory_changed.connect(_update_inventory)
	_resources.capacity_changed.connect(_refresh_energy)
	_update_form(_player.form_id, _player.body)


func _input(event: InputEvent) -> void:
	if get_tree().paused and not _menu.visible:
		return
	if event.is_action_pressed("inventory_toggle") or (
			_menu.visible and event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_set_inventory_open(not _menu.visible)


func close_game_menu() -> void:
	_set_inventory_open(false, false)


func _set_inventory_open(open: bool, audible := true) -> void:
	if audible and open != _menu.visible:
		Sounds.play_ui(self, "pack_open" if open else "pack_close")
	if not open:
		if get_viewport().gui_is_dragging():
			get_viewport().gui_cancel_drag()
		_details.hide()
		if _core_panel:
			_core_panel.hide()
			_quote = {}
	if open:
		get_tree().call_group(&"open_game_menu", "close_game_menu")
		add_to_group(&"open_game_menu")
	else:
		remove_from_group(&"open_game_menu")
	_menu.visible = open
	_energy_card.visible = not open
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


func _update_form(form: String, _body: Node3D) -> void:
	for slot in _slots:
		slot.background = _player.profiles[form].inventory_color
	_update_inventory(_resources.inventory_summary())
	_refresh_energy()


func _refresh_energy() -> void:
	_energy.max_value = roundi(float(_resources.settings.maximum_volume) * 100.0)
	_energy.value = roundi(_player.volume_ratio * 100.0)
	_energy_value.text = "%d / %d" % [int(_energy.value), int(_energy.max_value)]


func _update_inventory(summary: Dictionary) -> void:
	if summary.used == 0:
		_layout.clear()
	if not _layout.is_empty():
		for i in _layout.size():
			if _layout[i] not in summary.ids:
				_layout[i] = 0
		for id in summary.ids:
			if id not in _layout:
				_layout[_layout.find(0)] = id
		# Only move overflow items when a smaller form leaves holes in the active grid.
		for i in range(summary.slots, _layout.size()):
			var free := _layout.find(0)
			if free < 0 or free >= summary.slots:
				break
			if _layout[i] != 0:
				_layout[free] = _layout[i]
				_layout[i] = 0
	for i in _slots.size():
		var index: int = i if _layout.is_empty() else summary.ids.find(_layout[i])
		var kind: String = summary.kinds[index] if index >= 0 and index < summary.used else ""
		_slots[i].set_item(kind, _resources.settings.types.get(kind, {}))
		_slots[i].set_locked(i >= summary.slots and kind.is_empty())
	for i in _space_slots.size():
		var item: Node = _resources.space_bag[i]
		var kind: String = item.kind if item else ""
		_space_slots[i].set_item(kind, _resources.settings.types.get(kind, {}))
	if _menu.visible:
		_refresh_details()


func _move_item(source: Slot, target: Slot) -> void:
	var cue := "pack_move" if target.kind.is_empty() else "pack_swap"
	if source in _space_slots and target in _space_slots:
		_resources.reorder_space_bag(_space_slots.find(source), _space_slots.find(target))
		Sounds.play_ui(self, cue)
		return
	var summary: Dictionary = _resources.inventory_summary()
	var layout: Array[int] = _layout.duplicate()
	if layout.is_empty():
		layout.assign(summary.ids)
		layout.resize(_slots.size())
	var from := _slots.find(source)
	var to := _slots.find(target)
	if from < 0 or to < 0:
		var player_index := maxi(from, to)
		var space_index := _space_slots.find(source if from < 0 else target)
		var incoming: Node = _resources.space_bag[space_index]
		var outgoing := layout[player_index]
		layout[player_index] = incoming.get_instance_id() if incoming else 0
		# The load signal refreshes both grids synchronously.
		var previous := _layout
		_layout = layout
		if not _resources.exchange_space_item(outgoing, space_index):
			_layout = previous
			Sounds.play_ui(self, "ui_deny")
		else:
			Sounds.play_ui(self, "pack_space")
		return
	_layout = layout
	var held := layout[from]
	layout[from] = layout[to]
	layout[to] = held
	_update_inventory(summary)
	Sounds.play_ui(self, cue)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_details.call_deferred()
	elif what == NOTIFICATION_DRAG_BEGIN:
		_details.hide()
	elif what == NOTIFICATION_DRAG_END:
		_refresh_details.call_deferred()


func _refresh_details() -> void:
	var hovered := get_viewport().gui_get_hovered_control()
	if _menu.visible and hovered is Slot and (hovered in _slots or hovered in _space_slots):
		_show_details(hovered)
	else:
		_details.hide()


func _show_details(slot: Slot) -> void:
	if slot.kind.is_empty() or get_viewport().gui_is_dragging():
		_details.hide()
		return
	var spec: Dictionary = _resources.settings.types[slot.kind]
	_category.text = spec.category.to_upper()
	_title.text = spec.label
	_description.text = tr(spec.description)
	if _resources.oil_reaction != null and slot.kind == _resources.oil_reaction.settings.item_id:
		_description.text += tr(" Primitive can eat one even at full volume.")
		if not _resources.oil_reaction.can_eat():
			_description.text += tr(" Wait for the current oil reaction to finish.")
	_stats.text = tr("Mass   %d g") % roundi(spec.mass_kg * 1000.0)
	if spec.nutrition > 0:
		_stats.text += tr("      Nutrition   %d") % spec.nutrition
	_uses.visible = not spec.get("uses", []).is_empty()
	var products := PackedStringArray()
	for product in spec.get("uses", []):
		products.append(tr(product))
	_uses.text = tr("Makes   %s") % ", ".join(products)
	_details.show()
	_place_details()


func _place_details() -> void:
	var screen := get_viewport().get_visible_rect().size
	var grid := _grid.get_global_rect()
	if _space_grid:
		grid = grid.merge(_space_grid.get_global_rect())
	var width := minf(300.0, screen.x - 24.0)
	_details.size = Vector2(width, _details.get_combined_minimum_size().y)
	var pos := Vector2(grid.end.x + 16.0, grid.get_center().y - _details.size.y * 0.5)
	if pos.x + width > screen.x - 10:
		pos = Vector2((screen.x - width) * 0.5, grid.end.y + 8.0)
	_details.position = pos.clamp(Vector2.ZERO, (screen - _details.size).max(Vector2.ZERO)).round()


func _build_details() -> void:
	_details = _panel()
	_details.name = "ItemDetails"
	_details.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	_details.hide()
	add_child(_details)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 7)
	_details.add_child(content)
	_category = _label("", 13, ACCENT)
	_title = _label("", 22)
	_description = _label("", 16, Color("d2e6eb"))
	_stats = _label("", 15)
	_uses = _label("", 15, Color("ffd58c"))
	for label in [_category, _title, _description, _stats, _uses]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(label)
	_details.minimum_size_changed.connect(_place_details)
	_grid.item_rect_changed.connect(_place_details)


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
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.hide()
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid.name = "Grid"
	_grid.columns = 3
	_grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_menu.add_child(_grid)
	_build_details()
	for i in 9:
		if i == 4:
			var core := Slot.new()
			core.is_core = true
			_grid.add_child(core)
			if not _player.evolution.is_empty():
				_build_core(core)
		else:
			_slots.append(_add_slot(_grid))
	if not _resources.space_bag.is_empty():
		_space_grid = GridContainer.new()
		_space_grid.name = "SpaceGrid"
		_space_grid.columns = 4
		_space_grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_menu.add_child(_space_grid)
		_space_grid.item_rect_changed.connect(_place_details)
		for i in _resources.space_bag.size():
			_space_slots.append(_add_slot(_space_grid, Color("cbd3e1c4")))
	get_viewport().size_changed.connect(_size_grid)
	_size_grid()


func _add_slot(grid: GridContainer, color := Color("365c73c4")) -> Slot:
	var slot := Slot.new()
	slot.background = color
	slot.drag_group = _menu
	slot.moved.connect(_move_item)
	slot.mouse_entered.connect(_show_details.bind(slot))
	slot.mouse_exited.connect(_details.hide)
	grid.add_child(slot)
	return slot


func _size_grid() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var side := roundf(minf(viewport.x, viewport.y) * 0.12)
	if _space_grid:
		side = minf(side, floorf(viewport.x / 11.0))
	var gap := roundi(side * 0.055)
	if _space_grid:
		# Balance the extra column on the right and leave the player visible between bags.
		_menu.offset_left = side + gap
		_menu.add_theme_constant_override("separation", roundi(side * 1.9))
	for grid: GridContainer in _menu.get_children():
		grid.add_theme_constant_override("h_separation", gap)
		grid.add_theme_constant_override("v_separation", gap)
		for slot: Control in grid.get_children():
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
