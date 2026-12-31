extends RefCounted

## A checkpoint contains gameplay data only. Nodes, meshes and AI are rebuilt on a fresh island.
var course: Node3D
var family: Node3D
var garden: Node3D
var bag: Node3D
var player: Node3D
var tech: Node3D
var hud: CanvasLayer
var world: RefCounted


func _init(route: Node3D) -> void:
	course = route
	family = course.colony
	garden = family.garden
	bag = course.resources
	player = course.player_state
	tech = course.get_node_or_null("Resonance")
	hud = course.get_node("InventoryHUD")
	world = preload("res://scripts/slime_forms/survival_world.gd").new(course)


func _point(at: Vector3) -> Array:
	return [at.x, at.y, at.z]


func _items(items: Array) -> Array:
	var rows := []
	for item in items:
		rows.append({"kind": item.kind, "pending": item.delivery_pending,
				"culture": item.mill_culture, "object_key": item.object_key} if item else null)
	return rows


func _plot(plot: RefCounted) -> Dictionary:
	if not plot:
		return {}
	var wait: float = plot.wait
	var duration: float = plot.duration
	if not plot.items.is_empty() and not plot.items.any(bag.fixed_loose):
		wait = plot.period
		duration = plot.period
	return {"wait": wait, "duration": duration}


func _facility(storage: Array, food: int, tint: Color, meal: String, plot: RefCounted) -> Dictionary:
	return {"items": _items(storage), "food": food, "tint": tint.to_html(), "meal": meal,
			"plot": _plot(plot)}


func capture() -> Dictionary:
	var sites := []
	for site in garden.sites.placed:
		var row := _facility(site.storage, site.nutrition, site.tint, site.get("meal", ""),
				site.get("plot"))
		row.id = site.id
		row.at = _point(site.at)
		row.lit = site.id == "campfire" and site.node.lit
		sites.append(row)
	var children := []
	for child in family.residents:
		var at: Vector3 = family.to_local(child.motor.body.body_center()) if child.motor and child.motor.body else child.position
		children.append({"volume": child.volume, "adult": child.adult, "satiety": child.satiety,
				"at": _point(at)})
	var layout := []
	var ids: Array = bag.inventory_summary().ids
	for id in hud._layout:
		layout.append(ids.find(id))
	var race: Node = family.foraging
	return {
		"form": player.form_id, "volume": player.volume_ratio, "at": _point(player.body.body_center()),
		"world": world.capture(),
		"learned": player.learned_forms.duplicate(),
		"eyes": [player.eye_offset.x, player.eye_offset.y],
		"water": player.water_learned, "amount": player.water_amount, "gel": player.gel_time_left,
		"minute": floori(course.get_parent().weather.hour() * 60.0) % 1440,
		"carried": _items(bag.carried), "space": _items(bag.space_bag), "layout": layout,
		"mature": family.mature, "children": children, "bowl": family.bowl_ready,
		"traveler": family.residents.find(family.outing.adult) if family.outing.adult else -1,
		"travel_cargo": _items(family.outing.cargo),
		"culture": garden.crops.mill_culture,
		"kiln": course.get_node("Kiln").firing_state(),
		"fire": family.campfire.built, "lit": family.campfire.lit, "sites": sites,
		"first_fire": {"physical": true, "introduced": family.first_fire.introduced,
				"lit": family.first_fire.lit} if family.first_fire else {},
		"installed": garden.installed.keys(),
		"den": _facility(garden.storage, garden.nutrition, garden._tint, garden.meal_kind, garden.bed),
		"gathered": race.gathered, "reserve": race._available(race.reserve),
		"returning": is_instance_valid(race.cargo),
		"regrow": maxf(0.0, race._regrow), "warmed": family._warmed, "introduced": family._introduced,
		"plans": tech != null and tech.has_plans, "unlocked": tech != null and tech.unlocked,
		"delivered": tech != null and tech.delivered, "pod": tech._cooldown if tech else 0.0,
	}


func _number(value: Variant, maximum := 100000.0) -> bool:
	return (value is float or value is int) and value >= 0 and value <= maximum


func _position(value: Variant) -> bool:
	if not value is Array or value.size() != 3:
		return false
	for n in value:
		if not (n is float or n is int) or not is_finite(n) or absf(n) > 100000.0:
			return false
	return true


func _valid_items(items: Variant, limit: int, gaps := false) -> bool:
	if not items is Array or items.size() > limit or (gaps and items.size() != limit):
		return false
	for item in items:
		if gaps and item == null:
			continue
		if not item is Dictionary or not item.get("pending") is bool or not item.get("culture", false) is bool \
				or not item.get("object_key", "") is String \
				or not bag.settings.types.has(item.get("kind")):
			return false
	return true


func _valid_facility(row: Variant, sac: bool, dish: bool, bed: bool) -> bool:
	if not row is Dictionary or not _valid_items(row.get("items"),
			garden._structures.storage_sac.capacity if sac else 0):
		return false
	if not _number(row.get("food"), garden._structures.nutrient_pool.capacity if dish else 0) \
			or not row.get("tint") is String or not Color.html_is_valid(row.tint) \
			or not row.get("meal") is String or (row.food > 0 and not bag.settings.types.has(row.meal)):
		return false
	if not row.get("plot") is Dictionary:
		return false
	if not bed:
		return row.plot.is_empty()
	return _number(row.plot.get("duration")) and row.plot.duration > 0 \
			and _number(row.plot.get("wait"), row.plot.duration)


func valid(data: Dictionary) -> bool:
	if data.has("eyes"):
		var eyes: Variant = data.eyes
		if not eyes is Array or eyes.size() != 2:
			return false
		for axis in 2:
			var value: Variant = eyes[axis]
			if not (value is float or value is int) or not is_finite(value) \
					or value < player.EYE_MIN[axis] or value > player.EYE_MAX[axis]:
				return false
	if data.has("first_fire"):
		if not data.first_fire is Dictionary:
			return false
		var fire: Dictionary = data.first_fire
		if not fire.is_empty() and (not fire.get("introduced") is bool or not fire.get("lit") is bool
				or (fire.lit and not fire.introduced)):
			return false
		if fire.has("physical"):
			if not fire.physical is bool or not fire.physical:
				return false
		elif not fire.is_empty() and (not _number(fire.get("wood"), 7) or fire.wood != int(fire.wood)
				or (fire.introduced and fire.wood != 7)):
			return false
	if not _number(data.get("played", 0), 1.0e10) or not _number(data.get("saved_at", 0), 1.0e15):
		return false
	if data.get("version") == 2 and not data.has("world"):
		return false
	if data.has("world") and not world.valid(data.world):
		return false
	if data.get("kiln", 0) != -1 and not _number(data.get("kiln", 0)):
		return false
	if not data.get("culture", false) is bool or not data.get("returning", false) is bool:
		return false
	for key in ["water", "mature", "bowl", "fire", "lit", "gathered", "reserve",
			"warmed", "introduced", "plans", "unlocked", "delivered"]:
		if not data.get(key) is bool:
			return false
	for key in ["amount", "gel", "regrow", "pod"]:
		if not _number(data.get(key)):
			return false
	if not _position(data.get("at")) or not _number(data.get("minute"), 1439) \
			or not _number(data.get("volume"), float(family.settings.mature_limit) + 0.00001) \
			or data.volume <= 0 or not data.get("form") is String:
		return false
	if (data.plans and not tech) or (data.unlocked and not data.plans) \
			or (data.delivered and not data.unlocked) or (data.form == "water" and not data.water):
		return false
	if data.has("learned"):
		if not data.learned is Array or data.learned.size() > 4:
			return false
		for id in data.learned:
			if id not in ["water", "stone", "rock", "fire"] or data.learned.count(id) != 1:
				return false
		if ("water" in data.learned) != data.water or ("rock" in data.learned and "stone" not in data.learned):
			return false
	if data.form == "resonance":
		if not data.unlocked:
			return false
	elif not player.profiles.has(data.form):
		return false
	if not _valid_items(data.get("carried"), bag.settings.carry_slots) \
			or not _valid_items(data.get("space"), bag.space_bag.size(), true) \
			or not data.get("layout") is Array or data.layout.size() not in [0, hud._slots.size()]:
		return false
	var seen := {}
	for index in data.layout:
		if index == -1:
			continue
		if not _number(index, data.carried.size() - 1) or int(index) != index or seen.has(index):
			return false
		seen[index] = true
	if not data.layout.is_empty() and seen.size() != data.carried.size():
		return false
	if not data.get("children") is Array or data.children.size() > family.settings.home_limit:
		return false
	for child in data.children:
		if not child is Dictionary or not child.get("adult") is bool or not _number(child.get("satiety")) \
				or not _number(child.get("volume"), float(family.settings.initial_limit) + 0.00001) \
				or child.volume <= 0:
			return false
		if not _position(child.get("at")):
			return false
	var traveler: Variant = data.get("traveler")
	if data.get("returning", false):
		var at_home := false
		for i in data.children.size():
			if i != traveler and data.children[i].adult:
				at_home = true
				break
		if data.reserve or not at_home:
			return false
	var capacity := 0
	if traveler != -1:
		if not _number(traveler, data.children.size() - 1) or int(traveler) != traveler:
			return false
		if not data.children[int(traveler)].adult:
			return false
		capacity = family.outing.CARGO_LIMIT
	if not _valid_items(data.get("travel_cargo"), capacity):
		return false
	if not data.get("installed") is Array or not data.get("sites") is Array:
		return false
	for id in data.installed:
		if not garden._structures.has(id):
			return false
	for site in data.sites:
		if not site is Dictionary or not garden.sites.SIZE.has(site.get("id")) \
				or not _position(site.get("at")) or not site.get("lit") is bool \
				or not _valid_facility(site, site.id == "storage_sac", site.id in ["bowl", "nutrient_pool"],
						site.id == "mycelium_bed"):
			return false
	if not _valid_facility(data.get("den"), "storage_sac" in data.installed,
			data.bowl, "mycelium_bed" in data.installed):
		return false
	var containers := [data.carried, data.space, data.travel_cargo, data.den.items]
	if data.has("world"):
		containers.append(data.world.loose)
	for site in data.sites:
		containers.append(site.items)
	var keys := {}
	for items in containers:
		for item in items:
			if not item or not item.get("object_key", ""):
				continue
			if keys.has(item.object_key):
				return false
			keys[item.object_key] = true
	return true


func _storage(rows: Array, target: Array) -> void:
	for item in rows:
		target.append(bag.restore_item(item, false, target))


func restore(data: Dictionary) -> void:
	if tech:
		tech.has_plans = data.plans
		tech.unlocked = data.unlocked
		tech.delivered = data.delivered
		tech._cooldown = data.pod
		if tech.unlocked:
			player.unlock_variant("resonance", "stone")
	family.mature = data.mature
	if family.mature:
		bag.settings.maximum_volume = family.settings.mature_limit
		bag.capacity_changed.emit()
	player.learned_forms.assign(data.get("learned", []))
	player.water_learned = data.water
	player.volume_ratio = data.volume
	var eyes: Array = data.get("eyes", [0, 0])
	player.eye_offset = Vector2(eyes[0], eyes[1])
	player.spawn(data.form, course._vector(data.at))
	player.water_amount = data.amount
	player.gel_time_left = data.gel
	if data.has("world"):
		world.restore(data.world)
	else:
		course.get_parent().weather.set_day_minute(int(data.minute))
	course.get_node("Kiln").restore_firing(data.get("kiln", 0.0))
	for row in data.carried:
		bag.restore_item(row, true)
	for i in data.space.size():
		if data.space[i] != null:
			bag.space_bag[i] = bag.restore_item(data.space[i], false, bag.space_bag)
	for index in data.layout:
		hud._layout.append(0 if index == -1 else bag.carried[int(index)].get_instance_id())
	bag._update_load()
	family.bowl_ready = data.bowl
	garden.crops.mill_culture = data.get("culture", false)
	family.campfire.restore(data.fire, data.lit)
	if family.first_fire:
		family.first_fire.load_progress(data.get("first_fire", {}), data.has("world"))
	for id in data.installed:
		garden.installed[id] = true
	var den: Dictionary = data.den
	_storage(den.items, garden.storage)
	garden.nutrition = int(den.food)
	garden._tint = Color(den.tint)
	garden.meal_kind = den.meal
	if garden.nutrition > 0:
		garden._meal_mesh = bag.pickup_mesh(den.meal)
	if not den.plot.is_empty():
		garden.bed = garden.restore_bed(garden._bed, den.plot)
	for row in data.sites:
		var site := {"id": row.id, "at": course._vector(row.at), "storage": [],
				"nutrition": int(row.food), "tint": Color(row.tint), "meal": row.meal}
		_storage(row.items, site.storage)
		if site.nutrition > 0:
			site.mesh = bag.pickup_mesh(row.meal)
		garden.sites.placed.append(site)
		garden.sites.create_node(site, row)
	family.bowl_full = garden.nutrition > 0 or not garden.sites.meal().is_empty()
	for child in data.children:
		var resident: Node3D = family.add_resident(course._vector(child.at))
		resident.grow(child.volume - resident.volume)
		resident.adult = child.adult
		resident.satiety = child.satiety
	if data.traveler != -1:
		family.outing.adult = family.residents[int(data.traveler)]
		_storage(data.travel_cargo, family.outing.cargo)
		for item in family.outing.cargo:
			item.visible = true
	# Infer discoveries only after every inventory, including travel cargo, is loaded.
	garden.sites.restore_recipes()
	family._warmed = data.warmed
	family._introduced = data.introduced
	family.foraging.restore(data.gathered, data.reserve, data.regrow, data.get("returning", false))
	garden.refresh()
