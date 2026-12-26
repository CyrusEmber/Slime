extends SceneTree

## Exercise the installed world, including the cached city, collision bodies and
## real tree variants. The dummy renderer does not retain MultiMesh transforms.
const Entry := preload("res://scenes/pcg_test.tscn")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Batch := preload("res://scripts/environment/mesh_batch.gd")
# PCG entry, seed 2485, after five-zone habitat selection and capital clearance.
# Only the tiled meadow supplies grass.
const WILD := {"oak": 294, "pine": 612, "willow": 31, "shore_pine": 154, "hedge": 494, "thicket": 455,
		"fern": 810, "bloom": 1371, "reed": 1442}
# Two city oaks and one courtyard oak have no clear site on the default map.
const TREES := {"Kingdom6": 41 - 3, "EmberLandmarks": 3,
		"wild": WILD.oak + WILD.pine + WILD.willow + WILD.shore_pine, "Mill_7": 3,
		"Timber_8": 5, "Pottery_9": 3}

# Seed 2485 on the original mainland relief.
const MAINLAND := {"oak": 368, "pine": 639, "willow": 46, "shore_pine": 141, "hedge": 505,
		"thicket": 457, "fern": 783, "bloom": 1261, "reed": 1263}

var _failed := false
var _island: Node3D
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
	const Rules := preload("res://scripts/gen/poi_regions.gd")
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "load world")
	var draft := plan.draft()
	draft.valley.mode = "mainland"
	_check(plan.parse(draft), "mainland vegetation fixture")
	entry.pcg_plan = plan
	entry.playable = true
	change_scene_to_node(entry)
	await scene_changed
	_island = entry
	await physics_frame
	await physics_frame
	var world = entry.pcg_plan.valley
	_check(entry.pcg_plan.world_seed == 2485 and world.terrain_seed == 2485
			and world.mainland != null, "Production world")
	var recipes := Batch.tree_recipes(entry._material_library)
	for species in Cover.TREES + ["cypress"]:
		for i in 16:
			var trunk: Mesh = recipes.get_parts(species, i).front().mesh
			if _species.has(trunk):
				break
			_species[trunk] = species
	var extended: bool = "hinterland" in world.mainland
	_check_cover(entry.valley_region, WILD if extended else MAINLAND)
	if extended:
		var districts := {}
		for host in entry.find_children("Trees", "Node3D", true, false):
			var path := str(entry.get_path_to(host)).split("/")
			var zone := path[0]
			if zone == "Valley":
				zone = "wild" if "Cover" in path else path[1]
			districts[zone] = districts.get(zone, 0) + host.find_children("*", "StaticBody3D", false, false).size()
		_check(districts == TREES, "Tree districts expected %s, got %s" % [TREES, districts])
	_check_chapel_meadow(entry.valley_region)
	_check_meadow_edges(entry.valley_region)
	_check_forage(entry.valley_region)
	print("PASS_PCG_VEGETATION=", not _failed)
	unload_current_scene()
	await process_frame
	quit(1 if _failed else 0)


func _check_chapel_meadow(region: Node3D) -> void:
	var world = region.world
	# Seed 2485, the seaward grass strip beyond the paved chapel approach.
	var shoulder := Vector2(-85.2, 285.2)
	var bounds := Cover.Plan.cell_bounds(Cover.Plan.cell_at(shoulder))
	var masks: Array[Dictionary] = region.cover._masks(_island.pcg_plan, bounds)
	_check(world.reserved(shoulder) and Cover._excluded(shoulder, "oak", masks),
			"chapel yard remains reserved for large plants")
	_check(Cover._meadow_sample(world, shoulder, masks).a > 0.0, "short grass reaches the chapel verge")
	for at in [Vector2(-88.4, 286.8), Vector2(-99.6, 286.8)]:
		var cell := Cover.Plan.cell_bounds(Cover.Plan.cell_at(at))
		masks = region.cover._masks(_island.pcg_plan, cell)
		_check(Cover._meadow_sample(world, at, masks).a == 0.0, "chapel entrance and floor stay clear")


func _check_meadow_edges(region: Node3D) -> void:
	var world = region.world
	for site in world.sites:
		var yard: Rect2 = site.bounds.grow(1.0)
		var masks: Array[Dictionary] = region.cover._masks(_island.pcg_plan, yard)
		_check(Cover._meadow_sample(world, site.at, masks).a == 0, site.kind + " work area clear")
		if site.kind == "ruins":
			continue
		# A road may occupy a whole side, as it does north of the mill.
		var step := float(Cover.MEADOW_TILE) / Cover.MEADOW_STEPS
		var verge := 0
		for x in range(floori(yard.position.x / step), ceili(yard.end.x / step)):
			for z in range(floori(yard.position.y / step), ceili(yard.end.y / step)):
				var at := (Vector2(x, z) + Vector2.ONE * 0.5) * step
				if yard.has_point(at) and not site.bounds.has_point(at):
					if Cover._meadow_sample(world, at, masks).a > 0:
						verge += 1
		_check(verge > 0, site.kind + " grass reaches the yard margin")
		if site.has("pier"):
			var pier_masks: Array[Dictionary] = region.cover._masks(_island.pcg_plan, site.pier)
			var ramp: Vector2 = site.at + Vector2.DOWN * 12.0
			_check(Cover._excluded(ramp, "grass", pier_masks)
					and not Cover._excluded(ramp + Vector2.RIGHT * 4, "grass", pier_masks),
					"harbour ramp keeps the bank open to grass")
	for post in world.routes.posts:
		var cell := Cover.Plan.cell_bounds(Cover.Plan.cell_at(post.at))
		var masks: Array[Dictionary] = region.cover._masks(_island.pcg_plan, cell)
		_check(Cover._excluded(post.at, "grass", masks)
				and not Cover._excluded(post.at + post.dir, "grass", masks),
				"grass reaches the signpost base")
		_check(Cover._meadow_sample(world, post.road, masks).a == 0, "road stays clear")
	var start: Vector2 = world.routes.spring
	var end: Vector2 = world.routes.jetty
	var bank: Array[Dictionary] = region.cover._masks(_island.pcg_plan, Rect2(start, Vector2.ZERO).grow(4))
	var side := start + start.direction_to(end).orthogonal() * 3
	_check(Cover._excluded(start.lerp(end, 0.3), "grass", bank)
			and Cover._excluded(side, "oak", bank) and not Cover._excluded(side, "grass", bank),
			"jetty deck follows its axis while tall plants clear the bank")


func _check_forage(region: Node3D) -> void:
	var plots: Dictionary = region.cover.harvest
	var counts := {}
	var field = region.world.field
	var coastal := 0
	for at: Vector2 in plots:
		var source: String = plots[at]
		counts[source] = counts.get(source, 0) + 1
		if source == "fungi":
			_check(region.cover.under_crown(region.cells, at), "Exposed fungus at %s" % at)
		elif source == "oil_fruit":
			_check(field.height(at) - field.water_level > 1.1, "Oil fruit on a low bank")
			if field.ocean_margin(at) < 34.0:
				coastal += 1
	print("VEGETATION forage=", counts)
	_check(counts.get("oil_fruit", 0) == 2 and coastal == 1, "One coastal and one inland oil plant")
	_check(counts.get("chia", 0) > 2 and counts.get("fungi", 0) > 0, "Wet bank and woodland forage")


func _check_cover(region: Node3D, expected: Dictionary) -> void:
	_check(not region.cover._recipes.has("grass"), "no standalone grass recipe")
	# Compare installed instances against the post-placement ledger per cell.
	# A dropped batch in one cell must not cancel a duplicate in another.
	var totals := {}
	for key: Vector2i in region.cells:
		var host: Node3D = region.cells[key].get_node_or_null("Cover")
		if not host:
			continue
		var planned: Dictionary = host.get_meta("counts")
		_check(not planned.has("grass") and not host.has_node("Grass"), "no independent grass in %s" % key)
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
