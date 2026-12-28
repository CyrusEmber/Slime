extends PanelContainer
## Survival tuning shares F3's local profile and applies to the current body immediately.

const GMTheme := preload("res://scripts/ui/gm_theme.gd")
const SECTION := "volume_motion"
const SIZES := {"small": "20", "standard": "100", "large": "180"}
const ROWS := {
	"start": ["Start response", 50, 200],
	"turn": ["Turn response", 30, 200],
	"brake": ["Braking", 30, 200],
	"speed": ["Ground speed", 70, 130],
	"charge": ["Charge time (s)", 0.15, 2.0],
	"height": ["Charged height", 60, 160],
	"distance": ["Run-up distance", 50, 180],
	"air": ["Air steering", 0, 200],
	"pounce_charge": ["Pounce charge (s)", 0.15, 2.0],
	"pounce_range": ["Pounce range", 60, 160],
	"pounce_damage": ["Pounce damage", 25, 200],
	"pounce_wave": ["Pounce wave", 0, 180],
	"guard_wave": ["Guard wave", 0, 180],
}

var _menu: CanvasLayer
var _player: Node3D
var _defaults: Dictionary
var _fields := {}
var _labels := {}
var _hint := Label.new()
var _movement: Button
var _combat: Button
var _title := Label.new()
var _status := Label.new()


func setup(menu: CanvasLayer, player: Node3D) -> void:
	name = "VolumeMotion"
	_menu = menu
	_player = player
	_defaults = player.volume_motion.duplicate(true)
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_top = 20
	offset_right = -20
	var content := VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override("separation", 10)
	add_child(content)
	var header := HBoxContainer.new()
	header.name = "Header"
	_title.name = "Title"
	content.add_child(header)
	_title.text = "Volume tuning"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	get_node("/root/Language").add_switch(header)
	var tabs := HBoxContainer.new()
	content.add_child(tabs)
	var gm: Node = menu._gm
	_movement = gm._button(tabs, "Movement", "Movement & jump", _select.bind(false))
	_combat = gm._button(tabs, "Combat", "Pounce & guard", _select.bind(true))
	_movement.theme_type_variation = "ActiveForm"
	_combat.theme_type_variation = "ActiveForm"
	_hint.add_theme_color_override("font_color", GMTheme.MUTED)
	content.add_child(_hint)
	var grid := GridContainer.new()
	grid.name = "Parameters"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	content.add_child(grid)
	var volume := Label.new()
	volume.text = "Volume"
	grid.add_child(volume)
	for size_id in SIZES:
		var label := Label.new()
		label.text = SIZES[size_id]
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override("font_color", GMTheme.GOLD)
		grid.add_child(label)
	for key in ROWS:
		var row: Array = ROWS[key]
		var label := Label.new()
		label.text = row[0]
		_labels[key] = label
		grid.add_child(label)
		for size_id in SIZES:
			var field := SpinBox.new()
			field.name = size_id + "_" + key
			field.min_value = row[1]
			field.max_value = row[2]
			field.step = 0.01 if key.ends_with("charge") else 1.0
			field.suffix = "" if key.ends_with("charge") else "%"
			field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			field.get_line_edit().accessibility_name = label.text + " " + SIZES[size_id]
			grid.add_child(field)
			_fields[field.name] = field
			field.value_changed.connect(_change.bind(size_id, key))
	content.add_child(HSeparator.new())
	var actions := HBoxContainer.new()
	content.add_child(actions)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.add_theme_color_override("font_color", GMTheme.MINT)
	actions.add_child(_status)
	gm._button(actions, "Back", "Back", menu._show_page.bind(false))
	gm._button(actions, "Defaults", "Defaults", _reset)
	gm._button(actions, "Save", "Save settings", _save).theme_type_variation = "Primary"
	gm._button(actions, "Close", "Close", menu._close)
	_load_values(true)
	_select(false)


func _select(combat: bool) -> void:
	_movement.disabled = not combat
	_combat.disabled = combat
	if combat:
		_hint.text = "Live preview · Waves only affect visuals."
	else:
		_hint.text = "Live preview · Tap height stays the same at every size."
	for key: String in ROWS:
		var show_row := combat == (key.begins_with("pounce_") or key == "guard_wave")
		_labels[key].visible = show_row
		for size_id in SIZES:
			_fields[size_id + "_" + key].visible = show_row
	if visible:
		fit(get_theme_default_font_size())


func fit(px: int) -> void:
	GMTheme.panel(self, px)
	GMTheme.heading(_title, px, GMTheme.MINT)
	for field: SpinBox in _fields.values():
		field.custom_minimum_size.x = px * 6
	reset_size()
	position.x = get_viewport_rect().size.x - size.x - 20


func open() -> void:
	_menu._physics_page.hide()
	_menu._jump_page.hide()
	_status.text = ""
	show()
	fit(get_theme_default_font_size())


func _load_values(saved: bool) -> void:
	for size_id in SIZES:
		for key in ROWS:
			var id: String = size_id + "_" + key
			var field: SpinBox = _fields[id]
			var value: float = _defaults[size_id][key]
			if saved:
				var setting: Variant = ProjectSettings.get_setting(SECTION + "/" + id)
				if setting is float or setting is int:
					value = setting
			var scale_factor := 1.0 if key.ends_with("charge") else 100.0
			field.set_value_no_signal(value * scale_factor)
			_player.volume_motion[size_id][key] = field.value / scale_factor
	_player.refresh_motion()


func _change(value: float, size_id: String, key: String) -> void:
	_player.volume_motion[size_id][key] = value if key.ends_with("charge") else value / 100.0
	_player.refresh_motion()
	_status.text = ""


func _reset() -> void:
	_load_values(false)
	_status.text = ""


func _save() -> void:
	var config: ConfigFile = _menu._load_profile(_status)
	if not config:
		return
	for size_id in SIZES:
		for key in ROWS:
			var id: String = size_id + "_" + key
			if _fields[id].get_line_edit().has_focus():
				_fields[id].apply()
			config.set_value(SECTION, id, _player.volume_motion[size_id][key])
	if _menu._save_profile(config, _status):
		for id in _fields:
			ProjectSettings.set_setting(SECTION + "/" + id, config.get_value(SECTION, id))
		_status.text = "Saved"
