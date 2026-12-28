extends Resource

static var active: Resource

const MOUSE_NAMES := ["Unbound", "Left click", "Right click", "Middle click", "Wheel up",
	"Wheel down", "Wheel left", "Wheel right", "Mouse 4", "Mouse 5"]

# Keep the original templates so applying a different Inspector resource is reversible.
static var _templates := {}

@export_group("Menus")
## 背包与图鉴共用面板，点击页签切换。
@export var inventory_toggle: Key = KEY_TAB
## 打开或关闭建造菜单。
@export var build_toggle: Key = KEY_B
## 打开或关闭小地图。
@export var map_toggle: Key = KEY_M
@export var journal_toggle: Key = KEY_F9
@export var language_toggle: Key = KEY_F10
@export var close_menu: Key = KEY_ESCAPE
@export var build_slots: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8]

@export_group("Interaction")
## 拾取、形态台、窑炉、营火、分裂、储物、喂养、采收与共鸣共用此键。
@export var cargo_collect: Key = KEY_E
@export var cargo_release: Key = KEY_Q
@export var cargo_eat: Key = KEY_C
@export var companion_cycle: Key = KEY_I
@export var split_later: Key = KEY_N
@export var switch_form: Key = KEY_F

@export_group("Mouse")
@export var capture_camera: MouseButton = MOUSE_BUTTON_LEFT
@export var place_building: MouseButton = MOUSE_BUTTON_LEFT
@export var cancel_building: MouseButton = MOUSE_BUTTON_RIGHT
@export var close_storage: MouseButton = MOUSE_BUTTON_RIGHT
@export var primitive_guard: MouseButton = MOUSE_BUTTON_MIDDLE
@export var water_whip: MouseButton = MOUSE_BUTTON_LEFT
## 水形态发射水弹，原始形态蓄力扑击。
@export var water_marble: MouseButton = MOUSE_BUTTON_RIGHT

@export_group("Movement")
@export var move_forward: Key = KEY_W
@export var move_back: Key = KEY_S
@export var move_left: Key = KEY_A
@export var move_right: Key = KEY_D
@export var alternate_forward: Key = KEY_UP
@export var alternate_back: Key = KEY_DOWN
@export var alternate_left: Key = KEY_LEFT
@export var alternate_right: Key = KEY_RIGHT
@export var jump: Key = KEY_SPACE
@export var crawl: Key = KEY_CTRL
@export var roll: Key = KEY_SHIFT

@export_group("Playtest")
@export var reset_playground: Key = KEY_R
@export var physics_menu: Key = KEY_F3
@export var region_editor: Key = KEY_F7
@export var music_reset: Key = KEY_F2
@export var music_stars: Key = KEY_F4
@export var swing_vespers: Key = KEY_O
@export var crawl_stations: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8]
@export var weather_panel: Key = KEY_T
@export var anchor_crawl: Key = KEY_Z
@export var show_help: Key = KEY_F1
@export var fall_test: Key = KEY_0
@export var go_to_den: Key = KEY_9
@export var preview_shore: Key = KEY_1
@export var preview_slime: Key = KEY_2
@export var end_first_log: Key = KEY_3
@export var broadside_log: Key = KEY_4
@export var wake: Key = KEY_5
@export var density: Key = KEY_6
@export var camera_view: Key = KEY_7
@export var drop_trial: Key = KEY_8

@export_group("Start menu")
@export var confirm: Key = KEY_ENTER
@export var keypad_confirm: Key = KEY_KP_ENTER
@export var first_button: Key = KEY_HOME
@export var last_button: Key = KEY_END

@export_group("Region editor")
@export var zoom_in: MouseButton = MOUSE_BUTTON_WHEEL_UP
@export var zoom_out: MouseButton = MOUSE_BUTTON_WHEEL_DOWN
@export var orbit_tour: MouseButton = MOUSE_BUTTON_LEFT
@export var region_select: MouseButton = MOUSE_BUTTON_LEFT
@export var region_pan: MouseButton = MOUSE_BUTTON_MIDDLE
@export var toggle_regions: Key = KEY_P
@export var reroll_regions: Key = KEY_N
@export var previous_stop: Key = KEY_LEFT
@export var next_stop: Key = KEY_RIGHT
@export var region_views: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4]


# Editor shortcuts can also arrive as logical-only key events.
static func pressed(event: InputEvent, action: StringName) -> bool:
	if event is InputEventKey and event.physical_keycode == KEY_NONE:
		return event.pressed and not event.echo and event.keycode != KEY_NONE and event.keycode == active.get(action)
	return event.is_action_pressed(action)


static func key_name(action: StringName) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			return key_label(event.physical_keycode if event.physical_keycode else event.keycode)
	return ""


static func key_label(code: Key) -> String:
	match code:
		KEY_NONE:
			return ""
		KEY_ESCAPE:
			return "Esc"
		KEY_LEFT:
			return "←"
		KEY_RIGHT:
			return "→"
		KEY_UP:
			return "↑"
		KEY_DOWN:
			return "↓"
	return OS.get_keycode_string(code)


func apply() -> void:
	active = self
	var keys := {}
	var mouse_buttons := {}
	for property in get_property_list():
		if not property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE or property.type != TYPE_INT:
			continue
		var action: String = property.name
		if property.class_name == &"MouseButton":
			mouse_buttons[action] = MOUSE_NAMES[get(action)]
		else:
			keys[action] = key_label(get(action))
		if action.begins_with("alternate_"):
			continue
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		if property.class_name == &"MouseButton":
			var mouse := InputEventMouseButton.new()
			mouse.button_index = get(action)
			if mouse.button_index != MOUSE_BUTTON_NONE:
				InputMap.action_add_event(action, mouse)
		else:
			_bind(action, get(action))
			if action.begins_with("move_"):
				_bind(action, get(action.replace("move_", "alternate_")))

	for i in 8:
		keys["station_%d" % (i + 1)] = key_label(crawl_stations[i]) if i < crawl_stations.size() else ""
	for locale in ["zh_CN", "en"]:
		var catalog := TranslationServer.get_translation_object(locale)
		if catalog:
			_expand_hints(catalog, keys.duplicate(), mouse_buttons)


# Resolve both languages before controls enter the tree. Godot can then switch
# labels, tooltips, signs and tr() messages together using its normal translation path.
func _expand_hints(catalog: Translation, keys: Dictionary, mouse_buttons: Dictionary) -> void:
	if not _templates.has(catalog):
		var messages := {}
		for id in catalog.get_message_list():
			if "{key." in id:
				messages[id] = catalog.get_message(id)
		_templates[catalog] = messages
	for action in keys:
		if keys[action].is_empty():
			keys[action] = String(catalog.get_message("Unbound"))
		elif keys[action] == "Space":
			keys[action] = String(catalog.get_message("Space"))
	for action in mouse_buttons:
		keys[action] = String(catalog.get_message(mouse_buttons[action]))
	keys.movement = _directions(keys, "move_")
	keys.alternates = _directions(keys, "alternate_")
	for id in _templates[catalog]:
		var template: String = _templates[catalog][id]
		catalog.add_message(id, template.format(keys, "{key._}"))


static func _directions(keys: Dictionary, prefix: String) -> String:
	var labels := PackedStringArray()
	var compact := true
	for direction in ["forward", "left", "back", "right"]:
		var label: String = keys[prefix + direction]
		labels.append(label)
		compact = compact and label.length() == 1
	return ("" if compact else " / ").join(labels)


func _bind(action: String, code: Key) -> void:
	if code != KEY_NONE:
		var key := InputEventKey.new()
		key.physical_keycode = code
		InputMap.action_add_event(action, key)
