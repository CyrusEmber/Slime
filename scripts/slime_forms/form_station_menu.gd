extends CanvasLayer

const Preview := preload("res://scripts/slime_forms/form_preview.gd")
const UI := preload("res://scripts/ui/gm_theme.gd")
const INK := UI.INK
const PAPER := UI.TEXT
const MINT := UI.MINT
const MUTED := UI.MUTED
const GOLD := UI.GOLD
const DESIGN := Vector2(1280, 720)

var selected := ""
var quote: Dictionary
var _player: Node3D
var _bag: Node3D
var _previous := Input.MOUSE_MODE_CAPTURED
var _tabs := {}
var _description: Label
var _material: Label
var _volume: Label
var _action: Label
var _leave: Label
var _view := Preview.new()
var _error := ""
var _error_time := 0.0
var editor := preload("res://scripts/slime_forms/face_editor.gd").new()
var _edit := Button.new()
var _forms := Control.new()


func setup(player: Node3D, bag: Node3D) -> void:
	_player = player
	_bag = bag
	_bag.inventory_changed.connect(_inventory_changed)
	_player.form_changed.connect(_body_changed)
	layer = 8
	hide()
	add_child(_forms)
	add_child(editor)
	editor.setup(player)
	var shade := ColorRect.new()
	shade.color = UI.SHADE
	shade.size = DESIGN * 4
	shade.position = -DESIGN * 1.5
	_forms.add_child(shade)
	var panel := Panel.new()
	panel.add_theme_stylebox_override("panel", UI.frame(0, 0))
	panel.position = Vector2(246, 140)
	panel.size = Vector2(788, 440)
	_forms.add_child(panel)
	var heading := _label(panel, Rect2(32, 15, 510, 46), 26, PAPER)
	heading.text = "Form station"
	UI.title(heading, 28)
	_edit.text = "Edit slime"
	_edit.theme = UI.build(18)
	_edit.position = Vector2(404, 15)
	_edit.size = Vector2(198, 44)
	_edit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_edit.pressed.connect(_edit_face)
	panel.add_child(_edit)
	_leave = _label(panel, Rect2(620, 15, 136, 44), 18, MUTED)
	_leave.text = "Leave"
	_hover(_leave, "")
	for id in ["primitive", "water", "stone", "rock", "fire", "resonance"]:
		var tab := _label(panel, Rect2(0, 74, 0, 52), 17, PAPER)
		tab.name = id
		_hover(tab, id)
		_tabs[id] = tab
	var well := Panel.new()
	well.position = Vector2(32, 138)
	well.size = Vector2(238, 202)
	well.add_theme_stylebox_override("panel", UI.box(INK, 0, 0, 6, UI.LINE))
	panel.add_child(well)
	_view.position = Vector2(33, 139)
	panel.add_child(_view)
	_description = _label(panel, Rect2(300, 147, 454, 68), 21, PAPER)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_material = _label(panel, Rect2(300, 223, 454, 40), 18, MUTED)
	_volume = _label(panel, Rect2(300, 268, 454, 44), 18, MINT)
	_action = _label(panel, Rect2(32, 354, 724, 56), 21, INK)
	_action.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	scale = Vector2.ONE * minf(size.x / DESIGN.x, size.y / DESIGN.y)
	offset = (size - DESIGN * scale) * 0.5
	editor.fit_camera()


func _label(parent: Control, bounds: Rect2, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = bounds.position
	label.size = bounds.size
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func _hover(label: Label, id: String) -> void:
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	label.mouse_entered.connect(_select.bind(id))


func _edit_face() -> void:
	if editor.open():
		_forms.hide()
		_view.clear()


func open() -> void:
	_edit.visible = _player.form_id == "primitive"
	_forms.show()
	_previous = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_to_group(&"open_game_menu")
	var count := 6 if _player.profiles.has("resonance") else 5
	var width := 732.0 / count
	var index := 0
	for id in _tabs:
		var tab: Label = _tabs[id]
		tab.visible = _player.profiles.has(id)
		if tab.visible:
			tab.position.x = 32 + index * width
			tab.size.x = width - 8
			if id == "rock":
				tab.text = "Solid rock"
			else:
				tab.text = "Resonance" if id == "resonance" else _player.profiles[id].display_name
			index += 1
	show()
	_select(_player.form_id)


func close_game_menu() -> void:
	if not visible:
		return
	editor.finish()
	hide()
	_view.clear()
	quote = {}
	remove_from_group(&"open_game_menu")
	Input.mouse_mode = _previous


func _select(id: String) -> void:
	selected = id
	_error_time = 0.0
	for key in _tabs:
		_tint(_tabs[key], key == id)
	_tint(_leave, id.is_empty())
	if not id.is_empty():
		_view.display(id, _player.profiles[id])
	_refresh()


func _tint(label: Label, active: bool) -> void:
	label.add_theme_stylebox_override("normal", UI.box(Color("43382e") if active else UI.TILE, 0, 0, 5, GOLD if active else UI.LINE))
	label.add_theme_color_override("font_color", GOLD if active else PAPER)


func feedback(message: String) -> void:
	_error = message
	_error_time = 1.5
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible and _action != null:
		_refresh()


func _inventory_changed(_summary: Dictionary) -> void:
	if visible:
		_error_time = 0.0
		_refresh()


func _body_changed(_id: String, _body: Node3D) -> void:
	if editor.visible:
		close_game_menu()
	elif visible:
		_edit.visible = _id == "primitive"
		_refresh()


func _process(delta: float) -> void:
	if visible and _error_time > 0.0:
		_error_time -= delta
		if _error_time <= 0.0:
			_refresh()


func _refresh() -> void:
	if selected.is_empty():
		_action.text = "{key.cargo_collect}   Leave"
		_action.add_theme_stylebox_override("normal", UI.box(GOLD, 0, 0, 5))
		return
	quote = _player.form_quote(selected)
	var description: String = _player.profiles[selected].description
	_description.text = "Open sealed pods with resonance." if selected == "resonance" else description
	if quote.first:
		_material.text = tr("Material   %s    %d / 1") % [
				tr(_bag.item_label(quote.item)), _bag.inventory_summary().counts.get(quote.item, 0)]
	else:
		_material.text = "Learned"
	var current: int = roundi(_player.volume_ratio * 100)
	_volume.text = tr("Volume   %d → %d     Cost   %d") % [current, roundi(quote.after * 100), quote.cost]
	var reason: String = _error if _error_time > 0 else quote.reason
	_action.text = reason if not reason.is_empty() else ("{key.cargo_collect}   Evolve" if quote.first else "{key.cargo_collect}   Change form")
	_action.add_theme_stylebox_override("normal", UI.box(GOLD if reason.is_empty() else Color("f6be9a"), 0, 0, 5))
