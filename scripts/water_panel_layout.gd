extends PanelContainer

var _box := VBoxContainer.new()


func _layout() -> void:
	position = Vector2(22, 22)
	custom_minimum_size.x = 500
	var background := StyleBoxFlat.new()
	background.bg_color = Color("0b1c25f7")
	background.set_corner_radius_all(12)
	add_theme_stylebox_override("panel", background)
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
	label.custom_minimum_size.x = width
	parent.add_child(label)
	return label


func _button(parent: Control, title: String, action: Callable) -> void:
	var button := Button.new()
	button.text = title
	button.pressed.connect(action)
	parent.add_child(button)
