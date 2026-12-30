extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")
const Activity := preload("res://scripts/activity/runtime.gd")

## Mount under a world-space generated owner. Preview mounts the same records
## without advancing actors. The play integrator supplies live contacts.
const Schedule := preload("res://scripts/activity/schedule.gd")
const Survey := preload("res://scripts/biomes/wetland/survey.gd")
const Trees := preload("res://assets/models/biomes/wetland/trees.gd")
const Encounter := preload("res://scripts/biomes/wetland/encounter.gd")
const Parts := Trees.Parts
const COAT_KG := 0.75
var encounters: Dictionary = {}
var _roster: Activity.Animals
var _members: Array[Encounter] = []
var _idle := false
var coating: Node3D
var _apply_load: Callable
var _cargo: Callable
var _player: Node
var _physics: Node
var _washed := false
var _last_cargo := 0.0


func mount(records: Dictionary, height: Callable, clear: Callable, play: bool) -> void:
	var roster := Survey.new().roster
	for record in records.trees:
		var tree := Trees.new()
		tree.collision_layer = PhysicsLayers.SOLID_WORLD
		tree.transform = record.transform
		tree.grow(record.species, roster.trees[record.species].variants.find(record.variant))
		if not WorldObject.mount(self, tree, record):
			tree.free()
			continue
		tree.set_process(play)
	for patch in records.cover:
		var cover := Trees.cover(patch.kind)
		cover.position = patch.at
		add_child(cover)
	for home in records.homes:
		var encounter := Encounter.new()
		if not WorldObject.mount(self, encounter, home):
			encounter.free()
			continue
		var recipe: Dictionary = roster.animals.get(home.species, roster.monsters.get(home.species))
		encounter.setup(home, Survey.BIOME.actor_recipe(home, recipe), height, clear)
		if play:
			encounters[home.id] = encounter
	if play and not encounters.is_empty():
		_members.assign(encounters.values())
		if is_inside_tree():
			_register_animals()
	preload("res://scripts/environment/survival_finish.gd").mark_batch(self)


func bind_load(cargo: Callable, apply_load: Callable) -> void:
	wash()
	_cargo = cargo
	_apply_load = apply_load


func coat() -> bool:
	if coating or _washed or not _apply_load.is_valid() or not _cargo.is_valid():
		return false
	coating = Parts.joint(self, "silt", Vector3.ZERO)
	for i in 11:
		var offset := Vector3.FORWARD.rotated(Vector3.UP, i * 2.4) * 0.91
		offset.y = sin(i * 1.6) * 0.37
		Parts.shape(coating, offset, Vector3(0.69, 0.64, 0.51), Parts.MUD).rotation.y = i * 2.4
	preload("res://scripts/environment/survival_finish.gd").mark_batch(coating)
	_last_cargo = _cargo.call()
	_apply_load.call(_last_cargo + COAT_KG)
	return true


func wash() -> void:
	if not coating:
		return
	coating.free()
	coating = null
	if _apply_load.is_valid() and _cargo.is_valid():
		_apply_load.call(_cargo.call())


func _enter_tree() -> void:
	if not _members.is_empty():
		_register_animals()


func _register_animals() -> void:
	if _roster:
		_roster.release()
	_roster = Activity.register_ranges(self, _members, true)


func _exit_tree() -> void:
	wash()
	if _roster:
		_roster.release()
		_roster = null
	_idle = false


func attach_player(player: Node, inventory: Node) -> void:
	_player = player
	bind_load(func(): return inventory.inventory_summary().mass_kg, player.apply_load)


func _mass() -> float:
	if _physics is RigidBody3D:
		return _physics.mass
	return _physics.total_mass + _cargo.call() + (COAT_KG if coating else 0.0)


func _pull(speed: Vector3, delta: float) -> void:
	var current: Vector3 = _player.body.body_velocity()
	var axis := speed.normalized()
	var change := clampf(speed.length() - current.dot(axis), 0, delta * 16.0)
	_physics.apply_central_impulse(axis * change * _mass())


func step(delta: float, flowing_water: bool, retreat: bool, sticks: Array, temperature: Callable) -> void:
	var body: Node3D = _player.body
	_physics = body if body is RigidBody3D else body.get_node_or_null("Slime")
	if not _physics:
		return
	var center: Vector3 = body.body_center()
	_washed = flowing_water
	if flowing_water:
		wash()
	var visitor := {"center": center, "mass": _mass(), "pull": _pull, "coat": coat, "retreat": retreat}
	if not (_idle and _roster and _roster.use_ranges and _roster.all_asleep(_members, center)):
		_advance_encounters(center, visitor, delta, sticks, temperature)
	if coating:
		coating.position = center
		coating.scale = Vector3.ONE * body.body_extent(Vector3.RIGHT)
		var mass: float = _cargo.call()
		if _last_cargo != mass:
			_last_cargo = mass
			_apply_load.call(mass + COAT_KG)


func _advance_encounters(center: Vector3, visitor: Dictionary,
		delta: float, sticks: Array, temperature: Callable) -> void:
	_idle = true
	for encounter in _members:
		if not is_instance_valid(encounter) or not encounter.is_inside_tree() or encounter.is_queued_for_deletion():
			continue
		if encounter.actor.position.distance_squared_to(center) > Schedule.FAR_SQ:
			if encounter.visible:
				encounter.interrupt()
				encounter.hide()
			continue
		_idle = false
		encounter.show()
		# Read at the action point. Earlier encounters can change the visitor.
		var species: String = encounter.home.species
		if species == "frog" or species == "mud_creature":
			var state: Dictionary = temperature.call(encounter.actor.position)
			visitor.hot = state.hot
			visitor.ice = state.ice
		encounter.advance(delta, visitor, sticks)
