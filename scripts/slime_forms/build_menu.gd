extends CanvasLayer

const Sounds := preload("res://data/GameAudio.tres")
const LocalizedText := preload("res://scripts/localized_text.gd")
const IDS := ["campfire", "gel_nest", "storage_sac", "mycelium_bed", "bowl", "nutrient_pool", "spring_pad", "nap_mat"]
const TITLES := ["Campfire", "Gel nest", "Storage sac", "Mushroom bed", "Feeding bowl", "Nutrient pool", "Bounce pad", "Nap mat"]

const USES := {
	"campfire": "Press L nearby to toggle the fire.",
	"gel_nest": "Split here and unlock upgrades.",
	"storage_sac": "H stores an item. Y takes it back.",
	"mycelium_bed": "Press E to harvest. Mushrooms regrow.",
	"bowl": "Press V to leave food for young slimes.",
	"nutrient_pool": "Upgrade a placed bowl and keep its food.",
	"spring_pad": "Let young slimes bounce within 6 m of home.",
	"nap_mat": "Give young slimes a nap spot within 6 m of home.",
}

var sites: Node3D
var selected := "campfire"
var _buttons: Array[Button] = []
var _panel := PanelContainer.new()
var _usage := Label.new()
var _requirements := Label.new()
var _status := Label.new()
var _ghost: Node3D
var _material := StandardMaterial3D.new()
var _cursor: Vector2
var _previous: Input.MouseMode
var _hud_visible: bool


func _ready() -> void:
	sites = get_parent()
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	hide()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.position.x = 18
	var style := StyleBoxFlat.new()
	style.bg_color = Color("142831f5")
	style.set_corner_radius_all(14)
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	_panel.add_child(list)
	var heading := HBoxContainer.new()
	list.add_child(heading)
	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text = "Build"
	title.add_theme_font_size_override("font_size", 24)
	heading.add_child(title)
	get_node("/root/Language").add_switch(heading)
	for i in IDS.size():
		var button := Button.new()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.custom_minimum_size = Vector2(210, 36)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_choose.bind(i))
		list.add_child(button)
		LocalizedText.bind_text(button, "  %d   %s", [i + 1, StringName(TITLES[i])])
		_buttons.append(button)
	list.add_child(HSeparator.new())
	for label in [_usage, _requirements, _status]:
		list.add_child(label)
		label.custom_minimum_size.x = 262
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_usage.custom_minimum_size.y = 48
	_requirements.custom_minimum_size.y = 48
	_requirements.add_theme_color_override("font_color", Color("ffda99"))
	var help := Label.new()
	help.text = "Click / Enter   Place\nEsc / M / Right click   Close"
	help.add_theme_color_override("font_color", Color("adbec6"))
	list.add_child(help)


func close_game_menu() -> void:
	if visible:
		_toggle(false)


func _toggle(audible := true) -> void:
	if visible:
		if audible:
			Sounds.play_ui(self, "ui_close")
		hide()
		_ghost.free()
		Input.mouse_mode = _previous
		sites.family.hud.visible = _hud_visible
		remove_from_group(&"open_game_menu")
	elif not get_tree().paused and not sites.family.preview:
		get_tree().call_group(&"open_game_menu", "close_game_menu")
		_previous = Input.mouse_mode
		_hud_visible = sites.family.hud.visible
		sites.family.hud.hide()
		add_to_group(&"open_game_menu")
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_cursor = get_viewport().get_mouse_position()
		show()
		Sounds.play_ui(self, "ui_open")
		_choose(IDS.find(selected))


func _choose(index: int) -> void:
	if selected != IDS[index]:
		Sounds.play_ui(self, "ui_select")
	selected = IDS[index]
	_usage.text = USES[selected]
	for i in _buttons.size():
		var style := StyleBoxFlat.new()
		style.bg_color = Color("267568" if i == index else "243d48")
		style.set_corner_radius_all(6)
		_buttons[i].add_theme_stylebox_override("normal", style)
	if is_instance_valid(_ghost):
		_ghost.free()
	_ghost = sites.model(selected)
	sites.add_child(_ghost)
	for mesh in _ghost.find_children("*", "MeshInstance3D", true, false):
		mesh.material_override = _material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_update_preview()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		if key == KEY_M or (visible and key == KEY_ESCAPE):
			_toggle()
		elif visible and key >= KEY_1 and key < KEY_1 + IDS.size():
			_choose(key - KEY_1)
		elif visible and key == KEY_ENTER:
			_place()
		else:
			return
	elif visible and event is InputEventMouseMotion:
		_cursor = event.position
		return
	elif visible and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_toggle()
		elif event.button_index == MOUSE_BUTTON_LEFT and not _panel.get_global_rect().has_point(event.position):
			_cursor = event.position
			_place()
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if visible:
		_update_preview()


func _place() -> void:
	if _update_preview():
		if not sites.place(selected, _ghost.global_position):
			Sounds.play_ui(self, "ui_deny")
		_update_preview()
	else:
		Sounds.play_ui(self, "ui_deny")


func _update_preview() -> bool:
	var camera := get_viewport().get_camera_3d()
	var at: Vector3 = sites.ground(camera.project_ray_origin(_cursor), camera.project_ray_normal(_cursor))
	_ghost.visible = at.is_finite() and not _panel.get_global_rect().has_point(_cursor)
	var reason := "Point at ground"
	if _ghost.visible:
		if selected == "nutrient_pool":
			var bowl: Dictionary = sites.nearest(["bowl"], at, 0.65)
			if not bowl.is_empty():
				at = bowl.at
		_ghost.global_position = at
		reason = sites.problem(selected, at)
	var valid := reason.is_empty()
	var tint := Color("79f6be" if valid else "ff937c")
	_material.albedo_color = Color(tint, 0.65)
	var requirements: String = sites.price(selected)
	if sites.needs_nest(selected) and reason != sites.NEST_HINT:
		requirements += "\n" + tr(sites.NEST_HINT)
	_requirements.text = requirements
	_status.text = "Ready to place" if valid else reason
	_status.add_theme_color_override("font_color", tint)
	return valid
