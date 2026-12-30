extends RefCounted

## Real resource membership, generations and spatial rows. Mount no player
## callbacks, water processor or inventory UI in these synchronous replays.
const Resources := preload("res://scripts/slime_forms/resources.gd")
const Valley := preload("res://scripts/pcg/valley_biomes.gd")
const Foraging := preload("res://scripts/slime_forms/foraging.gd")
const Outing := preload("res://scripts/slime_forms/companion_outing.gd")


class Land extends Node3D:
	var activity := Resources.Activity.new()
	var bag: Resources
	var player: Node3D
	var body: Node3D
	var species := "brown_bear"
	var valley := Valley.new()
	var meadow := Valley.Meadow.Encounter.new()
	var rabbit := Foraging.new()
	var trip := Outing.new()

	func body_center() -> Vector3:
		return position

	func body_rid() -> RID:
		return RID()

	func setup(items: Resources) -> void:
		body = self
		player = self
		bag = items
		bag.player = self
		for owner in [valley.lake, valley.wetland, valley.forest, valley.meadow]:
			valley.add_child(owner)
		valley._player = self
		valley._bag = bag
		meadow._bag = bag
		meadow.add_child(meadow.cap)
		rabbit._bag = bag
		rabbit._rabbit_spec = {"safe_m": 4.0}
		rabbit._settings = {"rabbit_mps": 1.0, "bite_s": 1.0}
		rabbit.add_child(rabbit._view)
		rabbit._view.add_child(rabbit._view._cache)
		trip._family = self
		trip._bag = bag
		trip.adult = Outing.Companion.new()
		for node in [trip.adult.lod, trip.adult.encounter, trip.adult._body]:
			trip.adult.add_child(node)
		for owner in [valley, meadow, rabbit, trip.adult]:
			owner.process_mode = Node.PROCESS_MODE_DISABLED
			add_child(owner)

	func meal(at: Vector3, fixed := false) -> Resources.Pickup:
		var item := bag.add_item("berry", at)
		item.freeze = fixed
		item.sleeping = true
		return item

	func observe() -> Array:
		rabbit._scan = 0
		rabbit._search_food(0.0)
		return [trip._find_berry(position), rabbit._rabbit_food, meadow._find_food(position, 4.0),
				valley._sense(self).get("sweet"), bag._nearby(["berry"])]


static func land(parent: Node) -> Land:
	var field := Land.new()
	parent.add_child(field)
	field.activity.attach(field)
	field.setup(mount(field))
	return field


static func mount(host: Node3D) -> Resources:
	var bag := Resources.new()
	bag.add_child(bag.feedback)
	bag.add_child(bag.pickup_hint)
	bag.add_child(bag.pickup_card)
	bag.process_mode = Node.PROCESS_MODE_DISABLED
	host.add_child(bag)
	bag._activity = Resources.Activity.find(host)
	bag.local_food = true
	var types := Resources.ItemTable.course_items()
	for kind in ["berry", "apple", "oatcake"]:
		types[kind] = types.stone.duplicate()
	bag.settings = {"types": types, "reach_m": 2.0}
	bag._init_index()
	return bag
