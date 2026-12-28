extends RefCounted

## Inputs are snapshots. No live actors, weather, or post-planting shade enter this pass.
const Wildlife := preload("res://scripts/pcg/wildlife_plan.gd")
const Field := Wildlife.Field
const Ecology := preload("res://scripts/pcg/mainland/ecology.gd")
const BIOME := preload("res://data/biomes/forest/biome.tres")
const STEP := 5
const DIRECTIONS := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]

var roster: Dictionary = BIOME.roster(true)


func recipe(id: String) -> Dictionary:
	for group: Dictionary in roster.values():
		if group.has(id):
			return group[id]
	return {}


func samples(world: Wildlife.Plan, wildlife: Wildlife) -> Array[Dictionary]:
	var field := world.field
	var start := world.routes.landing
	if world.mainland:
		start = world.routes.access[world.mainland.cave.id]
	var result: Array[Dictionary] = []
	for z in range(STEP, Field.WIDTH - STEP, STEP):
		for x in range(STEP, Field.WIDTH - STEP, STEP):
			var at := Field.ORIGIN + Vector2(x, z)
			if field.habitat(at) != Field.Habitat.WOODS:
				continue
			var y := field.height(at)
			var density := field.vegetation[Field.nearest(at)]
			var mix := Ecology.new(field, at, y - field.water_level, density)
			var links := 0
			var lanes: Array[Vector2] = []
			var axis := Vector2.UP
			var low := y
			for dir: Vector2 in DIRECTIONS:
				var near := at + dir * STEP
				links += int(field.habitat(near) == Field.Habitat.WOODS)
				var h := field.height(near)
				if h < low:
					low = h
					axis = dir
				if _lane(wildlife, at, dir):
					lanes.append(dir)
			var through := Vector2.ZERO
			for dir in lanes:
				if -dir in lanes:
					through = dir
					if absf(dir.dot(axis)) > 0.9:
						break
			var clear := at.distance_to(start) >= 15 and is_finite(wildlife.ground(at, 1.0))
			for group in wildlife.groups:
				if at.distance_squared_to(group.at) < 7.0 * 7.0:
					clear = false
					break
			for dir: Vector2 in Ecology.DIRECTIONS:
				if not is_finite(wildlife.ground(at + dir * 2.3, 0.9)):
					clear = false
			result.append({"seed": world.terrain_seed, "at": at, "y": y, "water": field.water_level,
					"grade": field.grade(at), "density": density, "woods": mix.woods,
					"links": links, "gaps": lanes.size(), "lanes": lanes, "through": through,
					"axis": axis, "relief": y - low,
					"excluded": not clear, "owner": "forest" if mix.wet < 0.25 and mix.coast < 0.25 else "shore",
					"headroom": INF})
	return result


## Two shoulders allow a sidestep off the charge line.
func _lane(wildlife: Wildlife, at: Vector2, dir: Vector2) -> bool:
	for step in STEP:
		for offset in [-1.0, 0.0, 1.0]:
			var point := at + dir * (step + 1) + dir.orthogonal() * float(offset)
			if not is_finite(wildlife.ground(point, 0.6)):
				return false
	return true


func _reason(site: Dictionary, id: String, height: float) -> String:
	if site.owner != "forest":
		return "other_owner"
	if site.excluded:
		return "reserved"
	if site.y - site.water < 0.7:
		return "shore"
	if site.grade > 0.13:
		return "slope"
	if site.woods < 0.24 or site.links < 2 or site.density <= 0.65:
		return "fragmented"
	if site.headroom < height:
		return "overhead"
	if site.gaps < 1 or (id == "ancient_oak" and (site.gaps < 2 or site.get("through", site.axis) == Vector2.ZERO)):
		return "only_path"
	return ""


func survey(sites: Array, blocked := Callable()) -> Dictionary:
	var candidates := []
	var animals: Array = roster.animals.keys() + roster.monsters.keys()
	for site: Dictionary in sites:
		var at: Vector2 = site.at
		var key := "%d/%s" % [site.seed, at]
		var roll := ("forest/" + key).hash()
		var tree := "beech"
		if site.links <= 2 or site.density < 0.73:
			tree = "chestnut"
		elif site.relief > 0.32 or roll % 3 == 0:
			tree = "ancient_oak"
		var axis: Vector2 = site.get("through", site.axis) if tree == "ancient_oak" else site.axis
		var yaw := -Vector2.DOWN.angle_to(axis) if not axis.is_zero_approx() else 0.0
		var pose := Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, site.y, at.y))
		for id: String in [tree, animals[roll % animals.size()]]:
			var spec := recipe(id)
			var woody := id == tree
			var reason := _reason(site, id, spec.height)
			if reason.is_empty() and woody and (site.links == 2 or roll % 5 == 0) and (key + "/sun").hash() % 2 == 0:
				reason = "light_well"
			if not reason and blocked.is_valid() and blocked.call(at, spec.radius):
				reason = "other_owner"
			var priority: float = site.woods + 0.12 * site.links + 0.08 * site.gaps
			candidates.append({"biome": "forest", "species": id, "key": key + "/" + id,
					"home": key, "transform": pose, "layer": "tree" if woody else "ground",
					"radius": spec.radius, "headroom": spec.height, "priority": priority,
					"variant": (key + id).hash() % 3 if woody else 0, "reason": reason,
					"lanes": site.get("lanes", [site.axis]) if id == "wild_boar" else [],
					"ravine": id == "ancient_oak" and site.relief > 0.32})
	candidates.sort_custom(func(a, b):
		if a.layer != b.layer:
			return a.layer == "tree"
		return a.key < b.key if a.priority == b.priority else a.priority > b.priority)
	var accepted := []
	var omitted := []
	for row: Dictionary in candidates:
		if row.reason.is_empty():
			for other: Dictionary in accepted:
				var offset: Vector3 = other.transform.origin - row.transform.origin
				var distance := Vector2(offset.x, offset.z).length()
				var spacing := 13.0 if row.layer == "ground" and other.layer == "ground" else 1.9
				if distance < maxf(spacing, row.radius + other.radius + 1.9):
					row.reason = "occupied"
					break
			if row.reason.is_empty() and row.species == "wild_boar":
				_check_charge(row, accepted)
		if row.reason.is_empty():
			accepted.append(row)
		else:
			omitted.append(row)
	BIOME.assign_definitions(accepted, BIOME.placement_options())
	return {"accepted": accepted, "omitted": omitted}


## Leave the last metre for impact. A chestnut at the end of the lane is a valid target.
func _check_charge(row: Dictionary, accepted: Array) -> void:
	for dir: Vector2 in row.lanes:
		var open := true
		for other: Dictionary in accepted:
			if other.layer != "tree":
				continue
			var delta: Vector3 = other.transform.origin - row.transform.origin
			var offset := Vector2(delta.x, delta.z)
			var along := offset.dot(dir)
			if along >= STEP and other.species == "chestnut":
				continue
			if along > 0 and along < STEP + other.radius and absf(offset.cross(dir)) < 1.6 + other.radius:
				open = false
				break
		if open:
			var pose: Transform3D = row.transform
			pose.basis = Basis(Vector3.UP, -Vector2.DOWN.angle_to(dir))
			row.transform = pose
			return
	row.reason = "charge_blocked"
