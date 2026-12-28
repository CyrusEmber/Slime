extends Control

signal moved(source: Control, target: Control)

## All drawing coordinates are relative to a 100-unit square.
const UI := preload("res://scripts/ui/gm_theme.gd")
const CARGO := preload("res://assets/models/pickups/cargo.res")

var is_core := false
var icon_only := false
var drag_group: Control
var background := Color("365c73c4")
var _locked := false
var kind := ""
var _tile := 0
var _color: Color
var _panel := StyleBoxFlat.new()
var _icon: Texture2D


func _ready() -> void:
	_panel.bg_color = background
	_panel.border_color = UI.GOLD if is_core else UI.RIM
	_panel.set_border_width_all(1)
	_panel.set_corner_radius_all(7)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_entered.connect(_highlight.bind(true))
	mouse_exited.connect(_highlight.bind(false))


func set_locked(locked: bool) -> void:
	_locked = locked
	mouse_filter = MOUSE_FILTER_IGNORE if locked else MOUSE_FILTER_STOP
	_highlight(not locked and get_viewport().gui_get_hovered_control() == self)


func _highlight(active: bool) -> void:
	if is_core:
		return
	_panel.border_color = UI.GOLD if active else Color("a7c5e591") if kind.is_empty() else UI.RIM
	_panel.set_border_width_all(2 if active else 1)
	_panel.bg_color = background.lightened(0.16) if active else background
	if _locked:
		_panel.bg_color = background.darkened(0.65)
	queue_redraw()


func set_item(id: String, spec: Dictionary) -> void:
	if id == kind:
		return
	kind = id
	_icon = spec.get("icon")
	mouse_default_cursor_shape = CURSOR_ARROW if kind.is_empty() else CURSOR_DRAG
	_color = Color(spec.get("color", "#ffffff"))
	var mesh: Mesh = spec.get("pickup_mesh")
	_tile = mesh.get_meta("cargo_tile", 0) if mesh else 0
	queue_redraw()


func _get_drag_data(_position: Vector2) -> Variant:
	if is_core or kind.is_empty():
		return null
	var preview := Control.new()
	var ghost := new()
	ghost.background = background
	ghost.kind = kind
	ghost._color = _color
	ghost._icon = _icon
	ghost._tile = _tile
	ghost.size = size * 0.9
	ghost.position = -ghost.size * 0.5
	ghost.mouse_filter = MOUSE_FILTER_IGNORE
	preview.add_child(ghost)
	set_drag_preview(preview)
	modulate.a = 0.35
	return self


func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	return not is_core and not _locked and data is Control and data != self and data.get_script() == get_script() \
			and drag_group != null and data.drag_group == drag_group and not data.is_core and not data.kind.is_empty()


func _drop_data(at: Vector2, data: Variant) -> void:
	if _can_drop_data(at, data):
		moved.emit(data, self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		modulate.a = 1.0


func _draw() -> void:
	draw_set_transform(size * 0.5, 0.0, size / 100.0)
	if not icon_only:
		draw_style_box(_panel, Rect2(-50, -50, 100, 100))
		draw_rect(Rect2(-48, -48, 96, 96), Color("07132864"))
	if _locked:
		draw_line(Vector2(-11, 11), Vector2(11, -11), UI.MUTED, 1.5, true)
	elif kind.is_empty() and not is_core:
		draw_circle(Vector2.ZERO, 2, Color("f8e2b64d"), true, -1, true)
	if is_core:
		for angle in [-0.35, PI - 0.35]:
			draw_arc(Vector2.ZERO, 35, angle, angle + PI * 0.78, 40, UI.GOLD, 1.4, true)
		for i in 12:
			draw_circle(Vector2.ZERO, 36 - i, Color("ffc24b0a"))
		_orb(Color("ffbf3e"))
	elif _icon != null:
		var pixels := _icon.get_size()
		var extent := pixels * (72.0 / maxf(pixels.x, pixels.y))
		draw_texture_rect(_icon, Rect2(-extent * 0.5, extent), false)
	elif _tile > 0:
		var side := CARGO.get_height()
		var source := Rect2((_tile - 1) * side, 0, side, side)
		var tint := _color if kind == "substrate" else Color.WHITE
		draw_texture_rect_region(CARGO, Rect2(-36, -36, 72, 72), source, tint)
	elif not kind.is_empty():
		_material()


func _orb(tint: Color) -> void:
	draw_circle(Vector2.ZERO, 22, tint.darkened(0.12), true, -1.0, true)
	draw_circle(Vector2(-3, -3), 18, tint, true, -1.0, true)
	if is_core:
		draw_circle(Vector2.ZERO, 1.7, Color("fff9d6"), true, -1.0, true)
	draw_set_transform(size * 0.406, -0.75, size * Vector2(0.01, 0.0055))
	draw_circle(Vector2.ZERO, 7, Color("fff9cebb"), true, -1.0, true)


func _material() -> void:
	match kind:
		"wood":
			var stem := PackedVector2Array([Vector2(-24, 18), Vector2(1, -3), Vector2(25, -14)])
			var fork := PackedVector2Array([Vector2(-3, 1), Vector2(-5, -15), Vector2(-1, -25)])
			for line in [stem, fork]:
				var width := 11.0 if line == stem else 6.0
				draw_polyline(line, _color.darkened(0.38), width + 2.0, true)
				draw_polyline(line, _color, width, true)
				draw_polyline(line, _color.lightened(0.24), width * 0.28, true)
				draw_circle(line[0], width * 0.46, _color.lightened(0.48), true, -1.0, true)
		"stone":
			var top := Vector2(6, -21)
			var mid := Vector2(3, 3)
			var left := Vector2(-21, -10)
			var right := Vector2(25, -5)
			draw_colored_polygon([left, top, right, Vector2(29, 12), Vector2(9, 22),
					Vector2(-24, 19), Vector2(-30, 10)], _color.darkened(0.2))
			draw_colored_polygon([left, top, right, mid], _color.lightened(0.26))
			draw_colored_polygon([mid, right, Vector2(29, 12), Vector2(9, 22)], _color)
		"clay":
			for layer in [6, -6]:
				draw_rect(Rect2(-25, layer - 6, 50, 13), _color)
				draw_rect(Rect2(-25, layer - 6, 50, 3), _color.darkened(0.24))
			draw_colored_polygon([Vector2(-25, -12), Vector2(-14, -22),
					Vector2(28, -22), Vector2(25, -12)], _color.lightened(0.3))
		"flour":
			for mound in [Vector2(-12, 7), Vector2(0, -4), Vector2(12, 7)]:
				draw_circle(mound, 15, _color, true, -1.0, true)
			draw_arc(Vector2(0, -4), 13, PI, TAU, 24, _color.lightened(0.6), 4, true)
			draw_circle(Vector2(-30, 17), 3, _color, true, -1.0, true)
		"fired_shell":
			draw_circle(Vector2.ZERO, 20, _color, false, 14, true)
			draw_arc(Vector2.ZERO, 20, PI, TAU, 32, _color.lightened(0.3), 11, true)
		"water":
			draw_colored_polygon([Vector2(0, -30), Vector2(18, 0), Vector2(-18, 0)], _color)
			draw_circle(Vector2(0, 8), 20, _color, true, -1.0, true)
			draw_circle(Vector2(-8, 5), 5, _color.lightened(0.6), true, -1.0, true)
		_:
			_orb(_color)
