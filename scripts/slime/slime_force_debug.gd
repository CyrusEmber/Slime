extends Control

## Read the published physics tick without resampling the body or waking it.
const UI := preload("res://scripts/ui/gm_theme.gd")
const Cage := preload("res://scripts/slime/xpbd_controller.gd")
const WEIGHT := Color("ff737b")
const DOWNHILL := Color("ffb455")
const FRICTION := Color("50e8a3")
const SUPPORT := Color("65bcff")
const GRIP := Color("cd9aff")
const INK := UI.TEXT
const MUTED := UI.MUTED
const SECONDS := 5.0

var player: Node3D
var _cage: SoftBody3D
var _sample: Dictionary
var _normal := Vector3.UP
var _gravity := Vector3.ZERO
var _down := Vector3.ZERO
var _axis := Vector3.ZERO
var _history: Array[Vector4] = []
var _time := 0.0
var _font := SystemFont.new()
var _surface := UI.frame(0, 0, true)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	process_physics_priority = 10
	_font.font_names = PackedStringArray(["Microsoft YaHei", "Segoe UI"])
	visibility_changed.connect(_sync)
	_sync()


func _sync() -> void:
	set_physics_process(is_visible_in_tree())
	_history.clear()
	_sample = {}
	queue_redraw()


func _physics_process(delta: float) -> void:
	var form: Node = player.body if is_instance_valid(player) and is_instance_valid(player.body) else null
	var body := form.get_node_or_null("Slime") if is_instance_valid(form) else null
	if not is_instance_valid(_cage) or body != _cage:
		_history.clear()
		_cage = body if body is Cage else null
	queue_redraw()
	if not is_instance_valid(_cage):
		return
	_sample = _cage.motion_sample
	_time += delta
	while not _history.is_empty() and _history.front().x < _time - SECONDS:
		_history.pop_front()
	if not _sample.has("floor_grip"):
		return
	var support: Vector3 = _sample.floor_support
	_gravity = _sample.gravity_force
	_normal = support.normalized()
	if _normal.is_zero_approx() and _cage.is_grounded():
		_normal = _cage.ground_plane().normal
	_down = _gravity.slide(_normal) if not _normal.is_zero_approx() else Vector3.ZERO
	_axis = -_down.normalized() if _down.length() > 0.0001 else Vector3.FORWARD
	var friction: Vector3 = _sample.floor_friction
	_history.append(Vector4(_time, friction.dot(_axis), _sample.floor_grip, _down.length()))


func _text(x: float, y: float, value: String, color := INK, px := 17) -> void:
	draw_string(_font, Vector2(x, y), tr(value), HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _row(y: float, title: String, value: String, color := INK) -> void:
	_text(20, y, title, color)
	draw_string(_font, Vector2(160, y), value, HORIZONTAL_ALIGNMENT_RIGHT, 166, 17, INK)


func _draw() -> void:
	var factor := clampf(minf(size.y / 720.0, size.x / 1190.0), 0.6, 1.65)
	draw_set_transform(Vector2(16, 16), 0, Vector2.ONE * factor)
	var valid := is_instance_valid(_cage) and _sample.has("floor_grip")
	draw_style_box(_surface, Rect2(0, 0, 346, 522 if valid else 84))
	_text(20, 34, "受力调试    /    XPBD", UI.GOLD, 20)
	if not valid:
		_text(20, 66, "等待软体物理采样", MUTED)
		return
	var support: Vector3 = _sample.floor_support
	var friction: Vector3 = _sample.floor_friction
	var grip: float = _sample.floor_grip
	var grounded := support.length() > 0.0001
	var slope := "—" if _normal.is_zero_approx() else "%.1f°" % rad_to_deg(_normal.angle_to(Vector3.UP))
	_row(66, "坡度   /   质量", "%s    %.2f kg" % [slope, _sample.mass], MUTED)
	_row(98, "重力", "%.2f N" % _gravity.length(), WEIGHT)
	_row(126, "沿坡重力", "%.2f N" % _down.length() if not _normal.is_zero_approx() else "—", DOWNHILL)
	_row(154, "法向支撑", "%.2f N" % support.length(), SUPPORT)
	_row(182, "摩擦合力", "%.2f N" % friction.length(), FRICTION)
	_row(210, "抓地上限", "%.2f N" % grip, GRIP)
	_row(238, "抓地利用率", "%.1f%%" % (100.0 * _sample.floor_usage / grip) if grip > 0.0001 else "—")
	_row(266, "接触比例", "%.2f%%" % (100.0 * _sample.contact_fraction))
	var direction := tr("上坡" if _down.length() > 0.0001 else "前向 (−Z)")
	_row(294, direction + tr("速度"), "%+.2f m/s" % _sample.com_velocity.dot(_axis) if not _normal.is_zero_approx() else "—")
	_row(330, direction + tr("摩擦"), "%+.2f N" % friction.dot(_axis), FRICTION)
	_text(20, 357, "近 5 秒    摩擦分量 / 上限 / 坡向重力大小", MUTED, 15)
	_plot()
	_text(20, 502, "静态地面接触  ·  虚线为上限" if grounded else "无静态地面接触", MUTED, 15)
	draw_set_transform(Vector2.ZERO)
	var camera := get_viewport().get_camera_3d()
	var center: Vector3 = _cage._center
	if not camera or camera.is_position_behind(center):
		return
	var origin := camera.unproject_position(center)
	var scale_px := 155.0 * factor / maxf(0.01, maxf(_gravity.length(), maxf(support.length(), grip)))
	_arrow(camera, origin, _gravity, scale_px, WEIGHT)
	_arrow(camera, origin, support, scale_px, SUPPORT)
	_arrow(camera, origin, _down, scale_px, DOWNHILL)
	var reference := _axis if _down.length() > 0.0001 else friction.normalized()
	_arrow(camera, origin, reference * grip, scale_px, GRIP, true)
	_arrow(camera, origin, friction, scale_px, FRICTION)
	draw_circle(origin, 4, INK)


func _plot() -> void:
	var bound := maxf(_gravity.length(), 1.0)
	for point in _history:
		bound = maxf(bound, maxf(absf(point.y), maxf(point.z, point.w)))
	var area := Rect2(20, 371, 306, 104)
	draw_rect(area, Color("13283f"))
	for i in 6:
		var start := area.position + Vector2.RIGHT * area.size.x * i / 5.0
		draw_line(start, start + Vector2.DOWN * area.size.y, Color("29415b"))
	draw_line(Vector2(20, 423), Vector2(326, 423), MUTED)
	for channel in [2, 3, 1]:
		var line := PackedVector2Array()
		for p in _history:
			line.append(Vector2(326 - (_time - p.x) * 306 / SECONDS, 423 - p[channel] * 50 / bound))
		if line.size() > 1:
			draw_polyline(line, [INK, FRICTION, GRIP, DOWNHILL][channel], 1.6, true)
	_text(22, 386, "%.1f N" % bound, MUTED, 12)


func _arrow(camera: Camera3D, start: Vector2, force: Vector3, px: float, color: Color, dashed := false) -> void:
	var view := camera.global_basis.inverse() * force
	var offset := Vector2(view.x, -view.y) * px
	if offset.length() < 2.0:
		return
	var along := offset.normalized()
	if dashed:
		start += along.orthogonal() * 12.0
	var end := start + offset
	draw_line(start, end, Color("061529aa"), 6.0, true)
	if dashed:
		draw_dashed_line(start, end, color, 3.0, 6.0)
	else:
		draw_line(start, end, color, 3.5, true)
	var head := along * minf(11.0, offset.length() * 0.6)
	var wing := head.orthogonal() * 0.52
	draw_colored_polygon(PackedVector2Array([end, end - head + wing, end - head - wing]), color)
