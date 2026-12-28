extends Control

## Only the name follows the pickup. The action stays put across target changes.
const INK := Color("091220")
const PAPER := Color("fffaf0")
const FADE_IN := 0.15
const FADE_OUT := 0.10

var active := false
var world_point := Vector3.ZERO
var item_name := ""
var binding := ""
var _press := 0.0
var _wash := GradientTexture2D.new()
var _tag := StyleBoxFlat.new()
var _han := FontVariation.new()
var _latin := SystemFont.new()
var _key := SystemFont.new()


func _ready() -> void:
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["Noto Serif SC", "Noto Serif CJK SC", "Source Han Serif SC",
			"Songti SC", "STZhongsong", "Microsoft YaHei"])
	serif.font_weight = 500
	_han.base_font = serif
	_han.variation_opentype = {"wght": 580}
	_latin.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Noto Serif"])
	_key.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "Arial"])
	_key.font_weight = 600
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tag.bg_color = Color("091220c9")
	_tag.set_corner_radius_all(24)
	_tag.shadow_color = Color("050b1638")
	_tag.shadow_size = 4
	_wash.width = 256
	_wash.height = 8
	_wash.gradient = Gradient.new()
	_wash.gradient.offsets = PackedFloat32Array([0, 0.30, 0.62, 1])
	_wash.gradient.colors = PackedColorArray([Color(INK, 0), Color(INK, 0.8),
			Color(INK, 0.76), Color(INK, 0)])
	dismiss()


func present(label: String, key: String, point: Vector3) -> void:
	item_name = label
	binding = key
	world_point = point
	active = true
	show()
	set_process(true)


func dismiss() -> void:
	active = false
	_press = 0.0
	modulate.a = 0.0
	hide()
	set_process(false)


func confirm() -> void:
	if active:
		_press = 1.0


func _process(delta: float) -> void:
	if get_tree().has_group(&"open_game_menu"):
		dismiss()
		return
	modulate.a = move_toward(modulate.a, 1.0 if active else 0.0, delta / (FADE_IN if active else FADE_OUT))
	if modulate.a <= 0.0:
		dismiss()
		return
	_press = move_toward(_press, 0.0, delta / 0.14)
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	var zoom := maxf(0.75, minf(size.x / 1600.0, size.y / 900.0))
	var chinese := TranslationServer.get_locale().begins_with("zh")
	var font: Font = _han if chinese else _latin
	_han.spacing_glyph = roundi(1.6 * zoom)
	if not camera.is_position_behind(world_point):
		var center := camera.unproject_position(world_point)
		var px := roundi(21 * zoom)
		var width := font.get_string_size(item_name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var half := Vector2(width * 0.5 + 15 * zoom, 17 * zoom)
		if Rect2(Vector2.ZERO, size).has_point(center):
			center = center.clamp(half, size - half).round()
			_tag.set_corner_radius_all(roundi(half.y))
			draw_style_box(_tag, Rect2(center - half, half * 2.0))
			_centered(font, item_name, center, px, PAPER)

	if binding.is_empty():
		return
	var action := tr("Pick up")
	var action_px := roundi(24 * zoom)
	var action_width := font.get_string_size(action, HORIZONTAL_ALIGNMENT_LEFT, -1, action_px).x
	var anchor := (size * Vector2(0.635, 0.745)).round()
	var strip := Vector2(action_width + 156 * zoom, 48 * zoom)
	draw_texture_rect(_wash, Rect2(anchor - strip * 0.5, strip), false)
	var key_center := anchor - Vector2(action_width * 0.5 + 7 * zoom, 0)
	var radius := 19 * zoom * (1.0 - 0.20 * _press)
	draw_circle(key_center, radius, PAPER, true, -1.0, true)
	var key_px := roundi(radius * 1.18)
	var key_width := _key.get_string_size(binding, HORIZONTAL_ALIGNMENT_LEFT, -1, key_px).x
	key_px = maxi(1, roundi(key_px * minf(1.0, radius * 1.65 / maxf(key_width, 1.0))))
	_centered(_key, binding, key_center, key_px, INK)
	_centered(font, action, anchor + Vector2(26 * zoom, 0), action_px, PAPER)


func _centered(font: Font, value: String, center: Vector2, px: int, tint: Color) -> void:
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	# Center the visible glyphs rather than the font's line box.
	var baseline := px * (0.38 if font == _han else 0.35)
	if font == _han:
		width -= _han.spacing_glyph
	draw_string(font, (center + Vector2(-width * 0.5, baseline)).round(), value,
			HORIZONTAL_ALIGNMENT_LEFT, -1, px, tint)
