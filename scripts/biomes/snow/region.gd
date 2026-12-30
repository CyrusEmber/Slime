extends Node3D

const WorldObject := preload("res://scripts/world/world_object.gd")

## The integrator supplies world-space samplers and steps only the play owner.
const Survey := preload("res://scripts/biomes/snow/survey.gd")
const Conifer := preload("res://assets/models/biomes/snow/conifer.gd")
const Actor := preload("res://scripts/biomes/snow/actor.gd")
var actors := {}
var pack: Array[Actor] = []
var trees: Array[Conifer] = []
var trail := {}
var playing := false
var tracks: MultiMeshInstance3D
var _meshes := {}


func populate(terrain_seed: int, routes: Dictionary, samples: Array, ground: Callable,
		query: Callable, play: bool) -> Dictionary:
	var planner := Survey.new()
	var result := planner.build(terrain_seed, routes, samples)
	mount_survey(planner, result, routes, ground, query, play)
	return result


func mount_survey(planner: Survey, result: Dictionary, routes: Dictionary,
		ground: Callable, query: Callable, play: bool) -> void:
	clear()
	playing = play
	for item in result.records:
		var id: String = item.species
		if item.kind == "trees":
			var tree := Conifer.new(id, item.variant, _meshes)
			tree.collision_layer = PhysicsLayers.SOLID_WORLD
			tree.transform = item.transform
			if not WorldObject.mount(self, tree, item):
				tree.free()
				continue
			trees.append(tree)
		else:
			var recipe := Survey.BIOME.actor_recipe(item, planner.roster[item.kind][id])
			var actor := Actor.new(id, recipe, _meshes)
			actor.transform = item.transform
			actor.ground = ground
			actor.query = query
			actor.trail = trail
			if id == "snow_wolf":
				var gait := actor.model.gait
				var providers := [{&"ground": ground.is_valid(), &"motion": id,
						&"skeleton": gait != null and gait.legs.size() == 4, &"foot_solver": gait != null}]
				var error := WorldObject.Capabilities.conflict(id, providers, WorldObject.Capabilities.FOOT_IK)
				if not error.is_empty():
					push_error(error)
					actor.free()
					continue
			if id == "snowball_spirit":
				actor.lane = routes.chute
			if id == "snow_wolf":
				actor.flank = -1 if pack.size() % 2 else 1
			if not WorldObject.mount(self, actor, item):
				actor.free()
				continue
			if id == "snow_wolf":
				pack.append(actor)
			if not actors.has(id):
				actors[id] = actor
	if actors.has("ibex"):
		_lay_tracks(routes.ascent)


func _lay_tracks(path: Array) -> void:
	var prints: Array[Transform3D] = []
	for i in range(1, path.size()):
		if path[i].surface != "snow" or path[i - 1].surface != "snow":
			continue
		var start: Vector3 = path[i - 1].at
		var step: Vector3 = path[i].at - start
		var across := step.cross(Vector3.UP).normalized()
		var basis := Basis(across, across.cross(step).normalized(), -step.normalized())
		for side: float in [-1.0, 1.0]:
			var center := start + step * (0.5 + side * 0.25) + across * side * 0.115
			for toe: float in [-1.0, 1.0]:
				var pose := basis.rotated(basis.y, -toe * 0.17)
				prints.append(Transform3D(pose, center + across * toe * 0.031 + basis.y * 0.006))
	var hoof := SphereMesh.new()
	hoof.radius = 0.026
	hoof.height = 0.018
	hoof.radial_segments = 8
	hoof.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("94adbf")
	hoof.material = mat
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = hoof
	instances.instance_count = prints.size()
	for i in prints.size():
		instances.set_instance_transform(i, prints[i].scaled_local(Vector3(1, 1, 2.6)))
	tracks = MultiMeshInstance3D.new()
	tracks.multimesh = instances
	tracks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(tracks)


func advance(delta: float) -> void:
	if not playing:
		return
	for wolf in pack:
		if wolf.query.call(wolf.position, wolf).get("flame", false):
			for member in pack:
				member.repel()
			break
	for child in get_children():
		if child is Actor or child is Conifer:
			child.advance(delta)


func snowfall() -> void:
	trail.clear()
	for tree in trees:
		tree.replenish()


func clear() -> void:
	playing = false
	for child in get_children():
		if child is Actor:
			child.interrupt()
		child.free()
	actors.clear()
	tracks = null
	pack.clear()
	trees.clear()
	trail.clear()
