extends CanvasLayer

const PROFILE_PATH := "user://slime_physics.cfg"
const ENGINE_SETTING := "3d/physics_engine"
const TICKS_SETTING := "common/physics_ticks_per_second"
const ENGINES := ["Jolt Physics", "GodotPhysics3D"]
const DEFAULT_TICKS := 60
const TEST_TICKS := 120
# Each row defines the label, minimum, maximum, step, test preset value, and hover help.
const BODY_PARAMETERS := {
	"simulation_precision": ["Simulation Precision", 1, 50, 1, 18,
		"每个物理步内重复求解软体约束的次数。\n调高可减少形变误差，但会增加计算量。"],
	"linear_stiffness": ["Linear Stiffness", 0.01, 1.0, 0.01, 0.8,
		"控制史莱姆抵抗拉伸和压缩的程度。\n调高会更挺、更难拉长，调低会更软。"],
	"pressure_coefficient": ["Pressure Coefficient", 0.0, 20.0, 0.1, 0.0,
		"模拟从内部向外撑开的压力，0 表示没有内压。\n贴地蠕动时会降低实际内压，让身体摊开。"],
	"damping_coefficient": ["Damping Coefficient", 0.0, 1.0, 0.01, 0.1,
		"控制形变和晃动衰减得有多快。\n调高会让震荡更快停下来，手感也会更沉。"],
	"total_mass": ["Total Mass", 0.05, 20.0, 0.05, 1.0,
		"整只史莱姆的总质量，单位为千克。\n质量越大，同样的冲量带来的速度变化越小。"],
}
const JUMP_PARAMETERS := {
	"jump_charge_time": ["Full Charge Time", 0.05, 3.0, 0.01, "s", "从开始蓄力到蓄满所需的时间。"],
	"min_jump_speed": ["Tap Launch Speed", 0.0, 12.0, 0.1, "m/s", "轻点空格时的目标起跳速度。"],
	"max_jump_speed": ["Full Launch Speed", 0.1, 12.0, 0.1, "m/s", "蓄满后松开空格时的目标起跳速度。"],
	"jump_squeeze_acceleration": ["Squeeze Acceleration", 0.0, 300.0, 0.5, "m/s²",
		"蓄满时沿地面法线压向地面的加速度。调高会压得更扁，也会增加地面摩擦。"],
	"jump_charge_exponent": ["Charge Curve Exponent", 0.25, 4.0, 0.05, "",
		"控制蓄力中途的起跳能量。值越大，能量越集中在蓄力后半段。"],
	"jump_support_margin": ["Jump Support Margin", 0.0, 0.25, 0.005, "m",
		"判断能否蓄力时，软体顶点与支撑面之间允许的距离。"],
	"jump_max_rising_speed": ["Max Rise Speed to Charge", 0.0, 3.0, 0.05, "m/s",
		"史莱姆向上运动时，允许开始下一次蓄力的最高竖直速度。"],
	"ground_contact_margin": ["Ground Ray Margin", 0.0, 0.25, 0.005, "m",
		"地面探测射线越过最低顶点的距离，也会影响落地和爬行的判定。"],
}

@export var slime_path: NodePath

@onready var _slime: SoftBody3D = get_node(slime_path)
@onready var _overlay: ColorRect = $Overlay
@onready var _hint: Label = $Hint
@onready var _fields: GridContainer = %Fields
@onready var _physics_page: Control = $Overlay/Center
@onready var _jump_page: Control = %JumpPage
@onready var _jump_grid: GridContainer = %JumpFields
@onready var _jump_status: Label = %JumpStatus
@onready var _engine: OptionButton = %Engine
@onready var _status: Label = %Status
@onready var _apply_button: Button = %Apply

var _body_fields: Dictionary[String, SpinBox] = {}
var _body_defaults: Dictionary[String, float] = {}
var _jump_fields: Dictionary[String, SpinBox] = {}
var _ticks: SpinBox
var _active_engine: String
var _previous_mouse_mode: Input.MouseMode
var _previous_pause: bool
var _menu_camera: Camera3D
var _camera_was_processing_input: bool
var _showing_jump := false

func configure_slime() -> void:
	# Run from the scene root before the body enters the physics world. Jolt
	# uses these values to build the constraints when it creates the body.
	var slime: SoftBody3D = get_node(slime_path)
	for property in BODY_PARAMETERS:
		_body_defaults[property] = slime.get(property)
		var setting: Variant = ProjectSettings.get_setting("slime/" + property)
		if setting != null:
			slime.set(property, setting)
	for property in JUMP_PARAMETERS:
		var setting: Variant = ProjectSettings.get_setting("slime/" + property)
		if setting is float or setting is int:
			var limits: Array = JUMP_PARAMETERS[property]
			slime.set(property, clampf(float(setting), limits[1], limits[2]))

func _ready() -> void:
	for property in BODY_PARAMETERS:
		var parameter: Array = BODY_PARAMETERS[property]
		_body_fields[property] = _add_field(_fields, property, parameter, parameter[5])
	for property in JUMP_PARAMETERS:
		var parameter: Array = JUMP_PARAMETERS[property]
		var field := _add_field(_jump_grid, property, parameter, parameter[5])
		field.suffix = parameter[4]
		field.value_changed.connect(_change_jump_parameter.bind(property))
		_jump_fields[property] = field
	_ticks = _add_field(_fields, "PhysicsTicks", ["Physics Ticks per Second", 30, 240, 1],
		"每秒更新物理模拟的次数。\n调高会缩短单步时间，让碰撞和形变算得更细，\n也会增加计算量。")
	_active_engine = ProjectSettings.get_setting("physics/" + ENGINE_SETTING)
	for engine in ENGINES:
		_engine.add_item(engine)
	_engine.item_selected.connect(_update_apply_button)
	%Defaults.pressed.connect(_load_preset.bind(false))
	%TestPreset.pressed.connect(_load_preset.bind(true))
	%ShowJump.pressed.connect(_show_page.bind(true))
	%ShowPhysics.pressed.connect(_show_page.bind(false))
	%Close.pressed.connect(_close)
	%CloseJump.pressed.connect(_close)
	# SpinBox commits the edited text on a deferred focus change.
	%SaveJump.pressed.connect(_save_jump, CONNECT_DEFERRED)
	_apply_button.pressed.connect(_apply)

func _add_field(container: GridContainer, field_name: String, limits: Array, hover_help: String) -> SpinBox:
	var label := Label.new()
	label.text = limits[0]
	label.tooltip_text = hover_help
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	label.mouse_default_cursor_shape = Control.CURSOR_HELP
	var field := SpinBox.new()
	field.name = field_name
	field.min_value = limits[1]
	field.max_value = limits[2]
	field.step = limits[3]
	field.custom_minimum_size.x = 136.0
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.get_line_edit().accessibility_name = label.text
	container.add_child(label)
	container.add_child(field)
	return field

func _input(event: InputEvent) -> void:
	var toggle: bool = event is InputEventKey and event.is_pressed() and not event.is_echo() and event.keycode == KEY_TAB
	if not toggle and not (_overlay.visible and event.is_action_pressed("ui_cancel")):
		if _overlay.visible and _showing_jump and event.is_action("jump"):
			# Space still reaches the Input action without activating the focused button.
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	if _overlay.visible:
		_close()
	else:
		_open()

func _open() -> void:
	for property in _body_fields:
		_body_fields[property].value = _slime.configured_pressure() if property == "pressure_coefficient" else _slime.get(property)
	_ticks.value = Engine.physics_ticks_per_second
	_engine.select(ENGINES.find(_active_engine))
	_status.hide()
	_update_apply_button(_engine.selected)
	_previous_pause = get_tree().paused
	_previous_mouse_mode = Input.mouse_mode
	_menu_camera = get_viewport().get_camera_3d()
	if _menu_camera != null:
		_camera_was_processing_input = _menu_camera.is_processing_input()
		_menu_camera.set_process_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hint.hide()
	_overlay.show()
	_show_page(_showing_jump)

func _show_page(show_jump: bool) -> void:
	_showing_jump = show_jump
	_physics_page.visible = not show_jump
	_jump_page.visible = show_jump
	_overlay.self_modulate.a = 0.0 if show_jump else 1.0
	get_tree().paused = _previous_pause or not show_jump
	if show_jump:
		for property in _jump_fields:
			_jump_fields[property].set_value_no_signal(_slime.get(property))
		_jump_status.hide()
	else:
		_slime.cancel_jump_charge()

func _close() -> void:
	_overlay.hide()
	_hint.show()
	get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse_mode
	if is_instance_valid(_menu_camera):
		_menu_camera.set_process_input(_camera_was_processing_input)
	_menu_camera = null

func _exit_tree() -> void:
	if _overlay != null and _overlay.visible:
		_close()

func _update_apply_button(_index: int) -> void:
	var engine_changes := _engine.get_item_text(_engine.selected) != _active_engine
	_apply_button.text = "Apply & Restart Game" if engine_changes else "Apply & Reset Slime"

func _load_preset(test_values: bool) -> void:
	for property in _body_fields:
		_body_fields[property].value = BODY_PARAMETERS[property][4] if test_values else _body_defaults[property]
	_ticks.value = TEST_TICKS if test_values else DEFAULT_TICKS
	_engine.select(0)
	_update_apply_button(_engine.selected)

func _change_jump_parameter(value: float, property: String) -> void:
	_slime.set(property, value)
	ProjectSettings.set_setting("slime/" + property, value)
	if property == "min_jump_speed" and value > _jump_fields["max_jump_speed"].value:
		_jump_fields["max_jump_speed"].value = value
	elif property == "max_jump_speed" and value < _jump_fields["min_jump_speed"].value:
		_jump_fields["min_jump_speed"].value = value
	_jump_status.hide()

func _save_jump() -> void:
	var config := _load_profile(_jump_status)
	if config == null:
		return
	for property in _jump_fields:
		config.set_value("slime", property, _slime.get(property))
	if _save_profile(config, _jump_status):
		for property in _jump_fields:
			ProjectSettings.set_setting("slime/" + property, config.get_value("slime", property))
		_jump_status.text = "Jump settings saved."
		_jump_status.show()

func _load_profile(status: Label) -> ConfigFile:
	var config := ConfigFile.new()
	var error := config.load(PROFILE_PATH)
	if error == OK or error == ERR_FILE_NOT_FOUND:
		return config
	status.text = "Could not read settings (%s)." % error_string(error)
	status.show()
	return null

func _save_profile(config: ConfigFile, status: Label) -> bool:
	var error := config.save(PROFILE_PATH)
	if error == OK:
		return true
	status.text = "Could not save settings (%s)." % error_string(error)
	status.show()
	return false

func _apply() -> void:
	_ticks.apply()
	var ticks := int(_ticks.value)
	var engine := _engine.get_item_text(_engine.selected)
	var config := _load_profile(_status)
	if config == null:
		return
	config.set_value("physics", ENGINE_SETTING, engine)
	config.set_value("physics", TICKS_SETTING, ticks)
	for property in _body_fields:
		var field := _body_fields[property]
		field.apply()
		var value: Variant = field.value
		if property == "simulation_precision":
			value = int(field.value)
		config.set_value("slime", property, value)
	if not _save_profile(config, _status):
		return
	if engine != _active_engine:
		var args := OS.get_cmdline_args()
		var user_args := OS.get_cmdline_user_args()
		if not user_args.is_empty():
			args.append("--")
			args.append_array(user_args)
		OS.set_restart_on_exit(true, args)
		get_tree().quit()
		return
	Engine.physics_ticks_per_second = ticks
	for property in _body_fields:
		ProjectSettings.set_setting("slime/" + property, config.get_value("slime", property))
	var error := get_tree().reload_current_scene()
	if error != OK:
		_status.text = "Could not reset the scene (%s)." % error_string(error)
		_status.show()
