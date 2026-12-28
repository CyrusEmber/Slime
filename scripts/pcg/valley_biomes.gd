extends Node3D

## One owner for a mainland revision. Camera and player travel never rebuild it.
const Lake := preload("res://scripts/biomes/lake/region.gd")
const Wetland := preload("res://scripts/biomes/wetland/region.gd")
const Forest := preload("res://scripts/biomes/forest/region.gd")
const Meadow := preload("res://scripts/biomes/meadow/runtime.gd")
const Wildlife := preload("res://scripts/pcg/wildlife_plan.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")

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
var _branches: Array = []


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
	forest.mount(woods.accepted, {}, wild.ground, _sense if play else Callable())
	forest.contact.connect(_contact)

	var grass := Meadow.Survey.new()
	grass.build(region.world, wild, region.cells, reverse)
	for site in grass.sites.duplicate():
		for row in site.trees + site.homes.values() + [site.cap]:
			if blocked.call(Meadow.Survey._xz(row), row.radius):
				grass.omitted[site.id] = "other_owner"
				grass.sites.erase(site)
				break
	meadow.sync(_island, region, play, grass)
	if not play:
		process_mode = Node.PROCESS_MODE_DISABLED
		for shape in find_children("*", "CollisionShape3D", true, false):
			shape.free()


func _clear(a: Vector3, b: Vector3) -> bool:
	return lake.visible_path(a + Vector3.UP * 0.12, b + Vector3.UP * 0.12)


func register_branch(branch: RigidBody3D) -> void:
	branch.set_meta(&"kind", "stick")
	_branches.append(branch)
	branch.tree_exiting.connect(func(): _branches.erase(branch), CONNECT_ONE_SHOT)


func _temperature(at: Vector3) -> Dictionary:
	return {"hot": _player.form_id == "fire" and at.distance_to(_player.body.body_center()) < 4.0,
			"ice": _island.weather.state.air.temperature <= 0.0}


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player.body):
		return
	var body: Node3D = _player.body
	var wet: bool = _bag.touches_water(body)
	wetland.step(delta, wet, body.body_velocity().y > 0.5, _branches, _temperature)


func _sense(actor: Node3D) -> Dictionary:
	var body: Node3D = _player.body
	if not is_instance_valid(body) or actor.position.distance_squared_to(body.body_center()) > Schedule.FAR_SQ:
		return {"dormant": true}
	var inputs := {"player": body}
	match actor.species:
		"root_sprite":
			if actor.position.distance_to(body.body_center()) < 2.25:
				inputs.fire = _player.form_id == "fire"
				inputs.water = _player.water_pulse > 0.0
		"brown_bear":
			var distance := 6.0
			for item in _bag.loose:
				if not Meadow.Encounter.edible_berry(item, _bag):
					continue
				var d := actor.position.distance_to(item.global_position)
				if d < distance:
					inputs.sweet = item
					distance = d
		"red_squirrel":
			var distance := 4.0
			for tree in forest.trees:
				var d := actor.position.distance_to(tree.position)
				if d < distance:
					inputs.tree = tree
					distance = d
	return inputs


func _contact(_actor: Node, action: String, item: Node) -> void:
	if action == "feed" and Meadow.Encounter.edible_berry(item, _bag):
		_bag.loose.erase(item)
		item.queue_free()
