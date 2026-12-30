extends CanvasLayer

const Slot := preload("res://scripts/slime_forms/inventory_slot.gd")
const Sounds := preload("res://data/GameAudio.tres")
const UI := preload("res://scripts/ui/gm_theme.gd")
const TEXT := UI.TEXT
const ACCENT := UI.GOLD
const VOLUME_COLORS := {
	"primitive": Color("edf3f5"),
	"water": Color("51baff"),
	"ice": Color("a4edff"),
	"fire": Color("ff8045"),
	"stone": Color("daa875"),
	"rock": Color("b9b6b3"),
	"resonance": ACCENT,
}

var _player: Node3D
var _resources: Node3D
var _energy: ProgressBar
var _energy_fill := UI.box(ACCENT)
var _menu := HBoxContainer.new()
var _guide := preload("res://scripts/slime_forms/world_guide.gd").new()
var _grid := GridContainer.new()
var _bag_title := Label.new()
var _summary: Label
var _summary_text: Callable
var _space_title := Label.new()
var _veil := ColorRect.new()
var _tabs := HBoxContainer.new()
var _guide_loaded := false
var _slots: Array[Slot] = []
var _space_grid: GridContainer
var _space_slots: Array[Slot] = []
var _game_hud: CanvasLayer
var _hud_was_visible := false
var _markers: Array[Label3D] = []
var _previous_mouse_mode: Input.MouseMode
# Empty until the first manual move. Instance IDs distinguish identical pickups.
var _layout: Array[int] = []
var _details: PanelContainer
var _category: Label
var _title: Label
var _description: Label
var _stats: Label
var _uses: Label


func setup(player: Node3D, resources: Node3D, game_hud: CanvasLayer) -> void:
	_player = player
	_resources = resources
	_game_hud = game_hud


func _ready() -> void:
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	_build_energy()
	_build_inventory()
	add_child(_guide)
	var anchor := Control.new()
	anchor.theme = UI.build(16)
	add_child(anchor)
	_build_tabs(anchor)
	anchor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor.hide()
	_veil.visibility_changed.connect(func(): anchor.visible = _veil.visible)
	get_node("/root/Language").add_switch(anchor)
	_player.control_changed.connect(_refresh_energy)
	_player.form_changed.connect(_update_form)
	_resources.inventory_changed.connect(_update_inventory)
	_resources.capacity_changed.connect(_refresh_energy)
	_update_form(_player.form_id, _player.body)


func _build_tabs(anchor: Control) -> void:
	_tabs.name = "InventoryTabs"
	anchor.add_child(_tabs)
	_tabs.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_tabs.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_tabs.pivot_offset_ratio = Vector2(0.5, 0)
	for title in ["Backpack", "World guide"]:
		var button := Button.new()
		button.text = title
		button.custom_minimum_size = Vector2(138, 40)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_select_tab.bind(title == "World guide"))
		_tabs.add_child(button)
	_size_tabs()
	anchor.resized.connect(_size_tabs)


func _size_tabs() -> void:
	var zoom := minf(get_viewport().get_visible_rect().size.y / 900.0, 2.5)
	_tabs.scale = Vector2.ONE * zoom
	_tabs.position.y = roundf(16 * zoom)


func _select_tab(guide: bool) -> void:
	if get_viewport().gui_is_dragging():
		get_viewport().gui_cancel_drag()
	_details.hide()
	_menu.visible = _veil.visible and not guide
	_guide.visible = _veil.visible and guide
	if _guide.visible and not _guide_loaded:
		_guide.open(_resources)
		_guide_loaded = true
	for button: Button in _tabs.get_children():
		button.set_pressed_no_signal(button.get_index() == int(guide))
		button.add_theme_color_override("font_pressed_color", ACCENT)
	for title in [_bag_title, _space_title, _summary]:
		if title:
			title.visible = _menu.visible and (title != _space_title or _space_grid != null)
	set_process(_menu.visible and _summary_text.is_valid())


func bind_summary(source: Callable) -> void:
	_summary_text = source
	_summary = Label.new()
	_summary.name = "HomeSummary"
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_summary.add_theme_color_override("font_color", UI.TEXT)
	_veil.add_child(_summary)
	_summary.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_summary.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_size_grid()


func _process(_delta: float) -> void:
	var text: String = _summary_text.call()
	if text != _summary.text:
		_summary.text = text
		_summary.reset_size()


func _input(event: InputEvent) -> void:
	if not _player.accepts_actions() or (get_tree().paused and not _veil.visible):
		return
	if event.is_action_pressed("inventory_toggle") or (
			_veil.visible and event.is_action_pressed("close_menu")):
		get_viewport().set_input_as_handled()
		_set_inventory_open(not _veil.visible)


func close_game_menu() -> void:
	_set_inventory_open(false, false)


func _set_inventory_open(open: bool, audible := true) -> void:
	if audible and open != _veil.visible:
		Sounds.play_ui(self, "pack_open" if open else "pack_close")
	if open:
		get_tree().call_group(&"open_game_menu", "close_game_menu")
		add_to_group(&"open_game_menu")
		add_to_group(&"audio_focus_menu")
	else:
		remove_from_group(&"open_game_menu")
		remove_from_group(&"audio_focus_menu")
	_veil.visible = open
	_guide_loaded = false
	_select_tab(false)
	_energy.visible = not open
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
	_energy_fill.bg_color = VOLUME_COLORS.get(form, ACCENT)
	for slot in _slots:
		slot.background = _player.profiles[form].inventory_color
	_update_inventory(_resources.inventory_summary())
	_refresh_energy()


func _refresh_energy() -> void:
	var controlled: Node3D = _player.controlled_resident
	var maximum := float(_resources.settings.maximum_volume)
	_energy.max_value = roundi((maxf(maximum, controlled.volume) if controlled else maximum) * 100.0)
	_energy.value = roundi((controlled.volume if controlled else _player.volume_ratio) * 100.0)
	_energy_fill.bg_color = VOLUME_COLORS.get("primitive" if controlled else _player.form_id, ACCENT)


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
	var width := minf(310.0 * _zoom(), screen.x - 24.0)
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
	_description = _label("", 16, UI.MUTED)
	_stats = _label("", 15)
	_uses = _label("", 15, UI.GOLD)
	for label in [_category, _title, _description, _stats, _uses]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(label)
	_details.minimum_size_changed.connect(_place_details)
	_grid.item_rect_changed.connect(_place_details)


func _build_energy() -> void:
	_energy = ProgressBar.new()
	_energy.name = "EnergyBar"
	_energy.show_percentage = false
	_energy.add_theme_stylebox_override("fill", _energy_fill)
	_energy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_energy)
	_energy.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)


func _build_inventory() -> void:
	_veil.color = Color("05112580")
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.hide()
	add_child(_veil)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bag_title.text = "Carried items"
	_space_title.text = "Space bag"
	for title in [_bag_title, _space_title]:
		_veil.add_child(title)
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title.add_theme_color_override("font_outline_color", UI.INK)
		title.add_theme_constant_override("outline_size", 4)
	_menu.name = "InventoryMenu"
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.hide()
	add_child(_menu)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_grid.name = "Grid"
	_grid.columns = 3
	_grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_grid.item_rect_changed.connect(_fit_titles)
	_menu.add_child(_grid)
	_build_details()
	for i in 9:
		if i == 4:
			var core := Slot.new()
			core.is_core = true
			_grid.add_child(core)
			if not _player.evolution.is_empty():
				core.tooltip_text = "Change forms at the home station"
		else:
			_slots.append(_add_slot(_grid))
	if not _resources.space_bag.is_empty():
		_space_grid = GridContainer.new()
		_space_grid.name = "SpaceGrid"
		_space_grid.columns = 4
		_space_grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_menu.add_child(_space_grid)
		_space_grid.item_rect_changed.connect(_place_details)
		_space_grid.item_rect_changed.connect(_fit_titles)
		for i in _resources.space_bag.size():
			_space_slots.append(_add_slot(_space_grid, Color("7391b29a")))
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


func _zoom() -> float:
	var screen := get_viewport().get_visible_rect().size
	return clampf(minf(screen.x / 1920.0, screen.y / 1080.0), 1.0, 1.8)


func _fit_titles() -> void:
	_space_title.visible = _space_grid != null and not _guide.visible
	for title in [_bag_title, _space_title]:
		var grid := _grid if title == _bag_title else _space_grid
		if grid:
			title.position = grid.global_position - Vector2(0, roundf(52 * _zoom()))


func _size_grid() -> void:
	var zoom := _zoom()
	if _summary:
		_summary.position.y = 64 * _tabs.scale.y
		_summary.add_theme_font_size_override("font_size", roundi(16 * zoom))
		_summary.add_theme_stylebox_override("normal", UI.frame(roundi(20 * zoom), roundi(9 * zoom), true))
		_summary.reset_size()
	for title in [_bag_title, _space_title]:
		UI.title(title, roundi(24 * zoom))
	_fit_titles()
	var margin := roundf(24 * zoom)
	var radius := roundi(3 * zoom)
	_energy.offset_left = margin
	_energy.offset_right = margin + roundf(218 * zoom)
	_energy.offset_top = -margin - 2 * radius
	_energy.offset_bottom = -margin
	var track := UI.box(Color(UI.INK, 0.65), 0, 0, radius)
	track.shadow_color = Color(UI.INK, 0.35)
	track.shadow_size = roundi(2 * zoom)
	_energy.add_theme_stylebox_override("background", track)
	_energy_fill.set_corner_radius_all(radius)
	_details.add_theme_stylebox_override("panel", UI.frame(roundi(16 * zoom), roundi(10 * zoom), true))
	for label in _details.find_children("*", "Label", true, false):
		label.add_theme_font_size_override("font_size", roundi(label.get_meta("base_px") * zoom))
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
	panel.add_theme_stylebox_override("panel", UI.frame(16, 10, true))
	return panel


func _label(value: String, font_size: int, color := TEXT) -> Label:
	var label := Label.new()
	label.set_meta("base_px", font_size)
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
