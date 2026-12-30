extends SceneTree

const Biomes := preload("res://scripts/pcg/valley_biomes.gd")
const Field := preload("res://scripts/pcg/valley_field.gd")
const SnowProfile := preload("res://scripts/biomes/snow/profile_fixture.gd")
const LavaProfile := preload("res://scripts/biomes/volcano/profile_fixture.gd")
var passed := true


class ChangedTerrain extends Node:
	func height_at(_x: float, _z: float) -> float:
		return -1000.0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		passed = false


func _mount(field: Field, value: int, play: bool, paths := [], terrain: Node = null) -> Biomes:
	var owner := Biomes.new()
	root.add_child(owner)
	preload("res://scripts/activity/runtime.gd").new().attach(owner)
	owner.set_physics_process(false)
	for child in [owner.lake, owner.wetland, owner.forest, owner.meadow]:
		owner.add_child(child)
	if terrain:
		owner._island = terrain
		owner.add_child(terrain)
	owner.mount_highlands(field, value, paths, play)
	return owner


func _run() -> void:
	_terrain_settings()
	for value in [2485, 76]:
		var field := Field.new()
		var temperate := _mount(field, value, true)
		_check(not temperate.snow and not temperate.volcano, "ordinary uplands")
		temperate.free()
		field.alpine = SnowProfile.new(value)
		field.volcanic = LavaProfile.generate(value)
		var stale := _mount(field, value + 1, true)
		_check(not stale.snow and not stale.volcano, "wrong revision")
		stale.free()
		var blocked := _mount(field, value, true, [[[Vector2.ZERO], 1000.0]])
		_check(not blocked.snow and not blocked.volcano, "protected lanes")
		blocked.free()
		for play in [false, true]:
			var paths := []
			var changed := _mount(field, value, play, paths, ChangedTerrain.new())
			_check(changed.highland_omissions == {"snow": "terrain_mismatch", "volcano": "terrain_mismatch"}
					and paths.is_empty() and not changed.snow and not changed.volcano,
					"same seed with changed terrain cannot claim a route")
			changed.free()
		# The two independent fixture generators overlap in XZ for 2485.
		# Verify reservation priority first, then exercise each profile in isolation.
		var joint := _mount(field, value, true)
		_check(joint.snow != null and (joint.volcano != null if value == 76 else
				joint.volcano == null and joint.highland_omissions.get("volcano") == "other_owner"),
				"earlier alpine route remains reserved %d" % value)
		joint.free()
		var alpine := field.alpine
		field.alpine = null
		var live := _mount(field, value, true)
		var preview := _mount(field, value, false)
		var volcanic := field.volcanic
		field.volcanic = {}
		field.alpine = alpine
		var snowy := _mount(field, value, true)
		var snow_preview := _mount(field, value, false)
		if snowy.snow and live.volcano and snow_preview.snow and preview.volcano:
			_check(snowy.snow.actors.keys() == snow_preview.snow.actors.keys() and snowy.snow.playing
					and not snow_preview.snow.playing, "alpine parity")
			_check(snow_preview.find_children("*", "CollisionShape3D", true, false).is_empty(), "no snow preview contacts")
			_check(live.volcano.plan == preview.volcano.plan and live.volcano._active
					and not preview.volcano._active, "volcano parity")
			_check(preview.find_children("*", "CollisionShape3D", true, false).is_empty(), "no preview contacts")
			snowy.snow.advance(1.0 / 60)
			live.volcano.advance(1.0 / 60, {})
			_check(live.volcano._wind > 0 and preview.volcano._wind == 0, "isolated clocks")
		else:
			_check(false, "missing owner %s" % [live.highland_omissions])
		if live.volcano:
			var store: SlimeECS = preload("res://scripts/activity/runtime.gd").find(live).entities
			var sentinel := store.spawn({&"spent": 1}, "another-owner")
			var owned := store.compile_query([&"spent", &"view"])
			_check(live.volcano._harvests == store and store.count(owned) == live.volcano.trees.size(),
					"volcano publishes into world")
			var drops := []
			live.volcano.drop.connect(func(home, _kind, _point): drops.append(home))
			for home in live.volcano.trees:
				_check(live.volcano.harvest(home), "first harvest")
			var spent: Dictionary = JSON.parse_string(JSON.stringify(live.volcano.spent_keys()))
			_check(spent.size() == live.volcano.trees.size() and not spent.has("another-owner"), "local save")
			live.volcano.restore_spent({})
			_check(live.volcano.spent_keys().is_empty(), "fresh harvest state")
			live.volcano.restore_spent(spent)
			for home in spent:
				_check(not live.volcano.harvest(home), "no duplicate after restore")
			_check(drops.size() == spent.size(), "restore emits no drops")
			_reenter(live, store, owned, spent, drops)
			live.volcano.unload()
			_check(store.count(owned) == 0 and store.alive(sentinel) and live.volcano.spent_keys().is_empty(),
					"local volcano release")
		live.free()
		preview.free()
		snowy.free()
		snow_preview.free()
		field.volcanic = volcanic
		field.alpine.routes.bypass = []
		field.volcanic.view = field.volcanic.entry
		var unsafe := _mount(field, value, true)
		_check(not unsafe.snow and not unsafe.volcano, "unsafe return routes")
		unsafe.free()
	print("PASS_HIGHLAND_ENTRY=", passed)
	quit(0 if passed else 1)


func _terrain_settings() -> void:
	var config := preload("res://data/world/mainland.tres")
	var snow := config.snow_rise_m
	var lava := config.volcanic_rise_m
	var world := preload("res://scripts/pcg/valley_plan.gd").new(2485)
	world.mainland = world.Mainland.new()
	world.prepare(0.0)
	var field := world.field
	var land := world.Mainland.Hinterland.new()
	land.generate(world.stream("mainland/rings"), field)
	land.generate_highlands(field, world.terrain_seed)
	_check(land._tiles.size() == 2, "two independent default landforms")
	var supports := []
	for tile in land._tiles:
		var bounds := tile.bounds
		var center := Vector2(bounds.get_center())
		supports.append(center)
		_check(land.height(center) > land._coarse_height(center), "new relief above original ground")
		for step in bounds.size.x + 1:
			for side in [0, bounds.size.x]:
				for offset in [Vector2i(step, side), Vector2i(side, step)]:
					var at := Vector2(bounds.position + offset)
					_check(is_equal_approx(tile.height(at), land._coarse_height(at)), "shared terrain edge")
	if supports.size() != 2:
		return
	config.snow_rise_m = 0
	land.generate_highlands(field, world.terrain_seed)
	_check(not field.alpine and not field.volcanic.is_empty() and land._cuts.size() == 1
			and land.height(supports[0]) == land._coarse_height(supports[0]), "snow off restores the slope")
	config.snow_rise_m = snow
	config.volcanic_rise_m = 0
	land.generate_highlands(field, world.terrain_seed)
	_check(field.alpine != null and field.volcanic.is_empty() and land._cuts.size() == 1
			and land.height(supports[1]) == land._coarse_height(supports[1]), "volcano off restores the slope")
	config.volcanic_rise_m = lava


func _reenter(live: Biomes, store: SlimeECS, owned: int, spent: Dictionary, drops: Array) -> void:
	var region := live.volcano
	if spent.is_empty() or region.actors.is_empty():
		_check(false, "expected harvest and encounter samples")
		return
	var key: String = spent.keys().front()
	var handle := region._handle(key)
	var actor: String = region.actors.keys().front()
	_check(region.hold(actor, "visitor"), "active before leaving")
	live.remove_child(region)
	_check(not region._active and region.holds.is_empty() and not store.alive(handle)
			and store.count(owned) == 0 and not region.harvest(key) and region.spent_keys() == spent,
			"leaving drops contacts and transfers only the harvest keys")
	region.restore_spent({"unowned": true})
	_check(region.spent_keys().is_empty(), "detached restore filters unknown sites")
	region.restore_spent(spent)
	var conflict: String = region.trees.keys().back()
	var reserved := store.spawn({&"spent": 0, &"view": live.get_instance_id()}, "volcano/" + conflict)
	_check(reserved != 0 and not region._register_harvests(store, spent)
			and not region._active and store.count(owned) == 1 and store.alive(reserved)
			and region.spent_keys() == spent, "late registration failure only rolls back local sites")
	store.destroy(reserved)
	live.add_child(region)
	_check(region._active and region._handle(key) != handle and store.count(owned) == spent.size()
			and region.spent_keys() == spent and not region.harvest(key) and drops.size() == spent.size(),
			"return restores spent sites without replaying drops")
	var binding: Biomes.Volcano.WorldObject = Biomes.Volcano.WorldObject.lookup(region.trees[key])
	var other := store.spawn({&"spent": 0, &"view": live.get_instance_id()}, "other-harvest")
	var current := binding.entity
	binding.entity = other
	region.restore_spent(spent)
	_check(not region.harvest(key) and store.read(other, &"spent") == 0 and not region.spent_keys().has(key),
			"foreign row is never read as a harvest or mutated")
	binding.entity = current
	store.destroy(other)
	live.remove_child(region)
	var next := Node3D.new()
	root.add_child(next)
	var runtime := preload("res://scripts/activity/runtime.gd").new()
	runtime.attach(next)
	next.add_child(region)
	_check(region._harvests == runtime.entities and region.spent_keys().is_empty() and store.count(owned) == 0,
			"fresh world cannot inherit spent sites")
	next.remove_child(region)
	live.add_child(region)
	next.free()
