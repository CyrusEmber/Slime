extends Node3D

## One E press belongs to either a pickup or the original den's station.
const Sounds := preload("res://data/GameAudio.tres")
const Menu := preload("res://scripts/slime_forms/form_station_menu.gd")
const REACH_POINT := Vector3.UP * 0.45

var rules: Dictionary
var menu := Menu.new()
var _family: Node3D
var _player: Node3D
var _ring: MeshInstance3D
var _core: MeshInstance3D
var _marker := preload("res://scripts/ui/overhead_text.gd").new()


func setup(family: Node3D) -> void:
	_family = family
	rules = family.settings.form_station
	_player = family.player
	_player.station = self
	_player.spawned.connect(_on_spawn)
	position = family._den + family.get_parent()._vector(rules.offset)
	var palette: Dictionary = family.settings.campfire_palette
	var base := CylinderMesh.new()
	base.bottom_radius = 0.53
	base.top_radius = 0.44
	base.height = 0.23
	_part(base, 0.095, Color(palette.stone_tint))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.33
	rim.outer_radius = 0.46
	_part(rim, 0.23, Color(palette.lip_tint))
	var hoop := TorusMesh.new()
	hoop.inner_radius = 0.38
	hoop.outer_radius = 0.45
	_ring = _part(hoop, 0.69, Color(palette.fire_inner))
	_ring.rotation.x = PI / 2
	var core := SphereMesh.new()
	core.radius = 0.17
	core.height = 0.34
	_core = _part(core, 0.69, Color(palette.fire_inner))
	_marker.text = "Form station"
	_marker.position.y = 1.39
	_marker.pixel_size = 0.003
	_marker.visibility_range_end = 14
	add_child(_marker)
	add_child(menu)
	menu.setup(_player, family.resources)


func _part(mesh: PrimitiveMesh, height: float, tint: Color) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	mesh.material = material
	part.mesh = mesh
	preload("res://scripts/environment/survival_finish.gd").paint(part, "outpost_masonry", tint)
	part.position.y = height
	add_child(part)
	return part


func show_editor(radius: float, chamber := false) -> void:
	var active := radius > 0.0
	_core.visible = not active
	_ring.visible = not chamber
	_ring.scale = Vector3.ONE * (radius * 1.30 / 0.45 if active else 1.0)
	_marker.visible = not active


func nearby() -> bool:
	return not _family.preview and _player.body.body_center().distance_to(
			global_position + REACH_POINT) <= rules.reach_m


func can_confirm() -> bool:
	return menu.visible and nearby() and menu.is_in_group(&"open_game_menu")


func interact() -> bool:
	if menu.visible:
		if menu.editor.visible:
			return true
		if menu.selected.is_empty():
			menu.close_game_menu()
			Sounds.play_ui(self, "ui_close")
			return true
		var first: bool = menu.quote.first
		var reason: String = _player.change_at_station(menu.quote)
		if not reason.is_empty():
			menu.feedback(reason)
			Sounds.play_ui(self, "ui_deny")
			return true
		menu.close_game_menu()
		var spin := create_tween()
		spin.tween_property(_ring, "rotation:y", TAU, 0.85 if first else 0.35).from(0.0)
		return true
	if get_tree().has_group(&"open_game_menu") or not nearby():
		return false
	menu.open()
	Sounds.play_ui(self, "ui_open")
	return true


func _on_spawn(_at: Vector3) -> void:
	menu.close_game_menu()


func _physics_process(_delta: float) -> void:
	if menu.visible and not nearby():
		menu.close_game_menu()
