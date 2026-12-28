extends ColorRect

## A scale drawing at long range, projected by the same camera as the
## editable ellipses. Zooming in reveals the actual world at that position.
const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Palette := preload("res://scripts/ui/gm_theme.gd")
const Chart := preload("res://assets/shaders/environment/valley_map.gdshader")
const NORTH := Rect2(-146, -96, 210, 160)
const FIT := 554.0

var center := Plan.BOUNDS.get_center()
var span := FIT
var _world: Plan
var _revision := -1
var _paper := ShaderMaterial.new()


func _init() -> void:
	name = "ValleyMap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_paper.shader = Chart
	material = _paper
	hide()


func refresh(island: Node3D, world: Plan) -> void:
	if not world:
		hide()
		_world = null
		return
	var field := world.field
	if world != _world:
		_world = world
		_revision = -1
		center = Plan.BOUNDS.get_center()
		span = FIT
		_paper.set_shader_parameter("bounds_m", _rect(Plan.BOUNDS))
		_paper.set_shader_parameter("domain_m", _rect(field.RECT))
		_paper.set_shader_parameter("island_m", _rect(NORTH))
		_paper.set_shader_parameter("level", field.water_level)
		_paper.set_shader_parameter("woodland", _image(field.vegetation, field.SIDE, field.SIDE))
		var coast := PackedFloat32Array()
		var width := int(NORTH.size.x * 2)
		var depth := int(NORTH.size.y * 2)
		coast.resize(width * depth)
		for z in depth:
			for x in width:
				var at := NORTH.position + Vector2(x + 0.5, z + 0.5) * 0.5
				coast[z * width + x] = island.height_at(at.x, at.y)
		_paper.set_shader_parameter("north", _image(coast, width, depth))
	if _revision != world.revision:
		_revision = world.revision
		_paper.set_shader_parameter("terrain", _image(field.heights, field.SIDE, field.SIDE))


func project(screen: Vector2, rect: Rect2) -> void:
	size = screen
	visible = _world != null and span > 152.0
	if visible:
		_paper.set_shader_parameter("viewport_m", _rect(rect))


static func _rect(rect: Rect2) -> Vector4:
	return Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y)


static func _image(values: PackedFloat32Array, w: int, h: int) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RF, values.to_byte_array()))


func overlay(canvas: Control, pixel: Callable) -> void:
	if not _world or not _world.routes:
		return
	var top: Vector2 = pixel.call(Plan.BOUNDS.position)
	var bottom: Vector2 = pixel.call(Plan.BOUNDS.end)
	var scale_m := (bottom.x - top.x) / Plan.BOUNDS.size.x
	if visible:
		canvas.draw_rect(Rect2(top, bottom - top), Color(Palette.BLUE, 0.7), false, 1.4)
		for path in _world.routes.roads:
			var line := PackedVector2Array()
			for p in path:
				line.append(pixel.call(p))
			if line.size() > 1:
				canvas.draw_polyline(line, Color("734e38"), maxf(3.2, 2.7 * scale_m), true)
				canvas.draw_polyline(line, Color("f3d69b"), maxf(1.6, 1.9 * scale_m), true)
		for crossing in _world.routes.bridges:
			var a: Vector2 = pixel.call(Vector2(crossing.start.x, crossing.start.z))
			var b: Vector2 = pixel.call(Vector2(crossing.end.x, crossing.end.z))
			canvas.draw_line(a, b, Palette.INK, maxf(5.0, 4.0 * scale_m), true)
			canvas.draw_line(a, b, Color("efb572"), maxf(3.0, 2.7 * scale_m), true)
		if _world.routes.jetty.is_finite():
			_pier(canvas, pixel.call(_world.routes.spring), pixel.call(_world.routes.jetty), scale_m, 4.86)
		for site in _world.sites:
			if site.kind == "harbour":
				var tip: Vector2 = site.at + Vector2.DOWN * Plan.Field.pier_length(site.extra)
				_pier(canvas, pixel.call(site.at), pixel.call(tip), scale_m, 12.48)
	for site in _world.sites:
		var p: Vector2 = pixel.call(site.at)
		var extent: Vector2 = site.bounds.size * scale_m
		canvas.draw_rect(Rect2(p - extent / 2, extent), Color(Palette.INK, 0.45), false, 1.5)
		canvas.draw_circle(p, 5.3, Palette.INK, true, -1, true)
		canvas.draw_circle(p, 3.6, Color("ffe0a2"), true, -1, true)
	var font := get_theme_default_font()
	if _world.mainland:
		var names := {"chapel": "礼拜堂", "cathedral": "大教堂", "cave": "出生洞"}
		for lot in _world.mainland.lots:
			var corner: Vector2 = pixel.call(lot.solid.position)
			var door: Vector2 = pixel.call(lot.door)
			canvas.draw_rect(Rect2(corner, lot.solid.size * scale_m), Palette.MINT, false, 1.5)
			canvas.draw_circle(door, 3.6, Palette.MINT)
			canvas.draw_string(font, corner - Vector2(0, 4), tr(names[lot.kind]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.TEXT)
	var distance := 64 if span > 250.0 else (16 if span > 90.0 else 4)
	var origin := Vector2(28, 50)
	var length := distance * scale_m
	canvas.draw_style_box(Palette.box(Palette.INK, 0, 0, 8, Palette.LINE), Rect2(16, 15, maxf(152, length + 28), 48))
	canvas.draw_string(font, origin - Vector2(0, 14), tr("↑ 北    %d 米") % distance, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Palette.TEXT)
	canvas.draw_line(origin, origin + Vector2.RIGHT * length, Palette.MINT, 2.0)
	for point: Vector2 in [origin, origin + Vector2.RIGHT * length]:
		canvas.draw_line(point + Vector2.UP * 4, point + Vector2.DOWN * 2, Palette.MINT, 2.0)


func draw_ranges(canvas: Control, pixel: Callable, groups: Array, tags: Array) -> void:
	var font := get_theme_default_font()
	var gold := Color("ffd48c")
	var used: Array[Rect2] = []
	for tag in tags:
		used.append(tag.box)
	for i in groups.size():
		var at: Vector2 = pixel.call(groups[i].at)
		if not Rect2(Vector2.ZERO, canvas.size).has_point(at):
			continue
		var mark := at
		for offset in [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			mark = at + offset * 32.0
			var rect := Rect2(mark - Vector2.ONE * 15, Vector2.ONE * 30)
			if not used.any(func(other): return other.intersects(rect)):
				break
		used.append(Rect2(mark - Vector2.ONE * 15, Vector2.ONE * 30))
		if mark != at:
			canvas.draw_line(at, mark, gold, 2.0, true)
			canvas.draw_circle(at, 3.0, gold, true, -1, true)
		canvas.draw_circle(mark, 15.0, Palette.INK, true, -1, true)
		canvas.draw_circle(mark, 12.5, gold, true, -1, true)
		canvas.draw_string(font, mark + Vector2(-12, 5), "%02d" % (i + 1),
				HORIZONTAL_ALIGNMENT_CENTER, 24, 14, Palette.INK)


func _pier(canvas: Control, a: Vector2, b: Vector2, scale_m: float, width: float) -> void:
	var side := a.direction_to(b).orthogonal() * scale_m * width * 0.5
	for outline in [true, false]:
		var pen := Palette.INK if outline else Color("efb572")
		var thickness := maxf(2.6 * scale_m, 1.8) + (2.0 if outline else 0.0)
		canvas.draw_line(a, b, pen, thickness, true)
		canvas.draw_line(b - side, b + side, pen, thickness, true)
