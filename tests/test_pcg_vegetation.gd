extends SceneTree

const Entry := preload("res://scenes/pcg_test.tscn")
const Batch := preload("res://scripts/environment/mesh_batch.gd")
# The original mainland has a single shrub type and no meadow tiles.
const ORIGINAL := {"oak": 746, "pine": 660, "hedge": 1023, "thicket": 0,
		"grass": 10212, "fern": 598, "bloom": 2338, "reed": 1080}
# Seed 2485, after lane clearance and the hinterland capital sightline.
# Count the two shrub recipes separately. Grass excludes the tiled meadow.
const WILD := {"oak": 543, "pine": 586, "hedge": 494, "thicket": 455,
		"grass": 2231, "fern": 567, "bloom": 2791, "reed": 1264}

# Two city oaks and one courtyard oak have no clear site on the default map.
const TREES := {"Kingdom6": 41 - 3, "EmberLandmarks": 3, "wild": WILD.oak + WILD.pine, "Mill_7": 3,
		"Timber_8": 5, "Pottery_9": 3}

var _failed := false
var _species := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failed = true


func _run() -> void:
	seed(2485)
	var entry := Entry.instantiate()
	entry.playable = true
	change_scene_to_node(entry)
	await scene_changed
	await physics_frame
	await physics_frame
	var world = entry.pcg_plan.valley
	_check(entry.pcg_plan.world_seed == 2485 and world.terrain_seed == 2485, "Production world")
	var recipes := Batch.tree_recipes(entry._material_library)
	for species in ["oak", "pine"]:
		for i in 16:
			var trunk: Mesh = recipes.get_parts(species, i).front().mesh
			if _species.has(trunk):
				break
			_species[trunk] = species
	var extended: bool = world.mainland != null and "hinterland" in world.mainland
	_check_cover(entry.valley_region, WILD if extended else ORIGINAL)
	if extended:
		var districts := {}
		for host in entry.find_children("Trees", "Node3D", true, false):
			var path := str(entry.get_path_to(host)).split("/")
			var zone := path[0]
			if zone == "Valley":
				zone = "wild" if "Cover" in path else path[1]
			districts[zone] = districts.get(zone, 0) + host.find_children("*", "StaticBody3D", false, false).size()
		_check(districts == TREES, "Tree districts expected %s, got %s" % [TREES, districts])
	print("PASS_PCG_VEGETATION=", not _failed)
	unload_current_scene()
	await process_frame
	quit(1 if _failed else 0)


func _check_cover(region: Node3D, expected: Dictionary) -> void:
	# Compare installed instances against the post-placement ledger per cell.
	# A dropped batch in one cell must not cancel a duplicate in another.
	var totals := {}
	for key: Vector2i in region.cells:
		var host: Node3D = region.cells[key].get_node_or_null("Cover")
		if not host:
			continue
		var planned: Dictionary = host.get_meta("counts")
		var actual := {}
		for child in host.get_children():
			if child is MultiMeshInstance3D:
				var id := str(child.name).to_lower()
				if id in expected:
					actual[id] = actual.get(id, 0) + child.multimesh.instance_count
		var trees := host.get_node_or_null("Trees")
		if trees:
			for child in trees.get_children():
				if child is MultiMeshInstance3D and child.multimesh.mesh in _species:
					var id: String = _species[child.multimesh.mesh]
					actual[id] = actual.get(id, 0) + child.multimesh.instance_count
		for id: String in expected:
			var count: int = actual.get(id, 0)
			_check(count == planned.get(id, 0), "Cell %s %s planned %d, installed %d" % [
					key, id, planned.get(id, 0), count])
			totals[id] = totals.get(id, 0) + count
	print("VEGETATION wild=", totals)
	for id: String in expected:
		_check(totals.get(id, 0) == expected[id], "Wild %s expected %d, got %d" % [
				id, expected[id], totals.get(id, 0)])
