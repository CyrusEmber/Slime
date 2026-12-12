extends Node3D

var hud := CanvasLayer.new()
var _summary := Label.new()
var _hint := Label.new()
var _help := Label.new()
var _nest := Node3D.new()
var _bowl := Node3D.new()
var _meal: MeshInstance3D
var _sign: Label3D


func setup(at: Vector3, fruit_color: Color) -> void:
	_nest.position = at
	add_child(_nest)
	var base := CylinderMesh.new()
	base.top_radius = 0.4
	base.bottom_radius = 0.44
	base.height = 0.055
	_add_part(_nest, base, Vector3.DOWN * 0.095, Color("615349"))
	_nest.add_child(_bowl)
	var cup := CylinderMesh.new()
	cup.top_radius = 0.34
	cup.bottom_radius = 0.19
	cup.height = 0.17
	_add_part(_bowl, cup, Vector3.ZERO, Color("a48060"))
	var rim := TorusMesh.new()
	rim.outer_radius = 0.365
	rim.inner_radius = 0.265
	_add_part(_bowl, rim, Vector3.UP * 0.1, Color("be8966"))
	var berry := SphereMesh.new()
	berry.radius = 0.15
	berry.height = 0.30
	_meal = _add_part(_bowl, berry, Vector3.UP * 0.21, fruit_color)
	_sign = _marker(_nest, Vector3.UP * 0.68, "", 8.0)
	hud.layer = 1
	add_child(hud)
	_card(_summary, Control.PRESET_TOP_LEFT, Vector2(20, 18), 16)
	_card(_help, Control.PRESET_TOP_RIGHT, Vector2(-20, 18), 14)
	_help.text = "WASD  Move     Ctrl  Squeeze     F  Form\nE  Take     Q  Drop     C  Eat     G  Kiln\nX  Core     V  Bowl     Tab  Bag     F1  Hide"
	_card(_hint, Control.PRESET_CENTER_TOP, Vector2(0, 108), 17)


func _card(label: Label, anchor: Control.LayoutPreset, offset: Vector2, size_px: int) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("172f39ed")
	bg.set_corner_radius_all(12)
	bg.set_content_margin_all(13)
	bg.border_color = Color("4c707d")
	bg.set_border_width_all(1)
	label.add_theme_stylebox_override("normal", bg)
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", Color("eef8fa"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(label)
	label.set_anchors_and_offsets_preset(anchor)
	label.position += offset
	if anchor == Control.PRESET_TOP_RIGHT:
		label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	elif anchor == Control.PRESET_CENTER_TOP:
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH


func add_patch(at: Vector3) -> void:
	_marker(self, at + Vector3.UP * 0.48, "Sunberries", 6.5)


func _marker(host: Node3D, at: Vector3, text: String, reach: float) -> Label3D:
	var label := Label3D.new()
	label.position = at
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 34
	label.pixel_size = 0.003
	label.visibility_range_end = reach
	host.add_child(label)
	return label


func _add_part(host: Node3D, shape: PrimitiveMesh, at: Vector3, color: Color) -> MeshInstance3D:
	var model := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	shape.material = material
	model.mesh = shape
	model.position = at
	host.add_child(model)
	return model


func draw_core(material: ShaderMaterial, center: Vector3, volume: float, mature: bool) -> void:
	var scale_factor := pow(volume, 1.0 / 3.0)
	var radius := (0.13 if mature else 0.105) * scale_factor
	material.set_shader_parameter("cargo_color", Color("ffb36a"))
	var right := get_viewport().get_camera_3d().global_basis.x
	var point := center + (right * 0.235 + Vector3.UP * 0.16) * scale_factor
	material.set_shader_parameter("cargo_sphere", Vector4(point.x, point.y, point.z, radius))


func refresh(hint: String, preview: bool, mature: bool, home: bool, following: bool,
		ready_bowl: bool, full: bool, grown: bool, counts: Dictionary) -> void:
	_summary.text = "Core %s    ·    Home %d/1    ·    Follow %d/1\nSunberry  %d     Clay  %d     Shell  %d" % [
			"II" if mature else "I", int(home), int(following),
			counts.get("berry", 0), counts.get("clay", 0), counts.get("fired_shell", 0)]
	_hint.visible = not hint.is_empty()
	if _hint.text != hint:
		_hint.text = hint
		_hint.reset_size()
		_hint.offset_left = -_hint.size.x * 0.5
		_hint.offset_right = _hint.get_minimum_size().x * 0.5
		_hint.add_theme_color_override("font_color", Color("ffcf97") if preview else Color("eef8fa"))
	_bowl.visible = ready_bowl
	_meal.visible = full
	if grown:
		_sign.text = "Fully grown"
	elif ready_bowl:
		_sign.text = "Bowl   ·   Full" if full else "Bowl   ·   V  Feed"
	else:
		_sign.text = "Nest   ·   V  Place shell"
