extends Node

## Snapshot all flames before resolving any contact, including newly ignited bodies.
const OilView := preload("res://scripts/slime_forms/oil_view.gd")
const HeatField := preload("res://scripts/slime_forms/heat_field.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")

var vegetation: Node3D
var local_heat := OS.get_environment("SLIME_ECS_LOCAL_HEAT") != "0"
var _player_view := OilView.new()
var _views: Array[OilView] = []
var _family: Node3D


func _ready() -> void:
	_family = get_parent()
	process_physics_priority = 101
	add_child(_player_view)


func _physics_process(delta: float) -> void:
	var field := HeatField.new(_family.catalog.oil_reaction)
	var rebuilding: bool = _family._body_frame == Engine.get_physics_frames()
	if vegetation:
		vegetation.step(delta, null if rebuilding else _family.player, _family.resources.oil_reaction.burning)
		field.flame_contact = vegetation.ignite
	var world := Runtime.find(self)
	for source in get_tree().get_nodes_in_group(HeatField.GROUP):
		if is_instance_valid(source) and Runtime.find(source) == world:
			source.emit_heat(field)
	if not rebuilding:
		_emit_family(field)
	if vegetation:
		vegetation.emit_heat(field)
	field.seal(local_heat)
	for receiver in get_tree().get_nodes_in_group(HeatField.RECEIVERS):
		if is_instance_valid(receiver) and Runtime.find(receiver) == world:
			receiver.sample_heat(field, delta)
	if not rebuilding:
		_receive_family(field, delta)


func _emit_family(field: HeatField) -> void:
	var player: Node3D = _family.player
	if player.form_id == "fire" or _family.resources.oil_reaction.burning:
		var body: Node3D = player.body
		var center: Vector3 = body.body_center()
		var strength: float = body.get_node("Flames").intensity if player.form_id == "fire" else 1.0
		field.add_segment(center, center, 0.56 * pow(player.volume_ratio, 1.0 / 3.0), field.settings.slime_heat * strength, player)
	for child in _family.residents:
		if is_instance_valid(child) and child.oil_reaction.burning and not child.oil_reaction.rinse_pending:
			var at: Vector3 = child._body.global_position
			field.add_flame(at, at, child._radius * 1.12, field.settings.slime_heat, child)


func _receive_family(field: HeatField, delta: float) -> void:
	var player: Node3D = _family.player
	var body: Node3D = player.body
	var bag: Node3D = _family.resources
	if player.form_id == "primitive":
		field.sample(player, body.body_center(), 0.0, body.body_extent)
	else:
		field.power = 0.0
	bag.step_oil(delta, field.point, body.body_rid(), field.power)
	_player_view.draw_player(player, bag.oil_reaction)
	for i in _family.residents.size():
		if i == _views.size():
			_views.append(OilView.new())
			add_child(_views.back())
		var view := _views[i]
		var child: Node3D = _family.residents[i]
		if is_instance_valid(child):
			var at: Vector3 = child._body.global_position
			var reach: float = child._radius + child.thermal.fire_margin
			if local_heat:
				child.thermal.sense(field.sample(child, at, child._radius, Callable(), reach))
			else:
				field.sample(child, at, child._radius)
				child.thermal.sense(field.flame_offset(child, at, reach))
			_family.step_companion_heat(child, delta, field.point, field.power)
			view.draw_home(child)
		else:
			view.hide()
