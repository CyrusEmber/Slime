extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")
const Activity := preload("res://scripts/activity/runtime.gd")

## One generated owner per loaded region. The integrator arbitrates rows before mounting.
const Survey := preload("res://scripts/biomes/forest/survey.gd")
const ForestTree := preload("res://assets/models/biomes/forest/tree.gd")
const Actor := preload("res://scripts/biomes/forest/actor.gd")
const Nut := Actor.Nut

signal contact(actor: Actor, action: String, target: Node)

var instances := {}
var actors: Array[Actor] = []
var trees: Array[ForestTree] = []
var nuts: Array[Nut] = []
var _sense: Callable
var _roster: Activity.Animals
var _player: Node
var _idle := false


func mount(rows: Array, meshes: Dictionary, ground: Callable, sense := Callable(), player: Node = null) -> void:
	var survey := Survey.new()
	_sense = sense
	set_physics_process(sense.is_valid())
	for row: Dictionary in rows:
		if row.biome != "forest" or not row.reason.is_empty() or instances.has(row.key):
			continue
		var instance: PhysicsBody3D
		if row.layer == "tree":
			var tree := ForestTree.new()
			tree.build(row.species, row.variant, row.ravine, meshes)
			instance = tree
		else:
			var actor := Actor.new()
			var recipe := Survey.BIOME.actor_recipe(row, survey.recipe(row.species))
			actor.build(row.species, recipe, row.key.hash(), meshes, ground)
			actor.contact.connect(_contact.bind(actor))
			instance = actor
		instance.collision_layer = PhysicsLayers.SOLID_WORLD
		if not WorldObject.mount(self, instance, row):
			instance.free()
			continue
		if instance is ForestTree:
			trees.append(instance)
			nuts.append_array(instance.fruit)
		else:
			actors.append(instance)
		instance.global_transform = row.transform
		instances[row.key] = instance
	_player = player
	if is_inside_tree():
		_register_animals()
	preload("res://scripts/environment/survival_finish.gd").mark_batch(self)


func _enter_tree() -> void:
	_register_animals()


func _register_animals() -> void:
	if _roster:
		_roster.release()
		_roster = null
	if _sense.is_valid() and not actors.is_empty():
		_roster = Activity.register_ranges(self, actors, false)


func _exit_tree() -> void:
	if _roster:
		_roster.release()
		_roster = null
	_idle = false


func _contact(action: String, target: Node, actor: Actor) -> void:
	contact.emit(actor, action, target)


func _physics_process(delta: float) -> void:
	if not _sense.is_valid():
		return
	if _idle and _roster and _roster.use_ranges and is_instance_valid(_player) and is_instance_valid(_player.body):
		if _roster.all_asleep(actors, _player.body.body_center()):
			return
	_idle = true
	for actor in actors:
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion():
			continue
		var inputs: Dictionary = _sense.call(actor)
		if inputs.get("dormant", false):
			if actor.visible:
				actor.interrupt()
				actor.hide()
			continue
		_idle = false
		actor.show()
		if actor.species == "red_squirrel":
			inputs = inputs.duplicate()
			var nearest := 4.0
			for item in nuts:
				if not is_instance_valid(item) or item.state != Nut.State.LOOSE or item.protected_item:
					continue
				var distance := actor.global_position.distance_to(item.global_position)
				if distance < nearest:
					nearest = distance
					inputs.nut = item
		actor.step(delta, inputs)


func discover(at: Vector3) -> Nut:
	for item in nuts:
		if is_instance_valid(item) and item.uncover(at):
			return item
	return null
