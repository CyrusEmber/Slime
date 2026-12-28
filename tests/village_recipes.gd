extends RefCounted

## Keep geometry and placement records, never a live village or its materials.
const Village := preload("res://scripts/pcg/valley_village.gd")
const Recipe := preload("res://scripts/gen/capital_recipe.gd")

var records := {}
var hits := 0
var houses := 0


class PreparedVillage extends "res://scripts/pcg/valley_village.gd":
	var planting: Dictionary

	func _place_trees(library: RefCounted, lanes: Array) -> Array:
		# Seed, extent and building layout belong to one recipe. The final
		# canopy bounds are only available once the forest library is ready.
		var recipes := TreeSpacing.Batch.tree_recipes(library)
		var bounds := []
		for tree in trees:
			bounds.append(recipes.get_parts(tree.asset, tree.seed).back().mesh.get_aabb())
		if planting.get("bounds") != bounds:
			planting.sites = super(library, lanes)
			planting.bounds = bounds
		else:
			TreeSpacing.apply_sites(self, planting.sites)
		return planting.sites


class Buildings extends "res://scripts/pcg/settlement_buildings.gd":
	var templates: Dictionary

	func solid_chunks() -> Array[PackedVector3Array]:
		if not templates.has("contacts"):
			templates.contacts = super()
		return templates.contacts.duplicate(true)

	func attach(host: Node3D) -> void:
		if not templates.has("meshes"):
			templates.meshes = []
			for model in models:
				templates.meshes.append(model.build_geometry())
		for i in models.size():
			models[i].prepared_mesh = templates.meshes[i].duplicate()
		# Run room, glass and furniture binding against the current scene.
		super(host)


func build(site: Dictionary, pool: RefCounted = null) -> Village:
	var village := PreparedVillage.new()
	var buildings := Buildings.new()
	buildings.pool = pool
	village.buildings = buildings
	var key := [site.kind, site.seed, site.bounds.size]
	if not records.has(key):
		village.village(site, true)
		var data := Recipe._snapshot(village)
		data.fixed = village._fixed
		data.camera_pass = village._camera_pass
		data.walkways = village._walkways
		data.pickups = village.pickups
		data.piles = village.water_piles
		data.work = village.work_frame
		data.croft = village.croft_frame
		data.tree_pad = village._tree_pad
		if village._quarters:
			var room := village._quarters
			data.quarters = [village.buildings.models.find(room), room.entry, room.room.furniture]
		# Freeze before finish() adjusts planting, collision bins and joint indices.
		buildings.templates = {}
		village.planting = {}
		records[key] = {"recipe": var_to_bytes(data), "templates": buildings.templates,
				"planting": village.planting}
		return village

	buildings.templates = records[key].templates
	village.planting = records[key].planting
	if buildings.templates.has("meshes"):
		houses += buildings.templates.meshes.size()
	var data: Dictionary = bytes_to_var(records[key].recipe)
	village.pool = village.buildings.library()
	Recipe._restore(village, data)
	village._fixed = data.fixed
	village._camera_pass = data.camera_pass
	village._walkways.assign(data.walkways)
	village.pickups.assign(data.pickups)
	village.water_piles = data.piles
	village.work_frame = data.work
	village.croft_frame = data.croft
	village._tree_pad = data.tree_pad
	if data.has("quarters"):
		# The mill binds its night routes after the houses are attached.
		village._quarters = village.buildings.models[data.quarters[0]]
		village._quarters.entry = data.quarters[1]
		village._quarters.room = Village.Buildings.Room.new()
		village._quarters.room.furniture.assign(data.quarters[2])
	hits += 1
	return village
