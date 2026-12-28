extends PanelContainer

const UI := preload("res://scripts/ui/gm_theme.gd")

var _box := VBoxContainer.new()


func _layout() -> void:
	position = Vector2(22, 22)
	theme = UI.build(14)
	add_theme_stylebox_override("panel", UI.frame(0, 0))
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	add_child(margin)
	margin.add_child(_box)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	_box.add_child(row)
	return row


func _text(parent: Control, title: String, width: int) -> Label:
	var label := Label.new()
	label.text = title
	# Single-line annotations span the row. Only paired controls reserve a column.
	if width >= 300:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		label.custom_minimum_size.x = width
	parent.add_child(label)
	return label


func _button(parent: Control, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	parent.add_child(button)
