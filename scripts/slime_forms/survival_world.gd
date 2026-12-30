extends RefCounted

## One loose-item table per checkpoint. Farms, workshops and the mill reference
## its row numbers. Runtime instance IDs never cross the save boundary.
const Impacts := preload("res://scripts/slime_forms/tree_impacts.gd")
const Weather := preload("res://scripts/slime_forms/saved_weather.gd")
const Outpost := preload("res://scripts/gen/island_outpost.gd")
var course: Node3D
var island: Node3D
var bag: Node3D
var crops: RefCounted
var family: Node3D
var _places := {}
var _camps := {}
var _plots := {}
var _smithy: Node
var _depths: Node


func _init(route: Node3D) -> void:
	course = route
	island = course.get_parent()
	bag = course.resources
	family = course.colony
	crops = family.garden.crops
	if island.valley_region:
		for id in island.valley_region.places:
			_places[str(id)] = island.valley_region.places[id]
	for node in course.get_children():
		if node is Outpost:
			_camps[_key(node.global_position)] = node
	for plot in crops.plots:
		if not plot.cultivated:
			_plots[plot.identity] = plot
	if family.kingdom:
		_smithy = family.kingdom.get_node_or_null("Smithy")
		_depths = family.kingdom.encounters


static func _key(at: Vector3) -> String:
	return "/%.3f/%.3f/%.3f" % [at.x, at.y, at.z]


static func _xyz(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


func _excluded() -> Dictionary:
	var skip := {}
	for item in [family.foraging.fruit, family.foraging.reserve, course.get_node("Kiln")._finished]:
		if is_instance_valid(item) and item in bag.loose:
			skip[item] = true
	for plot in crops.plots:
		if plot.cultivated:
			for item in plot.items:
				if is_instance_valid(item) and item.freeze:
					skip[item] = true
	return skip


func _biomes() -> Node:
	if island.valley_region and island.valley_region.biomes:
		return island.valley_region.biomes
	return null


func capture() -> Dictionary:
	var biomes := _biomes()
	var loose := []
	var index := {}
	var skip := _excluded()
	for item in bag.loose:
		if skip.has(item) or item.is_queued_for_deletion():
			continue
		index[item] = loose.size()
		var row := {"kind": item.kind, "at": _xyz(item.position), "fixed": item.freeze, "object_key": item.object_key,
				"pending": item.delivery_pending, "culture": item.mill_culture, "wet": item.wet_time}
		if item.kind == "wood":
			row.branch = item.has_meta(&"outdoor_wood")
		if item.freeze:
			row.offset = _xyz(item.get_child(1).position)
		else:
			row.velocity = _xyz(item.linear_velocity)
			row.spin = _xyz(item.angular_velocity)
		loose.append(row)
	var plots := {}
	for key in _plots:
		var plot: RefCounted = _plots[key]
		var items := []
		for item in plot.items:
			if is_instance_valid(item) and item.freeze and index.has(item):
				items.append(index[item])
		var picked: bool = items.is_empty() and not plot.items.is_empty()
		plots[key] = {"items": items, "wait": plot.period if picked else plot.wait}
	var camps := {}
	for key in _camps:
		var camp: Node = _camps[key]
		var people := []
		for person in camp.people:
			var body: Node3D = person.body
			people.append({"at": _xyz(body.position), "hp": body.health, "rest": body.rest,
					"patrol": person.index, "laps": person.laps})
		camps[key] = {"people": people, "plans": camp.plans_available, "cooldown": camp._cooldown}
	var meals := []
	for item in family.leftovers:
		if is_instance_valid(item) and index.has(item):
			meals.append(index[item])
	return {
		"loose": loose, "outdoor_wood": true, "plots": plots, "quota": crops.quotas.map(func(q): return q.wait),
		"branches": course.tree_impacts.remaining(),
		"meadow_growth": biomes.meadow.remaining() if biomes else {},
		"volcano_spent": biomes.volcano.spent_keys() if biomes and biomes.volcano else {},
		"visited": bag.visited.keys(), "opening": island.opening.responded,
		"weather": Weather.capture(island.weather), "camps": camps, "sites": _sites(index),
		"look": [course.camera._orbit_yaw, course.camera._orbit_pitch],
		"checkpoint": _xyz(course.player_state.checkpoint), "meals": meals,
		"dinner": family.dinner_cargo.size(), "smithy": _smithy.firing_state() if _smithy else 0.0,
		"drain": _depths != null and _depths.cleared.has("drain"),
	}


func _sites(index: Dictionary) -> Dictionary:
	var sites := {}
	var region: Node = island.valley_region
	if not region:
		return sites
	for site in region.places:
		var id := str(site)
		var host: Node = region.places[site]
		var mill := host.get_node_or_null("Threshing")
		var craft := host.get_node_or_null("Workshop")
		if mill:
			var croft := host.get_node("Croft")
			var stock := {}
			for kind in croft.supplies:
				stock[kind] = [index.get(croft.supplies[kind], -1), croft._restock[kind]]
			sites[id] = {"kind": "mill", "stock": stock, "travel": mill.travel,
					"rest": mill.rest, "grinding": mill.grinding, "item": index.get(mill._harvest, -1)}
		elif craft:
			sites[id] = {"kind": craft.kind, "progress": craft.progress, "remaining": craft.remaining,
					"away": craft.away, "spent": craft.spent, "item": index.get(craft.reward, -1)}
	# Worker nodes can leave the scene even between save and restore. Use the
	# same schema and the same loose-item row table as a resident worker.
	if region.production:
		for site in region.production._pending:
			var job: RefCounted = region.production.detached(site)
			if not job:
				continue
			var state: Dictionary = job.state
			if job.kind == "mill":
				var stock := {}
				for kind in state.stock:
					var pair: Array = state.stock[kind]
					stock[kind] = [index.get(pair[0], -1), pair[1]]
				sites[str(site)] = {"kind": "mill", "stock": stock, "travel": state.travel,
						"rest": state.rest, "grinding": job.left, "item": index.get(state.harvest, -1)}
			else:
				sites[str(site)] = {"kind": job.kind, "progress": state.progress, "remaining": job.left,
						"away": state.away, "spent": state.spent, "item": index.get(job.item, -1)}
	return sites


static func _numbers(row: Variant, count: int) -> bool:
	if not row is Array or row.size() != count:
		return false
	for value in row:
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(value) or absf(value) > 1000000:
			return false
	return true


static func _index(value: Variant, size: int, optional := false) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value == int(value) \
			and value >= (-1 if optional else 0) and value < size


func valid(data: Variant) -> bool:
	if not data is Dictionary or not data.get("loose") is Array or not data.get("plots") is Dictionary \
			or not data.get("outdoor_wood", false) is bool \
			or not data.get("sites") is Dictionary or not data.get("camps") is Dictionary \
			or not data.get("visited") is Array or not data.get("opening") is bool \
			or not data.get("drain") is bool or not data.get("meals") is Array \
			or not _index(data.get("dinner"), 3) or not _numbers([data.get("smithy")], 1) \
			or not _numbers(data.get("look"), 2) or not _numbers(data.get("checkpoint"), 3) \
			or not _numbers(data.get("quota"), crops.quotas.size()) or not Weather.valid(island.weather, data.get("weather")):
		return false
	if not data.get("volcano_spent", {}) is Dictionary:
		return false
	var biomes := _biomes()
	for key in data.get("volcano_spent", {}):
		if not key is String or key.is_empty() or not data.volcano_spent[key] is bool or not data.volcano_spent[key]:
			return false
		if not biomes or not biomes.volcano or not biomes.volcano.trees.has(key):
			return false
	if not data.get("meadow_growth", {}) is Dictionary:
		return false
	for key in data.get("meadow_growth", {}):
		var wait: Variant = data.meadow_growth[key]
		if not key is String or key.is_empty() or not _numbers([wait], 1) or wait < 0 or wait > Impacts.RECOVERY:
			return false
	if not data.get("branches", {}) is Dictionary:
		return false
	for key in data.get("branches", {}):
		if not key is String or not _numbers([data.branches[key]], 1) or data.branches[key] < 0:
			return false
	for key in data.visited:
		if not key is String:
			return false
	var count: int = data.loose.size()
	for row in data.loose:
		if not row is Dictionary or not row.get("object_key", "") is String or not bag.settings.types.has(row.get("kind")) \
				or not _numbers(row.get("at"), 3) or not _numbers([row.get("wet")], 1) \
				or not row.get("fixed") is bool or not row.get("culture") is bool or not row.get("pending") is bool:
			return false
		if row.has("branch") and (row.kind != "wood" or not row.branch is bool):
			return false
		if row.fixed:
			if not _numbers(row.get("offset"), 3):
				return false
		elif not _numbers(row.get("spin"), 3) or not _numbers(row.get("velocity"), 3):
			return false
	var owned := {}
	for key in data.plots:
		var row: Variant = data.plots[key]
		if not row is Dictionary or not row.get("items") is Array or not _numbers([row.get("wait")], 1):
			return false
		for i in row.items:
			if not _index(i, count) or owned.has(i) or not data.loose[int(i)].fixed:
				return false
			owned[i] = true
	for i in data.meals:
		if not _index(i, count) or data.loose[int(i)].kind != family.catalog.oil_reaction.item_id:
			return false
	for key in data.camps:
		var row: Variant = data.camps[key]
		if not row is Dictionary or not row.get("plans") is bool or not row.get("people") is Array \
				or not _numbers([row.get("cooldown")], 1):
			return false
		if not _camps.has(key):
			continue
		var people: Array = _camps[key].people
		if row.people.size() != people.size():
			return false
		for i in people.size():
			var actor: Variant = row.people[i]
			if not actor is Dictionary or not _numbers(actor.get("at"), 3) \
					or not _numbers([actor.get("hp"), actor.get("rest"), actor.get("laps")], 3) \
					or not _index(actor.get("patrol"), people[i].path.size()):
				return false
	return _valid_sites(data.sites, count)


func _valid_sites(sites: Dictionary, count: int) -> bool:
	for id in sites:
		var row: Variant = sites[id]
		if not row is Dictionary or not _index(row.get("item"), count, true) or not row.get("kind") is String:
			return false
		if row.kind == "mill":
			if not _numbers([row.get("travel"), row.get("rest"), row.get("grinding")], 3) \
					or not row.get("stock") is Dictionary:
				return false
			for pair in row.stock.values():
				if not _numbers(pair, 2) or not _index(pair[0], count, true):
					return false
		elif not row.get("spent") is bool or not _numbers(
				[row.get("progress"), row.get("remaining"), row.get("away")], 3):
			return false
	return true


func restore(data: Dictionary) -> void:
	var player: Node3D = course.player_state
	player.checkpoint = course._vector(data.checkpoint)
	course.camera.reset_orbit()
	course.camera._orbit_yaw = data.look[0]
	course.camera._orbit_pitch = data.look[1]
	island.opening.responded = data.opening
	course.tree_impacts.restore(data.get("branches", {}))
	var biomes := _biomes()
	if biomes:
		biomes.meadow.restore_growth(data.get("meadow_growth", {}))
		if biomes.volcano:
			biomes.volcano.restore_spent(data.get("volcano_spent", {}))
	for key in data.visited:
		bag.visited[key] = true
	Weather.restore(island.weather, data.weather)
	var loose := _restore_loose(data.loose, not data.get("outdoor_wood", false))
	for key in _plots:
		var plot: RefCounted = _plots[key]
		plot.items.clear()
		var row: Dictionary = data.plots.get(key, {"items": [], "wait": 0.0})
		for i in row.items:
			plot.items.append(loose[int(i)])
		plot.duration = plot.period
		plot.wait = row.wait
		crops._show_harvest(plot)
		crops._restore(plot)
	for i in crops.quotas.size():
		crops.quotas[i].wait = data.quota[i]
	for i in data.meals:
		family.leftovers.append(loose[int(i)])
	for i in int(data.dinner):
		family.dinner_cargo.append(bag.restore_held(family.catalog.oil_reaction.item_id, family._den, family))
	if _smithy:
		_smithy.restore_firing(data.smithy)
	# The drain records a successful crossing. Destructible obstacles regenerate.
	if _depths and data.drain and _depths.gates.has("drain"):
		_depths.cleared.drain = true
		_depths.gates.drain.queue_free()
		_depths.gates.erase("drain")
	_restore_sites(data.sites, loose)
	for key in data.camps:
		if _camps.has(key):
			_restore_camp(_camps[key], data.camps[key])


func _restore_loose(rows: Array, keep_new_wood: bool) -> Array:
	var skip := _excluded()
	# Reuse generated pickups by kind. Keep dedicated home and kiln objects intact.
	var pool := {}
	for item in bag.loose.duplicate():
		# Earlier saves have no outdoor supply. Retain the generated pieces once.
		if skip.has(item) or (keep_new_wood and item.has_meta(&"outdoor_wood")):
			continue
		if not bag.hold_for_restore(item, self):
			continue
		if not pool.has(item.kind):
			pool[item.kind] = []
		pool[item.kind].append(item)
	var result := []
	for row in rows:
		var item: RigidBody3D
		if pool.has(row.kind) and not pool[row.kind].is_empty():
			item = pool[row.kind].pop_back()
			item.position = course._vector(row.at)
			bag.restore_identity(item, row.get("object_key", ""))
			# Rows from older checkpoints retain the generated supply.
			if row.has("branch"):
				bag.set_branch(item, row.branch)
			bag.return_held(item, self)
		else:
			item = bag.add_item(row.kind, course._vector(row.at), row.get("object_key", ""))
			if row.get("branch", false):
				bag.set_branch(item, true)
		item.freeze = row.fixed
		item.delivery_pending = row.pending
		item.mill_culture = row.culture
		item.wet_time = row.wet
		item.get_child(1).position = course._vector(row.offset) if row.fixed else Vector3.ZERO
		if not row.fixed:
			item.linear_velocity = course._vector(row.velocity)
			item.angular_velocity = course._vector(row.spin)
		result.append(item)
	for remaining in pool.values():
		for item in remaining:
			item.queue_free()
	return result


func _restore_camp(camp: Node, row: Dictionary) -> void:
	camp.plans_available = row.plans
	camp._cooldown = row.cooldown
	for i in camp.people.size():
		var person: Dictionary = camp.people[i]
		var saved: Dictionary = row.people[i]
		person.body.position = course._vector(saved.at)
		person.body.health = saved.hp
		person.body.rest = saved.rest
		person.body.set_solid(saved.rest <= 0)
		person.index = int(saved.patrol)
		person.laps = int(saved.laps)


func _restore_sites(sites: Dictionary, loose: Array) -> void:
	var region: Node = island.valley_region
	if not region:
		return
	for id in sites:
		if not id is String or not id.is_valid_int() or str(int(id)) != id:
			continue
		var site := int(id)
		var row: Dictionary = sites[id]
		if region.production and region.production.detached(site):
			region.production.restore_detached(site, row, loose)
			continue
		if not region.places.has(site):
			continue
		var host: Node = region.places[site]
		var item: Node = loose[int(row.item)] if row.item >= 0 else null
		var mill := host.get_node_or_null("Threshing")
		var craft := host.get_node_or_null("Workshop")
		if mill and row.kind == "mill":
			mill.travel = row.travel
			mill.rest = row.rest
			mill.grinding = row.grinding
			mill._harvest = item
			mill.roller.transform = Transform3D(Basis(Vector3.RIGHT, mill.travel / mill.RADIUS),
					mill.START + Vector3.BACK * mill.travel)
			var croft := host.get_node("Croft")
			for kind in croft.supplies:
				var stock: Array = row.stock.get(kind, [-1, 0])
				croft.supplies[kind] = loose[int(stock[0])] if stock[0] >= 0 else null
				croft._restock[kind] = stock[1]
		elif craft and craft.kind == row.kind:
			craft.reward = item
			craft.progress = row.progress
			craft.remaining = row.remaining
			craft.away = row.away
			craft.spent = row.spent
			match craft.kind:
				"timber":
					craft.moving.get_parent_node_3d().position = craft.LOG_START + Vector3.FORWARD * row.progress
					craft.moving.rotation.x = -row.progress / 0.32
				"mine":
					craft.moving.visible = not row.spent
				"harbour":
					craft.moving.position.y = -1.65 + row.progress * 1.92
					craft.rope.scale.y = 0.56 - craft.moving.position.y
				"ruins":
					craft.moving.position.z = row.progress * 1.75
					craft.moving.rotation.y = row.progress * PI / 4
