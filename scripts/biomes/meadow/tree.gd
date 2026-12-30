@tool
extends StaticBody3D

const Brush := preload("res://assets/models/biomes/meadow/brush.gd")
const Impacts := preload("res://scripts/slime_forms/tree_impacts.gd")
const Leaves := preload("res://scripts/slime_forms/loose_leaves.gd")
const YIELD := {"white_oak": "acorn", "apple": "apple", "silver_birch": "bark"}

var species: String
var attached: MeshInstance3D
var crown: MeshInstance3D
var _growth: SlimeECS
var entity := 0
var _gust := false
var _birch := false
var _phase := 0.0


func setup(record: Dictionary, model: Dictionary, playable: bool) -> void:
	name = record.id
	species = record.species
	_birch = species == "silver_birch"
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


func bind_growth(store: SlimeECS, handle: int) -> void:
	_growth = store
	entity = handle
	attached.visible = _growth.read(entity, &"regrow") == 0.0


func strike(speed: float, emit_item: Callable) -> bool:
	if speed < Impacts.MIN_SPEED or not _growth or _growth.read(entity, &"regrow") != 0.0:
		return false
	# Reserve before invoking a potentially reentrant inventory callback.
	if not _growth.write(entity, &"regrow", Impacts.RECOVERY):
		return false
	var point := attached.to_global(attached.mesh.get_aabb().get_center())
	if not emit_item.call(YIELD[species], point, attached.mesh):
		_growth.write(entity, &"regrow", 0.0)
		return false
	attached.hide()
	_growth.write(entity, &"tree_shake", 0.85)
	return true


func advance(delta: float, wind: float, near: bool) -> void:
	# Isolated single-tree stepping. The region advances all clocks in one native pass.
	if _growth:
		var remaining: float = _growth.read(entity, &"regrow")
		if remaining > 0.0:
			remaining = maxf(0.0, remaining - delta)
			_growth.write(entity, &"regrow", remaining)
			attached.visible = remaining == 0.0
	advance_pose(delta, wind, near)


func advance_pose(delta: float, wind: float, near: bool) -> void:
	var shake := 0.0
	if _growth:
		shake = maxf(0.0, float(_growth.read(entity, &"tree_shake")) - delta)
		_growth.write(entity, &"tree_shake", shake)
	if near:
		present(delta * (1.2 + wind * 0.24), 0.0025 * minf(9.0, wind), wind > 4.0, shake)


func present(phase_step: float, amplitude: float, windy: bool, shake: float) -> void:
	_phase += phase_step
	var wave := sin(_phase)
	var tilt := amplitude * wave * (1.5 if _birch else 0.7)
	if shake > 0.0:
		tilt += 0.052 * shake * sin(shake * 24)
	crown.rotation.z = tilt
	var gust := _birch and windy and wave > 0.91
	if gust and not _gust and RenderingServer.get_rendering_device():
		var leaves := Leaves.new()
		add_child(leaves)
		leaves.scatter(to_global(Vector3.UP * 4.3), Vector3.RIGHT, 0.36)
	_gust = gust
