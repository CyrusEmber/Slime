extends RefCounted
## Shared in-game chrome, using the light and type of the coast at dusk.
const Type := preload("res://scripts/slime_forms/ember_type.gd")
const INK := Color("0c1626")
const PANEL := Color("142238fa")
const LINE := Color("45546a")
const TEXT := Type.IVORY
const MUTED := Color("c3cedc")
const GOLD := Type.GOLD
const MINT := Color("9be1cd")
const BLUE := Color("acd5f3")
const SHADE := Color("050d1ec2")
const RIM := Color("b69864bd")
const TILE := Color("24354c")


static func frame(x: int, y: int, hud := false) -> StyleBoxFlat:
	var style := box(Color("0c192ce6") if hud else PANEL, x, y, 6 if hud else 9, RIM)
	style.shadow_color = Color("03081766")
	style.shadow_size = 5 if hud else 12
	style.shadow_offset = Vector2(0, 3)
	style.border_width_top = 1 if hud else 2
	return style


static func title(label: Label, px: int) -> void:
	label.add_theme_font_override("font", Type.serif())
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", TEXT)
	var inset := StyleBoxEmpty.new()
	inset.content_margin_left = px * 1.52
	label.add_theme_stylebox_override("normal", inset)
	if not label.draw.is_connected(_seal):
		label.draw.connect(_seal.bind(label))


static func _seal(label: Label) -> void:
	var px := float(label.get_theme_font_size("font_size"))
	var center := Vector2(px * 0.6, label.size.y * 0.5)
	for a in [-0.4, PI - 0.4]:
		label.draw_arc(center, px * 0.48, a, a + PI * 0.81, 28, GOLD, maxf(1.0, px * 0.055), true)
	label.draw_circle(center, px * 0.32, Color("ffd58324"), true, -1, true)
	var points := PackedVector2Array()
	for dir in [Vector2.UP, Vector2.RIGHT * 0.55, Vector2.DOWN, Vector2.LEFT * 0.55]:
		points.append(center + dir * px * 0.35)
	label.draw_colored_polygon(points, GOLD)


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
	var button := box(TILE, pad + 4, pad, 5, LINE)
	var hover := box(Color("344761"), pad + 4, pad, 5, RIM)
	var down := box(Color("43382e"), pad + 4, pad, 5, GOLD)
	var disabled := box(Color("19283d"), pad + 4, pad, 5)
	var focus := box(Color.TRANSPARENT, 0, 0, 5, GOLD)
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
		for state in ["pressed", "hover", "focus", "hover_pressed"]:
			theme.set_color("font_" + state + "_color", type, GOLD)
		theme.set_stylebox("hover_pressed", type, down)
		theme.set_color("font_disabled_color", type, Color("9daabd"))
	theme.set_stylebox("normal", "LineEdit", box(INK, 12, pad, 7, LINE))
	theme.set_stylebox("focus", "LineEdit", focus)
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("caret_color", "LineEdit", MINT)
	theme.set_color("selection_color", "LineEdit", Color("296276"))
	theme.set_stylebox("separator", "HSeparator", box(LINE, 0, 0, 0))
	theme.set_constant("separation", "HSeparator", 1)
	theme.set_stylebox("slider", "HSlider", box(LINE, 0, 3, 3))
	theme.set_stylebox("grabber_area", "HSlider", box(GOLD, 0, 3, 3))
	theme.set_stylebox("grabber_area_highlight", "HSlider", box(TEXT, 0, 3, 3))
	theme.set_stylebox("panel", "TabContainer", box(PANEL))
	theme.set_stylebox("tab_selected", "TabContainer", box(PANEL, 21, 12, 6))
	theme.set_stylebox("tab_unselected", "TabContainer", box(INK, 21, 12, 6))
	theme.set_stylebox("tab_hovered", "TabContainer", box(LINE, 21, 12, 6))
	theme.set_color("font_selected_color", "TabContainer", GOLD)
	theme.set_color("font_unselected_color", "TabContainer", MUTED)
	for state in ["normal", "pressed", "disabled", "hover_pressed", "hover"]:
		theme.set_stylebox(state, "CheckBox", box(Color.TRANSPARENT, 1, 2))
	theme.set_color("font_color", "CheckBox", MUTED)
	theme.set_color("font_pressed_color", "CheckBox", TEXT)
	theme.set_stylebox("panel", "PopupMenu", box(PANEL, 6, 8, 8, LINE))
	theme.set_stylebox("hover", "PopupMenu", hover)
	theme.set_constant("v_separation", "PopupMenu", 10)
	theme.set_color("font_color", "PopupMenu", TEXT)
	theme.set_color("font_hover_color", "PopupMenu", GOLD)
	theme.set_stylebox("panel", "TooltipPanel", frame(12, 8, true))
	theme.set_color("font_color", "TooltipLabel", TEXT)
	for bar in ["VScrollBar", "HScrollBar"]:
		theme.set_stylebox("scroll", bar, box(INK, 4, 4, 3))
		theme.set_stylebox("grabber", bar, box(LINE, 4, 4, 3))
		theme.set_stylebox("grabber_highlight", bar, box(RIM, 4, 4, 3))
		theme.set_stylebox("grabber_pressed", bar, box(GOLD, 4, 4, 3))
	theme.set_type_variation("Primary", "Button")
	theme.set_stylebox("normal", "Primary", box(GOLD, pad + 9, pad + 2, 5))
	theme.set_stylebox("hover", "Primary", box(TEXT, pad + 9, pad + 2, 5))
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		theme.set_color(state, "Primary", INK)
	theme.set_type_variation("ActiveForm", "Button")
	theme.set_stylebox("disabled", "ActiveForm", down)
	theme.set_color("font_disabled_color", "ActiveForm", GOLD)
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
	var style := frame(px + 6, px)
	page.add_theme_stylebox_override("panel", style)
	page.custom_minimum_size.x = px * 29
	var content := page.get_node("Content")
	title(content.get_node("Header/Title"), px + 7)
	content.add_theme_constant_override("separation", pad + 7)
	for group in content.get_children():
		if group is GridContainer:
			group.add_theme_constant_override("v_separation", pad + 1)
			for field in group.get_children():
				if field is SpinBox:
					field.alignment = HORIZONTAL_ALIGNMENT_RIGHT
					field.custom_minimum_size.x = px * 9
