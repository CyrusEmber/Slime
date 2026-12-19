extends Node

## Snapshot all flames before resolving any contact, including newly ignited bodies.
const OilView := preload("res://scripts/slime_forms/oil_view.gd")
const HeatField := preload("res://scripts/slime_forms/heat_field.gd")

var vegetation: Node3D
var _player_view := OilView.new()
var _follower_view := OilView.new()
var _home_view := OilView.new()
var _family: Node3D


func _ready() -> void:
	_family = get_parent()
	process_physics_priority = 101
	add_child(_player_view)
	add_child(_home_view)
	add_child(_follower_view)


func _physics_process(delta: float) -> void:
	var field := HeatField.new(_family.catalog.oil_reaction)
	var rebuilding: bool = _family._body_frame == Engine.get_physics_frames()
	if vegetation:
		vegetation.step(delta, null if rebuilding else _family.player, _family.resources.oil_reaction.burning)
		field.flame_contact = vegetation.ignite
	get_tree().call_group(HeatField.GROUP, "emit_heat", field)
	if not rebuilding:
		_emit_family(field)
	if vegetation:
		vegetation.emit_heat(field)
	get_tree().call_group(HeatField.RECEIVERS, "sample_heat", field, delta)
	if not rebuilding:
		_receive_family(field, delta)


func _emit_family(field: HeatField) -> void:
	var body: Node3D = _family.player.body
	var player: Node3D = _family.player
	var bag: Node3D = _family.resources
	var center: Vector3 = body.body_center()
	if player.form_id == "fire" or bag.oil_reaction.burning:
		var strength: float = body.get_node("Flames").intensity if player.form_id == "fire" else 1.0
		field.add_segment(center, center, 0.56 * pow(player.volume_ratio, 1.0 / 3.0), field.settings.slime_heat * strength, player)
	for child in [_family.home, _family.follower]:
		if is_instance_valid(child) and child.oil_reaction.burning and not child.oil_reaction.rinse_pending:
			var at: Vector3 = child._body.global_position
			field.add_flame(at, at, child._radius * 1.12, field.settings.slime_heat, child)


func _receive_family(field: HeatField, delta: float) -> void:
	var player: Node3D = _family.player
	var body: Node3D = player.body
	var bag: Node3D = _family.resources
	var center: Vector3 = body.body_center()
	if player.form_id == "primitive":
		field.sample(player, center, 0.0, body.body_extent)
	else:
		field.power = 0.0
	bag.step_oil(delta, field.point, body.body_rid(), field.power)
	_player_view.draw_player(player, bag.oil_reaction)
	for view in [_home_view, _follower_view]:
		var child: Node3D = _family.home if view == _home_view else _family.follower
		if is_instance_valid(child):
			field.sample(child, child._body.global_position, child._radius)
			_family.step_companion_heat(child, delta, field.point, field.power)
			view.draw_home(child)
		else:
			view.hide()
