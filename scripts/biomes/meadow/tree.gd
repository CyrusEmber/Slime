@tool
extends StaticBody3D

const Brush := preload("res://assets/models/biomes/meadow/brush.gd")
const Impacts := preload("res://scripts/slime_forms/tree_impacts.gd")
const Leaves := preload("res://scripts/slime_forms/loose_leaves.gd")
const YIELD := {"white_oak": "acorn", "apple": "apple", "silver_birch": "bark"}

var species: String
var attached: MeshInstance3D
var crown: MeshInstance3D
var _regrow := 0.0
var _shake := 0.0
var _gust := false
var _phase := 0.0


func setup(record: Dictionary, model: Dictionary, playable: bool) -> void:
	name = record.id
	species = record.species
	transform = record.transform
	_phase = posmod(hash(record.id), 628) * 0.01
	collision_layer = PhysicsLayers.SOLID_WORLD if playable else 0
	collision_mask = 0
	set_meta(&"surface_material", &"wood")
	Brush.mount(self, model.wood)
	crown = Brush.mount(self, model.leaves)
	attached = Brush.mount(self, model.fruit, model.socket)
	if playable:
		for support in model.supports:
			var contact := CollisionShape3D.new()
			contact.shape = support.shape
			add_child(contact)


func strike(speed: float, emit_item: Callable) -> bool:
	if speed < Impacts.MIN_SPEED or not attached.visible:
		return false
	var point := attached.to_global(attached.mesh.get_aabb().get_center())
	if not emit_item.call(YIELD[species], point, attached.mesh):
		return false
	attached.hide()
	_regrow = Impacts.RECOVERY
	_shake = 0.85
	return true


func advance(delta: float, wind: float, near: bool) -> void:
	if _regrow > 0.0:
		_regrow = maxf(0.0, _regrow - delta)
		attached.visible = _regrow == 0.0
	_shake = maxf(0.0, _shake - delta)
	if not near:
		return
	_phase += delta * (1.2 + wind * 0.24)
	var birch := species == "silver_birch"
	var sway := 0.0025 * minf(9.0, wind) * sin(_phase)
	crown.rotation.z = sway * (1.5 if birch else 0.7) + 0.052 * _shake * sin(_shake * 24)
	var gust := birch and wind > 4.0 and sin(_phase) > 0.91
	if gust and not _gust and RenderingServer.get_rendering_device():
		var leaves := Leaves.new()
		add_child(leaves)
		leaves.scatter(to_global(Vector3.UP * 4.3), Vector3.RIGHT, 0.36)
	_gust = gust
