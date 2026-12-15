extends RefCounted
## Pixel-sized controls shared by the gameplay menu and native water window.
const INK := Color("0e1926")
const PANEL := Color("121f2e")
const LINE := Color("304457")
const TEXT := Color("edf5ff")
const MUTED := Color("b7c9dd")
const MINT := Color("66e5cb")
const BLUE := Color("83c9ff")


static func box(color: Color, x := 0, y := 0, radius := 8, edge := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = x
	style.content_margin_right = x
	style.content_margin_top = y
	style.content_margin_bottom = y
	if edge.a > 0.0:
		style.set_border_width_all(1)
		style.border_color = edge
	return style


static func build(px: int) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = px
	var pad := maxi(3, px - 11)
	var button := box(Color("223548"), pad + 4, pad, 8, LINE)
	var hover := box(Color("304c62"), pad + 4, pad, 8, BLUE)
	var down := box(Color("16484c"), pad + 4, pad, 8, MINT)
	var disabled := box(Color("1a2938"), pad + 4, pad)
	var focus := box(Color.TRANSPARENT, 0, 0, 8, BLUE)
	theme.set_color("font_color", "Label", MUTED)
	theme.set_constant("separation", "HBoxContainer", pad + 2)
	theme.set_constant("separation", "VBoxContainer", pad + 2)
	for type in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", type, button)
		theme.set_stylebox("hover", type, hover)
		theme.set_stylebox("pressed", type, down)
		theme.set_stylebox("disabled", type, disabled)
		theme.set_stylebox("focus", type, focus)
		theme.set_color("font_color", type, TEXT)
		theme.set_color("font_pressed_color", type, MINT)
		theme.set_color("font_disabled_color", type, Color("75899e"))
	theme.set_stylebox("normal", "LineEdit", box(INK, 12, pad, 7, LINE))
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("caret_color", "LineEdit", MINT)
	theme.set_color("selection_color", "LineEdit", Color("296276"))
	theme.set_stylebox("separator", "HSeparator", box(LINE, 0, 0, 0))
	theme.set_constant("separation", "HSeparator", 1)
	theme.set_stylebox("slider", "HSlider", box(LINE, 0, 3, 3))
	theme.set_stylebox("grabber_area", "HSlider", box(MINT, 0, 3, 3))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(BLUE, 0, 3, 3))
	theme.set_stylebox("panel", "TabContainer", box(PANEL))
	theme.set_stylebox("tab_selected", "TabContainer", box(PANEL, 21, 12, 6))
	theme.set_stylebox("tab_unselected", "TabContainer", box(INK, 21, 12, 6))
	theme.set_stylebox("tab_hovered", "TabContainer", box(LINE, 21, 12, 6))
	theme.set_color("font_selected_color", "TabContainer", MINT)
	theme.set_color("font_unselected_color", "TabContainer", MUTED)
	for state in ["normal", "pressed", "disabled", "hover_pressed", "hover"]:
		theme.set_stylebox(state, "CheckBox", box(Color.TRANSPARENT, 1, 2))
	theme.set_color("font_color", "CheckBox", MUTED)
	theme.set_color("font_pressed_color", "CheckBox", TEXT)
	theme.set_stylebox("panel", "PopupMenu", box(PANEL, 6, 8, 8, LINE))
	theme.set_stylebox("hover", "PopupMenu", hover)
	theme.set_constant("v_separation", "PopupMenu", 10)
	theme.set_type_variation("Primary", "Button")
	theme.set_stylebox("normal", "Primary", box(MINT, pad + 9, pad + 2))
	theme.set_stylebox("hover", "Primary", box(Color("93f5de"), pad + 9, pad + 2))
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		theme.set_color(state, "Primary", INK)
	theme.set_type_variation("ActiveForm", "Button")
	theme.set_stylebox("disabled", "ActiveForm", down)
	theme.set_color("font_disabled_color", "ActiveForm", MINT)
	return theme


static func heading(label: Label, px: int, color := TEXT) -> void:
	var font := FontVariation.new()
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.55
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)


static func panel(page: PanelContainer, px: int) -> void:
	var pad := maxi(px - 11, 3)
	var style := box(PANEL, px + 7, px + 4, 17, LINE)
	style.shadow_color = Color("040b1466")
	style.shadow_size = 10
	style.shadow_offset = Vector2(0, 4)
	page.add_theme_stylebox_override("panel", style)
	page.custom_minimum_size.x = px * 29
	var content := page.get_node("Content")
	heading(content.get_node("Header/Title"), px + 9)
	content.add_theme_constant_override("separation", pad + 7)
	for group in content.get_children():
		if group is GridContainer:
			group.add_theme_constant_override("v_separation", pad + 1)
			for field in group.get_children():
				if field is SpinBox:
					field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
					field.custom_minimum_size.x = px * 9
