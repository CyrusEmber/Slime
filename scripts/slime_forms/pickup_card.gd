extends PanelContainer

const UI := preload("res://scripts/ui/gm_theme.gd")
const DURATION := 4.0

var _title := Label.new()
var _description := Label.new()
var _unlocks := Label.new()
var _buildings: Array = []
var _pending: Array[Array] = []
var _elapsed := 0.0


func _ready() -> void:
	hide()
	set_process(false)
	mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED
	add_theme_stylebox_override("panel", UI.frame(18, 12, true))
	var content := VBoxContainer.new()
	add_child(content)
	_title.add_theme_color_override("font_color", UI.GOLD)
	_title.add_theme_font_size_override("font_size", 21)
	_description.add_theme_color_override("font_color", UI.TEXT)
	_description.add_theme_font_size_override("font_size", 16)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_unlocks.add_theme_color_override("font_color", UI.MINT)
	_unlocks.add_theme_font_size_override("font_size", 16)
	_unlocks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for label in [_title, _description, _unlocks]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		content.add_child(label)
	get_viewport().size_changed.connect(_fit)
	minimum_size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var screen := get_viewport_rect().size
	var zoom := clampf(screen.y / 1080.0, 1.0, 2.0)
	scale = Vector2.ONE * zoom
	var margin := 18.0 * zoom
	size = Vector2(minf(352, (screen.x - 2.0 * margin) / zoom), 0)
	position = Vector2(screen.x - size.x * zoom - margin, screen.y * 0.22)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_unlocks()


func _refresh_unlocks() -> void:
	_unlocks.visible = not _buildings.is_empty()
	if _unlocks.visible:
		var names := PackedStringArray()
		for key in _buildings:
			names.append(tr(key))
		_unlocks.text = tr("Unlocked · %s") % " · ".join(names)


func present(title: String, description: String, buildings := []) -> void:
	if visible:
		_pending.append([title, description, buildings])
		return
	_title.text = title
	_title.visible = not title.is_empty()
	_description.text = description
	_description.visible = not description.is_empty()
	_buildings = buildings
	_refresh_unlocks()
	_elapsed = 0.0
	modulate.a = 0.0
	show()
	_fit()
	set_process(true)


func finish_reading(title: String) -> void:
	if visible and _title.text == title:
		_elapsed = maxf(_elapsed, DURATION - 0.22)


func _process(delta: float) -> void:
	_elapsed += delta
	var fade := clampf(_elapsed / 0.2, 0.0, 1.0)
	position.y = get_viewport_rect().size.y * 0.22 + 10.0 * scale.y * (1.0 - fade)
	modulate.a = minf(fade, maxf(0.0, (DURATION - _elapsed) / 0.3))
	if _elapsed >= DURATION:
		hide()
		set_process(false)
		if not _pending.is_empty():
			var entry: Array = _pending.pop_front()
			present(entry[0], entry[1], entry[2])
