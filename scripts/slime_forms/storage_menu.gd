extends CanvasLayer

const UI := preload("res://scripts/ui/gm_theme.gd")
const Sounds := preload("res://data/GameAudio.tres")

var _garden: Node3D
var _sac := {}
var _previous: Input.MouseMode
var _panel := PanelContainer.new()
var _count := Label.new()
var _store := Button.new()
var _take := Button.new()


func _ready() -> void:
	_garden = get_parent()
	layer = 8
	hide()
	set_process(false)
	_panel.theme = UI.build(17)
	_panel.add_theme_stylebox_override("panel", UI.frame(18, 16))
	add_child(_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	_panel.add_child(rows)
	var heading := HBoxContainer.new()
	rows.add_child(heading)
	var title := Label.new()
	title.text = "Storage sac"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.title(title, 23)
	heading.add_child(title)
	_count.add_theme_color_override("font_color", UI.GOLD)
	heading.add_child(_count)
	_store.name = "Store"
	_take.name = "Retrieve"
	for button in [_store, _take]:
		button.custom_minimum_size = Vector2(280, 42)
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_move.bind(button == _take))
		rows.add_child(button)
	var help := Label.new()
	help.text = "{key.close_storage}   Cancel"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_color_override("font_color", UI.MUTED)
	rows.add_child(help)
	_panel.resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)


func _fit() -> void:
	var screen := get_viewport().get_visible_rect().size
	var zoom := clampf(minf(screen.x / 1920.0, screen.y / 1080.0), 1.0, 1.8)
	_panel.scale = Vector2.ONE * minf(zoom, screen.x / maxf(1, _panel.size.x + 20))
	_panel.position = ((screen - _panel.size * _panel.scale) * Vector2(0.5, 0.35)).round()


func open(sac: Dictionary) -> void:
	_sac = sac
	_previous = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	add_to_group(&"open_game_menu")
	add_to_group(&"audio_focus_menu")
	show()
	set_process(true)
	_refresh()
	_fit()
	Sounds.play_ui(self, "ui_open")


func close_game_menu() -> void:
	if not visible:
		return
	hide()
	set_process(false)
	_sac = {}
	remove_from_group(&"open_game_menu")
	remove_from_group(&"audio_focus_menu")
	Input.mouse_mode = _previous
	Sounds.play_ui(self, "ui_close")


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if (event is InputEventMouseButton and event.is_action_pressed("close_storage")) \
			or (event is InputEventKey and event.pressed and event.is_action_pressed("close_menu")):
		close_game_menu()
		get_viewport().set_input_as_handled()


func _in_reach() -> bool:
	var family: Node3D = _garden._colony
	return family.player.body.body_center().distance_to(_sac.at) <= family.settings.den_reach_m


func _process(_delta: float) -> void:
	if not _in_reach():
		close_game_menu()
	else:
		_refresh()


func _move(take: bool) -> void:
	if visible and _in_reach():
		_garden._transfer(_sac, take)
		_refresh()


func _refresh() -> void:
	var bag: Node3D = _garden._bag
	var items: Array = _sac.storage
	var capacity: int = _garden._structures.storage_sac.capacity
	_count.text = "%d / %d" % [items.size(), capacity]
	_store.disabled = bag.carried.is_empty() or items.size() >= capacity
	_take.disabled = items.is_empty() or not bag._fits(items.back().displaced, [])
	if bag.carried.is_empty() or items.size() >= capacity:
		_store.text = tr("Bag empty") if bag.carried.is_empty() else tr("Storage sac full")
	else:
		_store.text = tr("Store   %s") % tr(bag.item_label(bag.carried.back().kind))
	if _take.disabled:
		_take.text = tr("Storage sac empty") if items.is_empty() else tr("Backpack full")
	else:
		_take.text = tr("Retrieve   %s") % tr(bag.item_label(items.back().kind))
