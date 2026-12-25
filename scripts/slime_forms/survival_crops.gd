extends RefCounted

const Sounds := preload("res://data/GameAudio.tres")

## Track real, individually collectible pickups. A display socket never grants a second copy.
var plots: Array[Dictionary] = []
var quotas: Array[Dictionary] = []
var mill_culture := false
var _catalog: Dictionary
var _bag: Node3D
var _view: Node3D
var _race: Node3D


func setup(catalog: Dictionary, bag: Node3D, view: Node3D, race: Node3D, origin: Vector3) -> void:
	_catalog = catalog
	_bag = bag
	_view = view
	_race = race
	for source: Dictionary in catalog.habitats.values():
		add_habitat(source, origin)
		if source.id == "chia" and bag.terrain != null:
			_seed_bank(origin)
	refill()


func _seed_bank(origin: Vector3) -> void:
	var island: Node3D = _bag.terrain
	var source: Dictionary = _catalog.habitats.chia
	var level: float = _bag.water.level
	for side in [1.0, -1.0]:
		var z: float = origin.z + side * 1.35
		var found := false
		for i in 120:
			var x: float = origin.x + i * 0.1
			var depth: float = level - island.height_at(x, z)
			if depth < 0.18 or depth > 0.32:
				continue
			var bank := Vector3(x - 0.8, island.height_at(x - 0.8, z), z)
			if bank.y <= level or bank.y - level > 0.55:
				continue
			found = true
			if side > 0:
				var plot := plant_plot(source, bank, true)
				var seed: RigidBody3D = plot.items.front()
				seed.get_child(1).transform = Transform3D.IDENTITY
				seed.position = Vector3(x, level, z)
				seed.freeze = false
				_update(plot, 0.0)
			break
		if not found:
			push_error("No reachable shallow bank on side %s" % side)


func add_habitat(source: Dictionary, origin: Vector3) -> void:
	var plant: Dictionary = _catalog.plants[source.plant_id]
	var outputs: Dictionary = _catalog.harvests[source.harvest_id].outputs
	var spots: Array[Vector3] = []
	var sockets := {}
	for point in source.anchors:
		var at := origin + Vector3(point[0], point[1], point[2])
		match source.renewal:
			"contested":
				_view.patch(plant, at, "")
			"shared_quota":
				var patch: Node3D = _view.patch(plant, at - Vector3.UP * 0.16, _bag.item_label("berry"))
				var bush := patch.get_node("Bush")
				for i in int(outputs.berry):
					var spot := at + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / outputs.berry) * 0.22
					spots.append(spot)
					sockets[spot] = _berry_socket(bush, i, outputs.berry)
			"individual":
				plant_plot(source, at, true)
	if not spots.is_empty():
		quotas.append({"spots": spots, "sockets": sockets, "period": source.regrow_seconds, "wait": 0.0})


static func _berry_socket(bush: Node3D, index: int, count: int) -> Vector3:
	var t := float(index) / (count - 1) if count > 1 else 0.5
	var socket: MeshInstance3D = bush.items[roundi(t * (bush.items.size() - 1))]
	return socket.to_global(socket.mesh.get_aabb().get_center())


func plant_plot(source: Dictionary, at: Vector3, ripe: bool, saved := {}) -> Dictionary:
	var plant: Dictionary = _catalog.plants[source.plant_id]
	var harvest: Dictionary = _catalog.harvests[source.harvest_id]
	var primary: String = harvest.primary_item_id
	var order: Array = harvest.outputs.keys()
	order.erase(primary)
	order.sort()
	order.push_front(primary)
	var kinds := []
	for kind in order:
		for i in int(harvest.outputs[kind]):
			kinds.append(kind)
	var title: String = _bag.item_label(primary) if ripe else ""
	var plot := {
		"id": source.id, "at": at, "primary": primary, "kinds": kinds, "items": [],
		"cluster": plant.shape == "cluster",
		"cultivated": source.get("behavior") == "bed",
		"period": source.regrow_seconds, "duration": plant.growth_seconds,
		"wait": 0.0 if ripe else plant.growth_seconds,
		"visual": _view.patch(plant, at, title),
	}
	plots.append(plot)
	if not saved.is_empty():
		plot.wait = saved.wait
		plot.duration = saved.duration
	elif plot.cultivated and not ripe:
		Sounds.play_at(_bag, "plant_bed", at)
	_show_harvest(plot)
	_update(plot, 0.0)
	return plot


func _fruit(kind: String, at: Vector3) -> RigidBody3D:
	var pickup: RigidBody3D = _bag.add_item(kind, at)
	pickup.freeze = true
	return pickup


func step(delta: float) -> void:
	for group in quotas:
		group.wait -= delta
		if group.wait <= 0.0:
			_refill_group(group)
	for plot in plots:
		_update(plot, delta * growth_rate(plot))


func growth_rate(plot: Dictionary) -> float:
	return 2.0 if mill_culture and plot.cultivated else 1.0


func _update(plot: Dictionary, delta: float) -> void:
	if not plot.items.is_empty():
		var before: int = plot.items.size()
		for i in range(plot.items.size() - 1, -1, -1):
			var item: Variant = plot.items[i]
			if not is_instance_valid(item) or item not in _bag.loose or not item.freeze:
				plot.items.remove_at(i)
		if before != plot.items.size():
			_show_harvest(plot)
		if not plot.items.is_empty():
			return
		plot.wait = plot.period
		plot.duration = plot.period
		delta = 0.0
	var before_growth: float = plot.wait
	plot.wait = maxf(0.0, plot.wait - delta)
	var growth: float = 1.0 - plot.wait / plot.duration
	_view.growth(plot.visual, growth, plot.cluster)
	if plot.cultivated and before_growth > 0.0:
		if plot.wait == 0.0:
			Sounds.play_at(_bag, "ripe", plot.at)
		elif before_growth > plot.duration * 0.5 and growth >= 0.5:
			Sounds.play_at(_bag, "sprout", plot.at)
	if plot.wait > 0.0:
		return
	for i in plot.kinds.size():
		var x: float = (i - (plot.kinds.size() - 1) * 0.5) * 0.38
		var pickup := _fruit(plot.kinds[i], plot.at + Vector3(x, 0.32, 0))
		pickup.cultivated = plot.cultivated
		if plot.visual.has_node("Heads"):
			_view.seat_pickup(pickup, plot.at)
		elif plot.visual.has_node("Bush"):
			pickup.get_child(1).global_position = _berry_socket(plot.visual.get_node("Bush"), i, plot.kinds.size())
		plot.items.append(pickup)
	_show_harvest(plot)


func _show_harvest(plot: Dictionary) -> void:
	var heads: Node3D = plot.visual.get_node_or_null("Heads")
	if heads == null:
		return
	var available := PackedStringArray()
	heads.visible = false
	for item in plot.items:
		heads.visible = heads.visible or item.kind == plot.primary
		var label: String = _bag.item_label(item.kind)
		if label not in available:
			available.append(label)
	plot.visual.get_node("Harvest").text = " + ".join(available)


func refill() -> void:
	for group in quotas:
		_refill_group(group)


func _refill_group(group: Dictionary) -> void:
	group.wait = group.period
	var available: Array = group.spots.duplicate()
	var count := 0
	for item in _bag.loose:
		if item.kind != "berry" or item == _race.fruit or item == _race.reserve:
			continue
		# Released fruit counts immediately, even before its old plot updates.
		if item.freeze and plots.any(func(plot): return item in plot.items):
			continue
		count += 1
		for spot in available:
			if item.position.distance_squared_to(spot) < 0.04:
				available.erase(spot)
				break
	for spot in available:
		if count >= group.spots.size():
			break
		var berry := _fruit("berry", spot)
		berry.get_child(1).global_position = group.sockets[spot]
		count += 1
