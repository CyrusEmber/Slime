extends Node3D

signal inventory_changed(summary: Dictionary)
signal capacity_changed
signal spat(item: Pickup)
signal swallowed(at: Vector3, digested: bool)
signal injured
signal died

const CargoPhysics := preload("res://scripts/slime_forms/cargo_physics.gd")
const CargoView := preload("res://scripts/slime_forms/cargo_view.gd")
const ItemTable := preload("res://scripts/slime_forms/item_table.gd")
const FallDamage := preload("res://scripts/slime_forms/fall_damage.gd")
const RigidWater := preload("res://scripts/environment/rigid_water_body.gd")
const OilReaction := preload("res://scripts/slime_forms/oil_reaction.gd")
const SettingsPath := "res://data/slime_resources.json"
const Sounds := preload("res://data/GameAudio.tres")
const PICK_SOUNDS := {
	"berry": "pick_fruit", "oil_fruit": "pick_fruit",
	"grain": "pick_grain", "chia_seed": "pick_grain",
	"oats": "pick_grain", "oatcake": "pick_grain", "mill_amber": "pick_stone",
	"mushroom": "pick_fungus", "mycelium": "pick_fungus",
	"stone": "pick_stone", "clay": "pick_clay",
	"pine_resin": "pick_grain", "glazed_ring": "pick_clay", "native_copper": "pick_stone",
	"river_pearl": "pick_stone", "lock_token": "pick_stone",
}
const RECIPE_SOUNDS := {
	"flour": "grind", "pulp": "pulp", "gel": "soak", "mash": "blend", "substrate": "substrate",
}

class Pickup extends RigidBody3D:
	const CELL_SIZE := 4.0
	var _cells: Dictionary
	var _cell := Vector2i.MAX

	var kind: String
	var cultivated := false
	var mill_culture := false
	var collect_only := false
	var crush := 0.0
	var crush_color: Color
	var delivery_pending := false
	var model_id := ""
	var cargo_tile := 0
	var gel_offset := Vector3.ZERO
	var gel_tail := Vector3.ZERO
	var rest_offset := 0.0
	var shape := ""
	var radius: float
	var displaced: float
	var color: Color
	var motion: RefCounted
	var water_motion: RefCounted
	var wet_time := 0.0

	static func cell_for(at: Vector3) -> Vector2i:
		return Vector2i(floori(at.x / CELL_SIZE), floori(at.z / CELL_SIZE))

	func track(cells: Dictionary) -> void:
		_cells = cells
		set_notify_local_transform(true)
		_relocate()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and _cell != Vector2i.MAX:
			_relocate()

	func _relocate() -> void:
		var next := cell_for(position)
		if next == _cell:
			return
		_unlink()
		_cell = next
		if not _cells.has(next):
			_cells[next] = {}
		_cells[next][self] = true

	func _unlink() -> void:
		if _cell != Vector2i.MAX:
			_cells[_cell].erase(self)
			if _cells[_cell].is_empty():
				_cells.erase(_cell)
			_cell = Vector2i.MAX

	func _exit_tree() -> void:
		_unlink()

var oil_reaction: OilReaction
var outing: RefCounted
var _body_frame := -1
var hydrate: Dictionary = {}
var eat_target: Pickup
var _target_carried := false
var terrain: Node3D
var player: Node3D
var settings: Dictionary
var carried: Array[Pickup] = []
var space_bag: Array[Pickup] = []
var loose: Array[Pickup] = []
var _pickup_cells := {}
var water: Dictionary
var show_backpack := false
var in_settlement := false
var visited := {}
var processing: RefCounted
var food_override := ""
var _damage := FallDamage.new()
var guard: Node
var feedback := preload("res://scripts/slime_forms/hit_feedback.gd").new()
var _revive: Timer
var _cargo_material: ShaderMaterial
var _meshes: Dictionary = {}


func setup(owner_player: Node3D, water_config: Dictionary, items := {}) -> void:
	add_child(feedback)
	player = owner_player
	water = water_config
	settings = JSON.parse_string(FileAccess.get_file_as_string(SettingsPath))
	settings.types = ItemTable.course_items() if items.is_empty() else items
	if items.has("oil_fruit"):
		oil_reaction = OilReaction.new(get_parent().catalog.oil_reaction)
	_damage.injured.connect(func(cause: String):
		Sounds.play_at(self, cause, player.body.body_center())
		injured.emit()
	)
	_revive = Timer.new()
	_revive.one_shot = true
	_revive.timeout.connect(Sounds.play_ui.bind(self, "revive"))
	add_child(_revive)
	player.form_changed.connect(_switch_body)
	player.spawned.connect(func(_at: Vector3): feedback.clear_surface())
	_switch_body(player.form_id, player.body)


func item_label(kind: String) -> String:
	return settings.types[kind].get("label", kind.capitalize())


func pickup_mesh(kind: String) -> Mesh:
	if not _meshes.has(kind):
		_meshes[kind] = CargoView.pickup_mesh(kind, settings.types[kind])
	return _meshes[kind]


func add_item(kind: String, at: Vector3) -> Pickup:
	var spec: Dictionary = settings.types[kind]
	var item := Pickup.new()
	item.kind = kind
	item.model_id = spec.get("model_id", "")
	item.shape = spec.get("shape", kind)
	if item.shape == "blob":
		item.crush = 1.0
	item.mass = spec.mass_kg
	item.radius = spec.radius_m
	item.displaced = 4.0 / 3.0 * PI * pow(item.radius, 3.0)
	item.color = Color(spec.color)
	item.crush_color = item.color
	item.position = at
	item.collision_layer = PhysicsLayers.PICKUP
	item.collision_mask = PhysicsLayers.WORLD
	var collider := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = item.radius
	collider.shape = shape
	item.add_child(collider)
	var visual := MeshInstance3D.new()
	visual.mesh = pickup_mesh(kind)
	item.cargo_tile = visual.mesh.get_meta("cargo_tile", 0)
	# The low piles are only a few centimetres high. Avoid redrawing every kernel
	# and filament into each shadow cascade. They still receive terrain shadows.
	if item.cargo_tile > 0:
		item.rest_offset = maxf(0.0, item.radius - visual.mesh.get_aabb().size.y * 0.5)
	if not is_zero_approx(item.rest_offset):
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.add_child(visual)
	item.tree_entered.connect(item.track.bind(_pickup_cells))
	add_child(item)
	if not water.is_empty():
		item.water_motion = RigidWater.new()
		item.water_motion.passive = true
		item.water_motion.configure(item, collider, water, spec.buoyancy_density, 3.0, null)
	loose.append(item)
	return item


func take_damage(amount: float) -> void:
	_damage.record_damage(amount)


func receive_attack(amount: float, incoming: Vector3, reflect: Callable, point := Vector3.INF) -> void:
	if not guard or not guard.intercept(amount, incoming, reflect, point):
		take_damage(amount)


## Call once after movement. A contact belongs to the sampled body only.
func step_oil(delta: float, contact_local := Vector3.INF, sampled_body := RID(), power := 1.0) -> bool:
	if oil_reaction == null or get_tree().paused or delta <= 0.0 or _body_frame == Engine.get_physics_frames():
		return false
	var primitive: bool = player.form_id == "primitive"
	var was_burning := oil_reaction.burning
	var loss := oil_reaction.step(delta)
	if primitive and not was_burning:
		var valid: bool = sampled_body == player.body.body_rid()
		loss += oil_reaction.receive_heat(delta, contact_local if valid else Vector3.INF, power)
	if loss > 0.0:
		_damage.record_damage(loss, "scald")
	return not was_burning and oil_reaction.burning


func _physics_process(delta: float) -> void:
	if _damage.needs_respawn(player, settings):
		respawn(true)
	var at_station: bool = player.station != null and player.station.menu.visible
	if Input.is_action_just_pressed("cargo_collect"):
		if player.station and player.station.interact():
			at_station = true
		else:
			collect_nearest()
	if not at_station:
		if Input.is_action_just_pressed("cargo_release") and not carried.is_empty():
			release_last()
		if Input.is_action_just_pressed("cargo_eat"):
			eat_resource()
	var ready: Array[Pickup] = []
	for item in loose:
		# Fruit still attached to a plant and other fixed sockets cannot float
		# or soak. Released items resume water queries on this same tick.
		if item.freeze:
			continue
		if not is_zero_approx(item.rest_offset):
			# Keep a released pile resting on the bottom of its rolling sphere.
			var view := item.get_child(1) as MeshInstance3D
			view.global_basis = Basis.IDENTITY
			view.global_position = item.global_position - Vector3.UP * item.rest_offset
		if item.water_motion != null and item.water_motion.pickup_touches_water():
			item.water_motion.step(delta)
		if not hydrate.is_empty() and hydrate.inputs.has(item.kind):
			item.wet_time = item.wet_time + delta if _wet_seed(item) else 0.0
			var progress := clampf(item.wet_time / hydrate.required_work, 0.0, 1.0)
			var seed := item.get_child(1) as MeshInstance3D
			seed.scale = Vector3.ONE * lerpf(1.0, 1.6, progress)
			seed.global_position += Vector3.UP * item.rest_offset * progress
			if item.wet_time + 0.000001 >= hydrate.required_work:
				ready.append(item)
	for seed in ready:
		if seed in loose and not seed.is_queued_for_deletion() and _wet_seed(seed):
			loose.erase(seed)
			var gel := add_item(hydrate.output, seed.position)
			gel.linear_velocity = seed.linear_velocity
			gel.angular_velocity = seed.angular_velocity
			Sounds.play_at(self, "soak", gel.global_position)
			seed.queue_free()
	if not hydrate.is_empty():
		eat_target = _food_target()
		_target_carried = eat_target != null and eat_target in carried
	if player.body.has_method("body_surface_mesh"):
		CargoPhysics.step(player.body, carried, delta)
	if processing != null:
		processing.step(delta)
	if _cargo_material != null:
		CargoView.draw(_cargo_material, player.body, carried, show_backpack, player.volume_ratio,
				settings.cargo_sway, delta)


func _over_water(at: Vector3) -> bool:
	var lake: bool = absf(at.x) <= water.width * 0.5 and at.z >= water.ramp_end_z and at.z <= water.entry_z
	var valley: Rect2 = water.get("valley_area", Rect2())
	return (lake or valley.has_point(Vector2(at.x, at.z))) and terrain.height_at(at.x, at.z) < water.level


func touches_water(body: Node3D) -> bool:
	var at: Vector3 = body.body_center()
	if not _over_water(at):
		return false
	var slime := body.get_node_or_null("Slime")
	if slime and is_instance_valid(slime.water_sampler):
		var contacts: Node = slime.water_sampler.contacts
		return contacts.wet and at.y - body.body_extent(Vector3.DOWN) <= water.level + contacts.lift
	return at.y - body.body_extent(Vector3.DOWN) <= water.level


func _wet_seed(item: Pickup) -> bool:
	return _over_water(item.global_position) and item.water_motion.submerged_fraction() > 0.0


func carry_slot_limit() -> int:
	return mini(int(settings.carry_slots), player.profiles[player.form_id].inventory_slots)


func inventory_summary() -> Dictionary:
	var counts := {}
	var kinds: Array[String] = []
	var ids: Array[int] = []
	var mass := 0.0
	var displaced := 0.0
	for item in carried:
		kinds.append(item.kind)
		ids.append(item.get_instance_id())
		counts[item.kind] = counts.get(item.kind, 0) + 1
		mass += item.mass
		displaced += item.displaced
	counts.make_read_only()
	kinds.make_read_only()
	ids.make_read_only()
	var summary := {
		"ids": ids,
		"kinds": kinds, "counts": counts, "used": carried.size(), "slots": carry_slot_limit(),
		"mass_kg": mass, "displaced_m3": displaced,
	}
	summary.make_read_only()
	return summary


func select_items(amounts: Dictionary, excluded := []) -> Array:
	var needed := amounts.duplicate()
	var selected := []
	for item in carried:
		if item in excluded or not needed.has(item.kind):
			continue
		selected.append(item)
		needed[item.kind] -= 1
		if needed[item.kind] == 0:
			needed.erase(item.kind)
	return selected if needed.is_empty() else []


func consume_carried(kind: String, count: int) -> bool:
	return count > 0 and consume_items(select_items({kind: count}))


func consume_items(items: Array) -> bool:
	if items.is_empty() or not owns_items(items):
		return false
	_remove_inputs(items)
	_update_load()
	return true


func owns_items(items: Array) -> bool:
	var seen := {}
	for item in items:
		if not is_instance_valid(item) or not carried.has(item) or seen.has(item):
			return false
		seen[item] = true
	return true


func _remove_inputs(items: Array) -> void:
	for item in items:
		carried.erase(item)
		item.queue_free()


func collect_nearest() -> bool:
	var item := _nearby([])
	if collect_item(item):
		return true
	return outing != null and outing.pickup(item)


func collect_item(item: Pickup) -> bool:
	if item == null or not loose.has(item):
		return false
	if not _fits(item.displaced, []):
		return false
	var at := item.global_position
	var cue: String = "harvest" if item.cultivated else PICK_SOUNDS.get(item.kind, "")
	loose.erase(item)
	_attach(item)
	if not cue.is_empty():
		Sounds.play_at(self, cue, at)
	swallowed.emit(player.body.body_center(), false)
	return true


func _fits(displaced: float, removed: Array) -> bool:
	if carried.size() - removed.size() >= carry_slot_limit():
		return false
	var total := displaced
	for previous in carried:
		if previous not in removed:
			total += previous.displaced
	var volume: float = settings.base_capacity_m3 * player.volume_ratio
	return total <= volume * float(settings.capacity_ratio)


func _attach(item: Pickup) -> void:
	_pack(item)
	carried.append(item)
	CargoPhysics.attach(item, player.body, carried.size() - 1, carry_slot_limit())
	_update_load()


func restore_item(row: Dictionary, on_body: bool) -> Pickup:
	var item := add_item(row.kind, player.body.body_center())
	item.delivery_pending = row.pending
	item.mill_culture = row.get("culture", false)
	loose.erase(item)
	if on_body:
		_attach(item)
	else:
		_pack(item)
	return item


func _pack(item: Pickup) -> void:
	item.cultivated = false
	item.collect_only = false
	item.wet_time = 0.0
	item.freeze = true
	item.collision_layer = PhysicsLayers.NONE
	item.collision_mask = PhysicsLayers.NONE
	item.visible = false
	# Remove the plot's display offset before storing or dropping this item.
	item.get_child(1).transform = Transform3D.IDENTITY
	item.gel_offset = Vector3.ZERO
	item.gel_tail = Vector3.ZERO


func transform_cargo(inputs: Array, kind: String, tools := []) -> bool:
	if inputs.is_empty() or not owns_items(inputs + tools):
		return false
	var radius: float = settings.types[kind].radius_m
	if not _fits(4.0 / 3.0 * PI * pow(radius, 3.0), inputs):
		return false
	var product := add_item(kind, player.body.body_center())
	loose.erase(product)
	var offset := Vector3.ZERO
	var tail := Vector3.ZERO
	for item in inputs:
		product.delivery_pending = product.delivery_pending or item.delivery_pending
		offset += item.gel_offset
		tail += item.gel_tail
	_remove_inputs(inputs)
	_attach(product)
	# Continue the ingredients' path instead of flashing at the body centre.
	product.gel_offset = offset / inputs.size()
	product.gel_tail = tail / inputs.size()
	if kind in RECIPE_SOUNDS:
		Sounds.play_at(self, RECIPE_SOUNDS[kind], player.body.body_center())
	return true


func enable_space_bag() -> void:
	space_bag.resize(8)


func reorder_space_bag(source: int, target: int) -> void:
	var held := space_bag[source]
	space_bag[source] = space_bag[target]
	space_bag[target] = held
	inventory_changed.emit(inventory_summary())


## An empty player slot has ID zero. Check the resulting load before changing either bag.
func exchange_space_item(player_id: int, space_index: int) -> bool:
	if space_index < 0 or space_index >= space_bag.size():
		return false
	var outgoing: Pickup
	if player_id != 0:
		for item in carried:
			if item.get_instance_id() == player_id:
				outgoing = item
				break
		if outgoing == null:
			return false
	var incoming := space_bag[space_index]
	if incoming == null and outgoing == null:
		return false
	if incoming != null and not _fits(incoming.displaced, [outgoing] if outgoing else []):
		return false
	if outgoing != null:
		carried.erase(outgoing)
		outgoing.motion = null
	space_bag[space_index] = outgoing
	if incoming != null:
		_attach(incoming)
	else:
		_update_load()
	return true


func store_last(storage: Array, limit: int) -> bool:
	if carried.is_empty() or storage.size() >= limit:
		return false
	var item: Pickup = carried.pop_back()
	item.motion = null
	storage.append(item)
	_update_load()
	Sounds.play_ui(self, "pack_store")
	return true


func retrieve_last(storage: Array) -> bool:
	if storage.is_empty() or not _fits(storage.back().displaced, []):
		return false
	_attach(storage.pop_back())
	Sounds.play_ui(self, "pack_take")
	return true


func _food_target() -> Pickup:
	var kind := food_override
	if kind.is_empty():
		kind = player.profiles[player.form_id].get("food_kind", player.form_id)
	var kinds := [kind]
	if player.form_id == "primitive":
		if not hydrate.is_empty():
			var gel := _select_food([hydrate.output])
			if gel:
				return gel
		if oil_reaction != null:
			kinds.append(oil_reaction.settings.item_id)
		if settings.types.has("oatcake"):
			kinds.append("oatcake")
	return _select_food(kinds)


func _select_food(kinds: Array) -> Pickup:
	var nearby := _nearby(kinds)
	if nearby:
		return nearby
	for index in range(mini(carried.size(), carry_slot_limit()) - 1, -1, -1):
		var item := carried[index]
		if item.kind in kinds and not item.collect_only and not item.is_queued_for_deletion():
			return item
	return null


func eat_resource() -> bool:
	var item := _food_target()
	if item == null or get_tree().paused:
		return false
	if not hydrate.is_empty():
		if not is_instance_valid(eat_target) or item != eat_target or (item in carried) != _target_carried:
			return false
		if item.kind == hydrate.output:
			if player.gel_time_left > 0.0:
				return false
			player.gel_time_left = player.evolution.digestion_s
			eat_target = null
			loose.erase(item)
			_remove_inputs([item])
			_update_load()
			swallowed.emit(player.body.body_center(), true)
			return true
	var oily: bool = oil_reaction != null and item.kind == oil_reaction.settings.item_id
	var growth := float(settings.growth_per_item)
	if oily:
		if not oil_reaction.can_eat():
			return false
		growth = settings.types[item.kind].nutrition / 100.0
	elif player.volume_ratio >= float(settings.maximum_volume):
		return false
	if item.kind == "oatcake":
		growth = settings.types[item.kind].nutrition / 100.0
	var target := minf(player.volume_ratio + growth, settings.maximum_volume)
	# Growth can replace the body before the new vertices have world positions.
	var at: Vector3 = player.body.body_center()
	if target > player.volume_ratio and not player.resize(target):
		return false
	if oily:
		oil_reaction.start_meal()
	eat_target = null
	carried.erase(item)
	loose.erase(item)
	item.queue_free()
	_update_load()
	swallowed.emit(at, true)
	return true


func reachable_pickup() -> Pickup:
	var item := _nearby([])
	return item if item and _fits(item.displaced, []) else null


## Use the same release clearance, path and velocity for a key cue and the actual spit.
func release_preview() -> Dictionary:
	if carried.is_empty():
		return {}
	var item: Pickup = carried.back()
	var camera := get_viewport().get_camera_3d()
	var forward := -camera.global_basis.z if camera != null else Vector3.FORWARD
	forward.y = 0.28
	forward = forward.normalized()
	var center: Vector3 = player.body.body_center()
	var distance: float = player.body.body_extent(forward) + item.radius + settings.release_clearance_m
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = item.get_child(0).shape
	query.transform.origin = center + forward * distance
	query.collision_mask = PhysicsLayers.WORLD
	query.exclude = [player.body.body_rid()]
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		return {}
	query.transform.origin = center
	query.motion = forward * distance
	if space.cast_motion(query)[0] < 1.0:
		return {}
	return {"at": center + forward * distance,
			"velocity": player.body.body_velocity() + forward * float(settings.spit_speed_mps)}


func release_last() -> bool:
	var shot := release_preview()
	if shot.is_empty():
		return false
	var center: Vector3 = player.body.body_center()
	var item: Pickup = carried.pop_back()
	_release(item, shot.at, shot.velocity)
	_update_load()
	Sounds.play_at(self, "spit", center)
	spat.emit(item)
	return true


func _nearby(kinds: Array) -> Pickup:
	var nearest: Pickup
	var reach := float(settings.reach_m)
	var distance := reach * reach
	var center: Vector3 = player.body.body_center()
	var space := get_world_3d().direct_space_state
	var local := to_local(center)
	var extent := Vector3.ONE * reach / global_basis.get_scale().abs()
	var first := Pickup.cell_for(local - extent)
	var last := Pickup.cell_for(local + extent)
	var best_index := -1
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for item: Pickup in _pickup_cells.get(Vector2i(x, z), {}):
				if item.is_queued_for_deletion() or (not kinds.is_empty() and (item.kind not in kinds or item.collect_only)):
					continue
				var d := center.distance_squared_to(item.global_position)
				if d > distance:
					continue
				# Storage, companions and harvesters can change ownership in this tick.
				# Preserve the original last-in-list winner at equal distance.
				var index := loose.find(item)
				if index < 0 or (d == distance and index < best_index):
					continue
				var query := PhysicsRayQueryParameters3D.create(center, item.global_position, PhysicsLayers.WORLD, [player.body.body_rid()])
				if space.intersect_ray(query).is_empty():
					distance = d
					best_index = index
					nearest = item
	return nearest


func _switch_body(id: String, body: Node3D) -> void:
	_body_frame = Engine.get_physics_frames()
	feedback.bind_body(id, body)
	if oil_reaction != null and id != "primitive":
		oil_reaction.leave_primitive()
	body.connect("landed", _damage.record_landing)
	_cargo_material = null
	if body.has_method("body_surface_mesh"):
		_cargo_material = body.body_surface_material()
		if settings.types.has("berry"):
			_cargo_material.set_shader_parameter("cargo_atlas", load("res://assets/models/pickups/cargo.res"))
	for i in carried.size():
		CargoPhysics.attach(carried[i], body, i, carry_slot_limit())


func _update_load() -> void:
	var load_summary := inventory_summary()
	if oil_reaction:
		oil_reaction.set_carried(load_summary.counts.has(oil_reaction.settings.item_id))
	player.apply_load(load_summary.mass_kg)
	inventory_changed.emit(load_summary)


func respawn(fatal := false) -> void:
	if guard:
		guard.reset()
	# Keep both notes audible across the instantaneous checkpoint teleport.
	_revive.stop()
	if fatal:
		died.emit()
		Sounds.play_ui(self, "death")
		_revive.start(0.48)
	eat_target = null
	if oil_reaction != null:
		oil_reaction.reset()
	var spot: Vector3 = player.body.body_center()
	var count := carried.size()
	while not carried.is_empty():
		var item: Pickup = carried.pop_back()
		var angle := TAU * float(carried.size()) / float(count)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		_release(item, spot, Vector3.UP + direction)
	_damage.reset()
	_update_load()
	player.volume_ratio = settings.default_volume
	player.spawn(player.form_id, player.checkpoint)


func _release(item: Pickup, at: Vector3, velocity: Vector3) -> void:
	item.global_position = at
	item.visible = true
	item.collision_layer = PhysicsLayers.PICKUP
	item.collision_mask = PhysicsLayers.WORLD
	item.freeze = false
	item.linear_velocity = velocity
	loose.append(item)
