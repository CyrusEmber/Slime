extends RefCounted

const GOLD := Color("ffd583")
const IVORY := Color("fff1d2")
const MUTED := Color("d6dce4")


static func serif(logo := false) -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Times New Roman"] if logo
			else ["Noto Serif CJK SC", "STZhongsong", "SimSun", "Songti SC", "Georgia"])
	font.font_weight = 700 if logo else 500
	font.font_italic = logo
	return font


static func heading(label: Label, home: bool) -> void:
	if home:
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", serif(home))
	label.add_theme_color_override("font_shadow_color", Color("08182bd0"))
	label.add_theme_constant_override("shadow_offset_y", 4)
	var ornament := Control.new()
	ornament.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_child(ornament)
	ornament.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ornament.draw.connect(_ornament.bind(ornament, home))


static func _ornament(art: Control, home: bool) -> void:
	var pos := Vector2(art.size.x * .5, art.size.y - 1.)
	for side in [-1., 1.]:
		var length := 158. if home else 92.
		art.draw_colored_polygon(PackedVector2Array([pos + Vector2(14.*side,-1.1),
				pos + Vector2(length*side,0), pos + Vector2(14.*side,1.1)]), GOLD)
		art.draw_circle(pos+Vector2(24.*side,0),2.,GOLD)
	for i in 12:
		art.draw_circle(pos, 25.0-i*1.8, Color("ff9a3010"))
	art.draw_colored_polygon(PackedVector2Array([pos+Vector2(-5,1),pos+Vector2(2,-12),
			pos+Vector2(5,1),pos+Vector2(0,7)]), GOLD)
	art.draw_circle(pos,2.6,IVORY)


static func action(button: Button, home: bool) -> void:
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not button.disabled else Control.CURSOR_ARROW
	button.add_theme_font_size_override("font_size", 31 if home else 23)
	button.add_theme_font_override("font", serif())
	button.add_theme_color_override("font_shadow_color", Color("030918ee"))
	button.add_theme_constant_override("shadow_offset_y", 2)
	button.add_theme_constant_override("outline_size", 3)
	button.add_theme_color_override("font_outline_color", Color("13223c88"))
	button.add_theme_color_override("font_color", IVORY)
	button.add_theme_color_override("font_disabled_color", Color("bac6d9a0"))
	for state in ["hover","focus","pressed"]:
		button.add_theme_color_override("font_"+state+"_color", GOLD)
	for state in ["normal","hover","pressed","focus","disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color.TRANSPARENT
		if not home:
			style.bg_color = Color("16253ba1") if state != "focus" else Color.TRANSPARENT
			style.set_corner_radius_all(7)
			style.border_width_bottom = 1
			style.border_color = Color("e7cd9666") if state == "normal" else GOLD
		button.add_theme_stylebox_override(state, style)
	if button.disabled or button.focus_mode == Control.FOCUS_NONE:
		return
	button.mouse_entered.connect(button.grab_focus)
	if not home:
		return
	var art := Control.new()
	button.add_child(art)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.draw.connect(_highlight.bind(art))
	art.hide()
	button.focus_entered.connect(art.show)
	button.focus_exited.connect(art.hide)


static func _highlight(art: Control) -> void:
	for side in [-1.,1.]:
		var pos := art.size * .5 + Vector2(128.*side, 0)
		art.draw_colored_polygon(PackedVector2Array([pos+Vector2(-6,0),pos+Vector2(0,-4),
				pos+Vector2(6,0),pos+Vector2(0,4)]), GOLD)
		art.draw_colored_polygon(PackedVector2Array([pos+Vector2(0,-1.6),pos+Vector2(64.*side,0),
				pos+Vector2(0,1.6)]), GOLD)
