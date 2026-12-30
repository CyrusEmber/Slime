extends Node3D

## One owner for a mainland revision. Camera and player travel never rebuild it.
const Snow := preload("res://scripts/biomes/snow/region.gd")
const Volcano := preload("res://scripts/biomes/volcano/region.gd")
const Lake := preload("res://scripts/biomes/lake/region.gd")
const Wetland := preload("res://scripts/biomes/wetland/region.gd")
const Forest := preload("res://scripts/biomes/forest/region.gd")
const Meadow := preload("res://scripts/biomes/meadow/runtime.gd")
const WildFood := preload("res://scripts/biomes/wild_food.gd")
const Wildlife := preload("res://scripts/pcg/wildlife_plan.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")

var snow: Snow
var volcano: Volcano
var highland_omissions := {}
var lake := Lake.new()
var wetland := Wetland.new()
var forest := Forest.new()
var meadow := Meadow.new()
var lakes: Dictionary
var banks: Dictionary
var woods: Dictionary
var _island: Node
var _player: Node
var _bag: Node


func populate(plan: RefCounted, region: Node, play: bool, reverse := false) -> void:
	_island = region.get_parent()
	var wild: Wildlife = region.wildlife.survey
	set_physics_process(play)
	if play:
		_player = _island.course.player_state
		_bag = _island.course.resources
	for owner in [lake, wetland, forest, meadow]:
		add_child(owner)

	var claims := [{"at": wild._anchor(region.world, "landing"), "radius": 12.0}]
	for group in wild.groups:
		claims.append({"at": group.at, "radius": Wildlife.RANGE})
	for point in region.cover.harvest:
		claims.append({"at": point, "radius": 0.95})
	var basin := Lake.Survey.new()
	var shores := basin.sample(plan, region.cells, claims, region.cover.rock_at)
	if reverse:
		shores.reverse()
	lakes = basin.resolve(shores)
	lake.build(lakes, _player, _bag)

	# Keep approach paths as polylines so later trees cannot close a swim lane.
	var paths := []
	for claim in claims:
		paths.append([[claim.at], claim.radius])
	for row in lakes.records:
		var path := [row.at]
		if not row.tree:
			path.append(Vector2(row.landing.x, row.landing.z))
		elif row.species == "lake_shore_pine":
			var plunge: Vector3 = row.transform.origin + row.transform.basis.z * 5.0
			path.append(Vector2(plunge.x, plunge.z))
		paths.append([path, row.radius])
	var river := Wetland.Survey.new()
	var samples := Wetland.Survey.Banks.new().collect(plan, wild.occupied.bind(0.6))
	if reverse:
		samples.reverse()
	banks = river.rank(region.world.terrain_seed, samples, paths)
	wetland.mount(banks, region.world.field.height, _clear, play)
	if play:
		wetland.attach_player(_player, _bag)

	var blocked := func(at: Vector2, radius: float) -> bool:
		return Wetland.Survey._overlap(paths, [at], radius)
	var canopy := Forest.Survey.new()
	var sites := canopy.samples(region.world, wild)
	if reverse:
		sites.reverse()
	woods = canopy.survey(sites, blocked)
	for row in woods.accepted:
		paths.append([[Meadow.Survey._xz(row)], row.radius])
	forest.mount(woods.accepted, {}, wild.ground, _sense if play else Callable(), _player if play else null)

	var grass := Meadow.Survey.new()
	grass.build(region.world, wild, region.cells, reverse)
	for site in grass.sites.duplicate():
		for row in site.trees + site.homes.values() + [site.cap]:
			if blocked.call(Meadow.Survey._xz(row), row.radius):
				grass.omitted[site.id] = "other_owner"
				grass.sites.erase(site)
				break
	meadow.sync(_island, region, play, grass)
	var field: RefCounted = region.world.field
	if field.alpine or not field.volcanic.is_empty():
		for site in grass.sites:
			for row in site.trees + site.homes.values() + [site.cap]:
				paths.append([[Meadow.Survey._xz(row)], row.radius])
	# Missing profiles are reported through the same owner as rejected surveys.
	mount_highlands(field, region.world.terrain_seed, paths, play)
	if not play:
		process_mode = Node.PROCESS_MODE_DISABLED
		for shape in find_children("*", "CollisionShape3D", true, false):
			shape.free()


## Inputs belong to this field revision. Test fixtures may supply the same contract
## only when exercising the isolated adapter. Never derive them from weather.
func mount_highlands(field: RefCounted, terrain_seed: int, paths: Array, play: bool) -> void:
	if snow or volcano:
		return
	highland_omissions.clear()
	var alpine: RefCounted = field.alpine
	if alpine and alpine.terrain_seed == terrain_seed:
		var planner := Snow.Survey.new()
		var result := planner.build(terrain_seed, alpine.routes, alpine.samples)
		var claims := _claims(result.records)
		var grounded := true
		for record in result.records:
			grounded = grounded and _on_terrain(record.transform.origin)
		for name in ["ascent", "bypass", "chute"]:
			if name == "chute" and not result.roll:
				continue
			var lane := []
			for sample in alpine.routes.get(name, []):
				grounded = grounded and _on_terrain(sample.at)
				lane.append(Vector2(sample.at.x, sample.at.z))
			if lane:
				claims.append([lane, 1.4 if name == "chute" else 0.75])
		if not result.walk or result.records.is_empty():
			highland_omissions.snow = "no_safe_sites"
		elif not grounded:
			highland_omissions.snow = "terrain_mismatch"
		elif _conflict(paths, claims):
			highland_omissions.snow = "other_owner"
		else:
			snow = Snow.new()
			add_child(snow)
			snow.mount_survey(planner, result, alpine.routes, alpine.height, alpine.query, play)
			paths.append_array(claims)
			_finish_highland(snow, play)
	else:
		highland_omissions.snow = "no_matching_profile"

	var source: Dictionary = field.volcanic
	if source.get("terrain_seed") != terrain_seed:
		highland_omissions.volcano = "no_matching_profile"
		return
	var volcanic := Volcano.Survey.new()
	var plan := volcanic.survey(source)
	if plan.return_route.is_empty() or plan.sites.is_empty():
		highland_omissions.volcano = plan.omissions.get("region", "no_safe_sites")
		return
	var reservations := _claims(plan.sites)
	for site in plan.sites:
		# Flying and ceiling actors carry a separate support point.
		if not _on_terrain(site.ground):
			highland_omissions.volcano = "terrain_mismatch"
			return
	var walk := []
	for point: Vector3 in plan.route:
		if not _on_terrain(point):
			highland_omissions.volcano = "terrain_mismatch"
			return
		walk.append(Vector2(point.x, point.z))
	reservations.append([walk, 0.65])
	if _conflict(paths, reservations):
		highland_omissions.volcano = "other_owner"
		return
	volcano = Volcano.new()
	add_child(volcano)
	volcano.mount_survey(volcanic, plan, source, play, source.get("vegetation"))
	paths.append_array(reservations)
	_finish_highland(volcano, play)


## An isolated survey has no mainland. The live entry always has an island,
## including in preview. Check the final graded surface, not the profile itself.
func _on_terrain(point: Vector3) -> bool:
	return point.is_finite() and (not _island or is_equal_approx(_island.height_at(point.x, point.z), point.y))


static func _claims(rows: Array) -> Array:
	var claims := []
	for row in rows:
		claims.append([[Meadow.Survey._xz(row)], row.radius])
	return claims


static func _conflict(paths: Array, claims: Array) -> bool:
	for claim in claims:
		if Wetland.Survey._overlap(paths, claim[0], claim[1]):
			return true
	return false


static func _finish_highland(region: Node3D, play: bool) -> void:
	preload("res://scripts/environment/survival_finish.gd").mark_batch(region)
	if not play:
		region.process_mode = Node.PROCESS_MODE_DISABLED
		for shape in region.find_children("*", "CollisionShape3D", true, false):
			shape.free()


func _clear(a: Vector3, b: Vector3) -> bool:
	return lake.visible_path(a + Vector3.UP * 0.12, b + Vector3.UP * 0.12)


func _temperature(at: Vector3) -> Dictionary:
	return {"hot": _player.form_id == "fire" and at.distance_to(_player.body.body_center()) < 4.0,
			"ice": _island.weather.state.air.temperature <= 0.0}


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player.body):
		return
	var body: Node3D = _player.body
	var wet: bool = _bag.touches_water(body)
	wetland.step(delta, wet, body.body_velocity().y > 0.5, _bag.branches, _temperature)
	if snow:
		snow.advance(delta)
	if volcano:
		volcano.advance(delta, {"id": "player", "position": body.body_center(),
				"form": _player.form_id, "grounded": body.body_is_grounded()})


func _sense(actor: Node3D) -> Dictionary:
	var body: Node3D = _player.body
	var at := actor.global_position
	if not is_instance_valid(body) or at.distance_squared_to(body.body_center()) > Schedule.FAR_SQ:
		return {"dormant": true}
	var inputs := {"player": body}
	match actor.species:
		"root_sprite":
			if actor.position.distance_to(body.body_center()) < 2.25:
				inputs.fire = _player.form_id == "fire"
				inputs.water = _player.water_pulse > 0.0
		"brown_bear":
			var distance := 6.0
			for item in _bag.food_candidates(at, distance):
				if not WildFood.berry(item, _bag, _bag.local_food):
					continue
				var d := at.distance_to(item.global_position)
				if d < distance:
					inputs.sweet = item
					distance = d
			if inputs.has("sweet"):
				inputs.take_sweet = _take_sweet.bind(inputs.sweet.entity)
		"red_squirrel":
			var distance := 4.0
			for tree in forest.trees:
				var d := actor.position.distance_to(tree.position)
				if d < distance:
					inputs.tree = tree
					distance = d
	return inputs


func _take_sweet(item: Node, entity: int) -> bool:
	return WildFood.berry(item, _bag) and _bag.consume_loose(item, entity)
