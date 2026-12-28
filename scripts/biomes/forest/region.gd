extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")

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


func mount(rows: Array, meshes: Dictionary, ground: Callable, sense := Callable()) -> void:
	var survey := Survey.new()
	_sense = sense
	set_physics_process(sense.is_valid())
	for row: Dictionary in rows:
		if row.biome != "forest" or not row.reason.is_empty() or instances.has(row.key):
			continue
		var instance: Node3D
		if row.layer == "tree":
			var tree := ForestTree.new()
			tree.build(row.species, row.variant, row.ravine, meshes)
			trees.append(tree)
			nuts.append_array(tree.fruit)
			instance = tree
		else:
			var actor := Actor.new()
			var recipe := Survey.BIOME.actor_recipe(row, survey.recipe(row.species))
			actor.build(row.species, recipe, row.key.hash(), meshes, ground)
			actor.contact.connect(_contact.bind(actor))
			actors.append(actor)
			instance = actor
		WorldObject.mount(self, instance, row)
		instance.global_transform = row.transform
		instances[row.key] = instance


func _contact(action: String, target: Node, actor: Actor) -> void:
	contact.emit(actor, action, target)


func _physics_process(delta: float) -> void:
	if not _sense.is_valid():
		return
	for actor in actors:
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor.is_queued_for_deletion():
			continue
		var inputs: Dictionary = _sense.call(actor)
		if inputs.get("dormant", false):
			if actor.visible:
				actor.interrupt()
				actor.hide()
			continue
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
