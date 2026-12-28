extends Node3D

const Sounds := preload("res://data/GameAudio.tres")

const Campfire := preload("res://scripts/slime_forms/campfire.gd")
const Menu := preload("res://scripts/slime_forms/build_menu.gd")
const SIZE := {"campfire": 0.58, "gel_nest": 1.22, "storage_sac": 0.5,
	"bowl": 0.68, "nutrient_pool": 0.68, "mycelium_bed": 0.71, "spring_pad": 0.65, "nap_mat": 0.9}
const RANGE := 6.0
const NEST_HINT := "Build a gel nest first"

var garden: Node3D
var family: Node3D
var bag: Node3D
var placed: Array[Dictionary] = []
var menu := Menu.new()
var mini_map := preload("res://scripts/slime_forms/mini_map.gd").new()


func _ready() -> void:
	garden = get_parent()
	family = garden._colony
	bag = family.resources
	bag.discover_buildings = learn_recipes
	add_child(menu)
	mini_map.bag = bag
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	layer.add_child(mini_map)
	learn_recipes()


func learned(id: String) -> bool:
	return bag.visited.has("build/" + id)


func _built(id: String) -> bool:
	if id == "bowl" and (family.bowl_ready or placed.any(func(site): return site.id == "nutrient_pool")):
		return true
	return garden.installed.has(id) or placed.any(func(site): return site.id == id)


func _can_learn(id: String) -> bool:
	for kind in costs(id):
		if not bag.visited.has("item/" + kind):
			return false
	for need in garden._structures.get(id, {}).get("prerequisites", []):
		if not _built(need):
			return false
	return true


func learn_recipes() -> Array:
	var titles := []
	for i in Menu.IDS.size():
		var id: String = Menu.IDS[i]
		if not learned(id) and _can_learn(id):
			bag.visited["build/" + id] = true
			titles.append(Menu.TITLES[i])
	if not titles.is_empty():
		menu.refresh_recipes()
	return titles


func facility_built() -> void:
	var titles := learn_recipes()
	if not titles.is_empty():
		bag.pickup_card.present("", "", titles)


func restore_recipes() -> void:
	# Older saves may contain crafted materials without a pickup record.
	var stores := [bag.carried, bag.space_bag, garden.storage, family.outing.cargo]
	for site in placed:
		stores.append(site.storage)
	for items in stores:
		for item in items:
			if item != null:
				bag.visited["item/" + item.kind] = true
	for id in Menu.IDS:
		if _built(id) and not learned(id):
			bag.visited["build/" + id] = true
			for kind in costs(id):
				bag.visited["item/" + kind] = true
	learn_recipes()
	menu.refresh_recipes()


func ground(origin: Vector3, direction: Vector3) -> Vector3:
	var terrain: Node3D = bag.terrain
	for i in 240:
		var p := origin + direction * (i * 0.16)
		var y: float = terrain.height_at(p.x, p.z)
		if p.y <= y:
			var low := p - direction * 0.16
			for j in 7:
				var mid := low.lerp(p, 0.5)
				if mid.y > terrain.height_at(mid.x, mid.z):
					low = mid
				else:
					p = mid
			p.y = terrain.height_at(p.x, p.z)
			return p
	return Vector3.INF


func costs(id: String) -> Dictionary:
	if id == "campfire":
		return {}
	if id in ["spring_pad", "nap_mat"]:
		return {"gel": 1}
	if id == "bowl":
		return {"fired_shell": 1}
	return garden._structures[id].costs


func price(id: String) -> String:
	var required := costs(id)
	var lines := PackedStringArray()
	for kind in required:
		var count := 0
		for item in bag.carried:
			if item.kind == kind:
				count += 1
		lines.append("%s   %d / %d" % [tr(bag.item_label(kind)), count, required[kind]])
	return "No materials needed" if lines.is_empty() else "\n".join(lines)


func needs_nest(id: String) -> bool:
	return "gel_nest" in garden._structures.get(id, {}).get("prerequisites", []) and not lined()


func model(id: String) -> Node3D:
	if id in ["spring_pad", "nap_mat"]:
		return family.nursery.furniture(id)
	var root := Node3D.new()
	if id == "campfire":
		for part in family.campfire.get_children():
			if part is MeshInstance3D or part == family.campfire._logs:
				var copy: Node3D = part.duplicate()
				copy.show()
				root.add_child(copy)
	elif id == "bowl":
		var cup: Node3D = family._view._bowl.duplicate()
		root.add_child(cup)
		cup.position.y = 0.12
		cup.show()
		cup.get_child(-1).hide()
	else:
		var view: Node3D = garden._view
		var part: Node3D = {"gel_nest": view._nest, "storage_sac": view._sac,
			"nutrient_pool": view._pool, "mycelium_bed": view._bed}[id]
		for child in part.get_children():
			if not child is MeshInstance3D or child in view._contents:
				continue
			var copy: MeshInstance3D = child.duplicate()
			if id == "gel_nest":
				copy.position -= family._den
			elif id == "nutrient_pool":
				copy.position -= family._bowl - Vector3.UP * 0.12
				if child == view._liquid:
					copy.material_override = copy.material_override.duplicate()
					copy.hide()
			root.add_child(copy)
	return root


func nearest(ids: Array, point: Vector3, reach: float) -> Dictionary:
	var result := {}
	for site in placed:
		if site.id in ids and point.distance_to(site.at) <= reach:
			result = site
			reach = point.distance_to(site.at)
	return result


func _overlaps(a: Vector3, b: Vector3, distance: float) -> bool:
	return Vector2(a.x - b.x, a.z - b.z).length() < distance


func problem(id: String, point: Vector3) -> String:
	var center: Vector3 = family.player.body.body_center()
	if not point.is_finite() or center.distance_to(point) > RANGE:
		return "Move closer"
	if id in ["spring_pad", "nap_mat"] and point.distance_to(family._den) > RANGE:
		return "Build near the home den"
	var at := point
	var upgrade := {}
	if id == "nutrient_pool":
		upgrade = nearest(["bowl"], point, 0.65)
		if upgrade.is_empty():
			return "Aim at a placed bowl"
		at = upgrade.at
	var radius: float = SIZE[id]
	var terrain: Node3D = bag.terrain
	for i in 9:
		var edge := at if i == 8 else at + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 8) * radius
		var y: float = terrain.height_at(edge.x, edge.z)
		if y <= bag.water.level:
			return "Choose dry land"
		if absf(y - at.y) > 0.16:
			return "Find flatter ground"
	if _overlaps(at, center, radius + 0.55):
		return "Too close to you"
	for child in family.residents:
		if is_instance_valid(child) and _overlaps(at, child.global_position, radius + child._radius):
			return "Companion in the way"
	for site in placed:
		if not is_same(site, upgrade) and _overlaps(at, site.at, radius + SIZE[site.id]):
			return "Already occupied"
	if _overlaps(at, family.station.global_position, radius + 0.53):
		return "Leave space for facilities"
	if _overlaps(at, family._bowl, radius + 0.42) or _overlaps(at, family.campfire.global_position, radius + SIZE.campfire):
		return "Leave space for facilities"
	if _overlaps(at, family.get_parent().get_node("Kiln").global_position, radius + 0.7):
		return "Leave space for the kiln"
	if _overlaps(at, family._den, radius + 1.22):
		return "Leave space for the den"
	for plot in garden.crops.plots:
		if _overlaps(at, plot.at, radius + 0.54):
			return "Crops in the way"
	if _overlaps(at, garden._view._sac.global_position, radius + SIZE.storage_sac):
		return "Storage in the way"
	if _overlaps(at, garden._bed, radius + SIZE.mycelium_bed):
		return "Reserved for mushroom bed"
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.75
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform.origin = at + Vector3.UP * 0.56
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return "Obstacle in the way"
	if needs_nest(id):
		return NEST_HINT
	if id != "campfire" and bag.select_items(costs(id)).is_empty():
		return "Missing materials"
	return ""


func lined() -> bool:
	return garden.installed.has("gel_nest") or placed.any(func(site): return site.id == "gel_nest")


func place(id: String, point: Vector3) -> bool:
	if not SIZE.has(id) or not learned(id) or not problem(id, point).is_empty():
		return false
	if id != "campfire" and not bag.consume_items(bag.select_items(costs(id))):
		return false
	var site := {"id": id, "at": point, "storage": [], "nutrition": 0, "tint": Color.WHITE}
	if id == "nutrient_pool":
		site = nearest(["bowl"], point, 0.65)
		site.node.queue_free()
		site.id = id
	else:
		placed.append(site)
	create_node(site)
	facility_built()
	Sounds.play_at(self, "build", site.at)
	return true


func create_node(site: Dictionary, saved := {}) -> void:
	var id: String = site.id
	if id == "campfire":
		var fire := Campfire.new()
		add_child(fire)
		fire.setup(family, site.at)
		if saved.is_empty():
			fire.toggle()
		else:
			fire.restore(true, saved.lit)
		site.node = fire
	else:
		site.node = model(id)
		add_child(site.node)
		site.node.global_position = site.at
		if id == "mycelium_bed":
			site.plot = garden.crops.plant_plot(garden._structures[id], site.at, false, saved.get("plot", {}))
		if id in ["bowl", "nutrient_pool"]:
			show_food(site)


func show_food(site: Dictionary) -> void:
	if site.id == "bowl":
		var meal: MeshInstance3D = site.node.get_child(0).get_child(-1)
		meal.visible = site.nutrition > 0
		if meal.visible:
			preload("res://scripts/environment/survival_finish.gd").display(meal, site.mesh)
	else:
		var liquid: MeshInstance3D = site.node.get_child(0)
		liquid.visible = site.nutrition > 0
		liquid.scale = Vector3(0.34, 0.045 + 0.14 * site.nutrition / garden._structures.nutrient_pool.capacity, 0.34)
		preload("res://scripts/environment/survival_finish.gd").tint(liquid, site.tint)
	family.bowl_full = garden.nutrition > 0 or placed.any(func(s): return s.nutrition > 0)


func meal() -> Dictionary:
	for site in placed:
		if site.nutrition > 0:
			return site
	return {}
