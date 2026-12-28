extends CenterContainer

const UI := preload("res://scripts/ui/gm_theme.gd")
const Slot := preload("res://scripts/slime_forms/inventory_slot.gd")
const GROUPS := ["All items", "Food & drink", "Crops", "Materials", "Equipment", "Treasures"]
const FILTERS := ["All", "Discovered", "Undiscovered"]
const PAGE := Vector2(1020, 690)

var _bag: Node3D
var _groups := HBoxContainer.new()
var _filters := HBoxContainer.new()
var _grid := GridContainer.new()
var _scroll := ScrollContainer.new()
var _total := Label.new()
var _meter := ProgressBar.new()
var _detail := VBoxContainer.new()
var _empty := Label.new()
var _description: Label
var _title: Label
var _category := 0
var _status := 0
var _selected := ""
var _items: Array[String] = []
var _known := {}
var _tiles := {}


func _ready() -> void:
	name = "WorldGuide"
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.build(16)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = PAGE
	frame.add_theme_stylebox_override("panel", UI.frame(30, 24))
	add_child(frame)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 18)
	frame.add_child(page)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 18)
	page.add_child(header)
	var title := Label.new()
	title.text = "Slime World Guide"
	UI.title(title, 31)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_total.add_theme_color_override("font_color", UI.MINT)
	header.add_child(_total)
	_meter.custom_minimum_size = Vector2(148, 7)
	_meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_meter.show_percentage = false
	_meter.add_theme_stylebox_override("background", UI.box(UI.INK, 0, 0, 4))
	_meter.add_theme_stylebox_override("fill", UI.box(UI.MINT, 0, 0, 4))
	header.add_child(_meter)
	var close := Button.new()
	close.text = "{key.inventory_toggle}  /  {key.close_menu}"
	close.pressed.connect(func(): get_parent().close_game_menu())
	header.add_child(close)
	page.add_child(_groups)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 26)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var index := VBoxContainer.new()
	index.custom_minimum_size.x = 512
	index.add_theme_constant_override("separation", 14)
	body.add_child(index)
	index.add_child(_filters)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	index.add_child(_scroll)
	_grid.columns = 5
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	_scroll.add_child(_grid)
	_empty.text = "No matching entries"
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	index.add_child(_empty)
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UI.box(UI.INK, 24, 18, 12, UI.LINE))
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(paper)
	_detail.add_theme_constant_override("separation", 12)
	paper.add_child(_detail)
	resized.connect(_fit)
	_fit()


func _fit() -> void:
	pivot_offset = size * 0.5
	var zoom := minf(size.x / 1500.0, size.y / 930.0)
	scale = Vector2.ONE * minf(2.5, zoom)


func open(bag: Node3D) -> void:
	_bag = bag
	_items.assign(bag.settings.types.keys())
	_items.sort()
	_known.clear()
	_selected = ""
	for key: String in bag.visited:
		if key.begins_with("item/") and bag.settings.types.has(key.trim_prefix("item/")):
			_selected = key.trim_prefix("item/")
			_known[_selected] = true
	_category = 0
	_status = 0
	show()
	_rebuild()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready() and _bag and get_parent()._veil.visible:
		_rebuild()


func _group(kind: String) -> int:
	match _bag.settings.types[kind].category:
		"Fruit", "Food", "Liquid":
			return 1
		"Seed", "Grain", "Ingredient":
			return 2
		"Tool", "Container":
			return 4
		"Treasure":
			return 5
		_:
			return 3


func _clear(host: Control) -> void:
	for child in host.get_children():
		host.remove_child(child)
		child.queue_free()


func _tab(host: HBoxContainer, caption: String, active: bool, action: Callable) -> void:
	var button := Button.new()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 44 if host == _groups else 36
	button.add_theme_stylebox_override("normal", UI.box(
			Color("334457") if active else UI.INK, 8, 4, 7, UI.RIM if active else Color.TRANSPARENT))
	button.add_theme_color_override("font_color", UI.GOLD if active else UI.MUTED)
	button.pressed.connect(action)
	host.add_child(button)


func _filter(group: int, status: int) -> void:
	_category = group
	_status = status
	_scroll.scroll_vertical = 0
	_rebuild()


func _rebuild() -> void:
	_clear(_groups)
	_clear(_filters)
	_clear(_grid)
	_tiles.clear()
	_total.text = tr("Discovered   %d / %d") % [_known.size(), _items.size()]
	_meter.max_value = _items.size()
	_meter.value = _known.size()
	var choices: Array[String] = []
	var found := 0
	for group in GROUPS.size():
		var members := _items.filter(func(id): return group == 0 or _group(id) == group)
		if members.is_empty():
			continue
		var count := members.filter(func(id): return _known.has(id)).size()
		if group == _category:
			choices.assign(members)
			found = count
		_tab(_groups, "%s   %d/%d" % [tr(GROUPS[group]), count, members.size()],
				group == _category, _filter.bind(group, _status))
	var counts := [choices.size(), found, choices.size() - found]
	for status in FILTERS.size():
		_tab(_filters, "%s   %d" % [tr(FILTERS[status]), counts[status]],
				status == _status, _filter.bind(_category, status))
	for kind in choices:
		var known := _known.has(kind)
		if _status != 0 and known != (_status == 1):
			continue
		_add_tile(kind, known)
	_empty.visible = _tiles.is_empty()
	_scroll.visible = not _empty.visible
	if not _tiles.has(_selected):
		_selected = ""
		for kind: String in _tiles:
			if _selected.is_empty() or _known.has(kind):
				_selected = kind
			if _known.has(kind):
				break
	_select(_selected)


func _icon(parent: Control, kind: String, side: float) -> void:
	var icon := Slot.new()
	icon.icon_only = true
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	icon.set_anchors_preset(Control.PRESET_CENTER)
	icon.size = Vector2.ONE * side
	icon.position = (parent.size - icon.size) * 0.5
	icon.set_item(kind, _bag.settings.types[kind])


func _add_tile(kind: String, known: bool) -> void:
	var tile := Button.new()
	tile.custom_minimum_size = Vector2(91, 82)
	tile.size = tile.custom_minimum_size
	tile.toggle_mode = true
	tile.add_theme_stylebox_override("normal", UI.box(UI.TILE if known else UI.INK, 0, 0, 8, UI.LINE))
	for state in ["pressed", "hover_pressed"]:
		tile.add_theme_stylebox_override(state, UI.box(Color("37475a"), 0, 0, 8, UI.GOLD))
	tile.pressed.connect(_select.bind(kind))
	_grid.add_child(tile)
	_tiles[kind] = tile
	if known:
		_icon(tile, kind, 76)
		tile.tooltip_text = _bag.item_label(kind)
	else:
		tile.text = "?"
		tile.add_theme_font_size_override("font_size", 27)
		tile.add_theme_color_override("font_color", Color("71859e"))
		tile.tooltip_text = "Undiscovered"
	var number := Label.new()
	number.text = "%02d" % (_items.find(kind) + 1)
	number.position = Vector2(7, 3)
	number.add_theme_color_override("font_color", UI.MINT if known else Color("75869a"))
	number.add_theme_font_size_override("font_size", 12)
	number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(number)


func _select(kind: String) -> void:
	_selected = kind
	for id in _tiles:
		_tiles[id].set_pressed_no_signal(id == kind)
	_clear(_detail)
	if kind.is_empty():
		return
	var known := _known.has(kind)
	var spec: Dictionary = _bag.settings.types[kind]
	var caption := Label.new()
	caption.text = "%02d    /    %s" % [_items.find(kind) + 1,
			tr(spec.category.to_upper()) if known else tr("Undiscovered")]
	caption.add_theme_color_override("font_color", UI.MINT if known else UI.MUTED)
	_detail.add_child(caption)
	var display := Control.new()
	display.custom_minimum_size.y = 195
	display.draw.connect(_medallion.bind(display))
	_detail.add_child(display)
	if known:
		_icon(display, kind, 175)
	else:
		var question := Label.new()
		question.text = "?"
		question.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		question.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		question.add_theme_font_size_override("font_size", 60)
		display.add_child(question)
		question.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title = Label.new()
	_title.text = spec.label if known else "Undiscovered"
	_title.add_theme_font_size_override("font_size", 27)
	_title.add_theme_color_override("font_color", UI.GOLD)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(_title)
	_detail.add_child(HSeparator.new())
	_description = Label.new()
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description.add_theme_font_size_override("font_size", 18)
	_description.add_theme_color_override("font_color", UI.TEXT)
	_description.text = tr(spec.description) if known else tr("Pick up an item to add it here.")
	_detail.add_child(_description)
	if known and not spec.get("uses", []).is_empty():
		var products := PackedStringArray()
		for product in spec.uses:
			products.append(tr(product))
		var uses := Label.new()
		uses.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		uses.text = tr("Makes   %s") % ", ".join(products)
		uses.add_theme_color_override("font_color", UI.MINT)
		_detail.add_child(uses)


func _medallion(display: Control) -> void:
	var center := display.size * 0.5
	for i in 24:
		display.draw_circle(center, 88 - i * 3, Color("acd5f306"))
	display.draw_arc(center, 78, 0, TAU, 96, UI.LINE, 1.0, true)
	for i in 4:
		var angle := i * PI / 2.0
		display.draw_arc(center, 90, angle + 0.09, angle + PI / 2.0 - 0.09, 32, UI.RIM, 1.0, true)
		var point := center + Vector2.from_angle(angle) * 90
		var diamond := PackedVector2Array()
		for axis in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
			diamond.append(point + axis * 4)
		display.draw_colored_polygon(diamond, UI.GOLD)
