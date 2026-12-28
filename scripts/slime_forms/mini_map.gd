extends Control

const SPAN := 48.0
const SIDE := 144
const STEP := 0.5
const INK := Color("192a32")
const GOLD := Color("ffda85")
const PAPER := Color("fff3ce")

var bag: Node3D
var center := Vector2.ZERO
var _origin := Vector2.ZERO
var _chart: ImageTexture


func _ready() -> void:
	name = "MiniMap"
	mouse_filter = MOUSE_FILTER_IGNORE
	hide()
	set_process(false)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("map_toggle") or (visible and event.is_action_pressed("close_menu")):
		if visible:
			close_game_menu()
		elif not get_tree().paused and not bag.colony.preview and bag.terrain:
			get_tree().call_group(&"open_game_menu", "close_game_menu")
			add_to_group(&"open_game_menu")
			show()
			set_process(true)
			_process(0)
		get_viewport().set_input_as_handled()


func close_game_menu() -> void:
	hide()
	set_process(false)
	remove_from_group(&"open_game_menu")


func _process(_delta: float) -> void:
	if not is_instance_valid(bag.player.body):
		return
	var at: Vector3 = bag.player.body.body_center()
	center = Vector2(at.x, at.z)
	var screen := get_viewport_rect().size
	size = Vector2.ONE * floor(minf(screen.y * 0.42, screen.x * 0.33))
	position = Vector2(screen.x - size.x - screen.y * 0.04, screen.y * 0.05).round()
	var offset := (center - _origin - Vector2.ONE * SIDE * STEP * 0.5).abs()
	if not _chart or maxf(offset.x, offset.y) > (SIDE * STEP - SPAN) * 0.5 - STEP:
		_sample()
	queue_redraw()


func _sample() -> void:
	_origin = center.snapped(Vector2.ONE * STEP) - Vector2.ONE * SIDE * STEP * 0.5
	var image := Image.create(SIDE, SIDE, false, Image.FORMAT_RGB8)
	var level: float = bag.water.get("level", 0.0)
	var row := PackedFloat32Array()
	row.resize(SIDE)
	for z in SIDE:
		var last := 0.0
		for x in SIDE:
			var h: float = bag.terrain.height_at(_origin.x + x * STEP, _origin.y + z * STEP) - level
			var shade := clampf((h * 2 - last - row[x]) * 0.42, -0.22, 0.22)
			last = h
			row[x] = h
			var tint := Color("18475c").lerp(Color("63bdba"), smoothstep(-3, 0, h))
			if h >= 0:
				tint = Color("e5cc91").lerp(Color("7ba36a"), smoothstep(0, 1, h))
				tint = tint.lerp(Color("adad92"), smoothstep(3, 22, h)) * (1.0 + shade)
			image.set_pixel(x, z, tint)
	if _chart:
		_chart.update(image)
	else:
		_chart = ImageTexture.create_from_image(image)


func _draw() -> void:
	if not _chart:
		return
	var scale_px := size.x / SPAN
	var rect := Rect2(Vector2.ZERO, size)
	var middle := size * 0.5
	var unit := size.x / 300.0
	draw_rect(rect.grow(6 * unit), INK)
	draw_rect(rect.grow(2 * unit), GOLD)
	var source := (center - _origin - Vector2.ONE * SPAN * 0.5) / STEP + Vector2.ONE * 0.5
	draw_texture_rect_region(_chart, rect, Rect2(source, Vector2.ONE * SPAN / STEP))
	var den: Vector3 = bag.colony._den
	var home := middle + (Vector2(den.x, den.z) - center) * scale_px
	if rect.grow(-12 * unit).has_point(home):
		draw_circle(home, 10 * unit, INK)
		draw_colored_polygon(PackedVector2Array([home + Vector2(-6, 0) * unit,
				home - Vector2(0, 6) * unit, home + Vector2(6, 0) * unit]), GOLD)
		draw_rect(Rect2(home + Vector2(-4, 0) * unit, Vector2(8, 5) * unit), GOLD)
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_basis.z if camera else Vector3.FORWARD
	var aim := Vector2(forward.x, forward.z).normalized()
	var side := aim.orthogonal()
	draw_circle(middle, 10 * unit, INK)
	draw_circle(middle, 7 * unit, PAPER)
	draw_circle(middle, 4 * unit, Color("228f9d"))
	draw_colored_polygon(PackedVector2Array([middle + aim * 22 * unit,
			middle + (aim * 9 + side * 6) * unit, middle + (aim * 9 - side * 6) * unit]), INK)
	draw_circle(Vector2(18, 18) * unit, 13 * unit, INK)
	draw_string(ThemeDB.fallback_font, Vector2(5, 24) * unit, "N",
			HORIZONTAL_ALIGNMENT_CENTER, 26 * unit, maxi(1, roundi(16 * unit)), PAPER)
