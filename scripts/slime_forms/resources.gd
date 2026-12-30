extends Node3D

signal inventory_changed(summary: Dictionary)
signal capacity_changed
signal spat(item: Pickup)
signal swallowed(at: Vector3, digested: bool)
signal injured
signal died

const Objects := preload("res://scripts/world/world_object.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const Queries := preload("res://scripts/activity/physics_batch.gd")
const Spatial := preload("res://scripts/activity/spatial_index.gd")
const CargoInput := preload("res://scripts/slime_forms/cargo_input.gd")
const CargoPhysics := preload("res://scripts/slime_forms/cargo_physics.gd")
const CargoView := preload("res://scripts/slime_forms/cargo_view.gd")
const ItemTable := preload("res://scripts/slime_forms/item_table.gd")
const FallDamage := preload("res://scripts/slime_forms/fall_damage.gd")
const RigidWater := preload("res://scripts/environment/rigid_water_body.gd")
const OilReaction := preload("res://scripts/slime_forms/oil_reaction.gd")
const SettingsPath := "res://data/gameplay/carry.tres"
const Sounds := preload("res://data/GameAudio.tres")
const PICK_SOUNDS := {
	"berry": "pick_fruit", "oil_fruit": "pick_fruit",
	"grain": "pick_grain", "chia_seed": "pick_grain",
	"oats": "pick_grain", "oatcake": "pick_grain", "mill_amber": "pick_stone",
	"mushroom": "pick_fungus", "mycelium": "pick_fungus",
	"stone": "pick_stone", "clay": "pick_clay", "wood": "pick_grain",
	"pine_resin": "pick_grain", "glazed_ring": "pick_clay", "native_copper": "pick_stone",
	"river_pearl": "pick_stone", "lock_token": "pick_stone",
}
const RECIPE_SOUNDS := {
	"flour": "grind", "pulp": "pulp", "gel": "soak", "mash": "blend", "substrate": "substrate",
}

class Pickup extends RigidBody3D:
	const Plot := preload("res://scripts/slime_forms/crop_plot.gd")
	const CELL_SIZE := 4.0
	var object_key: String
	var entity := 0
	var registry: SlimeECS
	var binding_owner: Node
	# Private cargo belongs to one actor or container. The world binding
	# stays with Resources even while the item is packed.
	var _holder: Variant
	var _in_transfer := false
	# Registered only for a seated crop. This marks work for the garden
	# step. It never changes plot items, growth clocks or visible effects.
	var _seat: Plot

	var _index: Spatial
	var handle: int:
		get:
			return entity if _index else 0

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
	var water_motion: RigidWater
	var wet_time := 0.0

	# Materialize the optional delayed-action binding only when a caller asks.
	func world_binding() -> RefCounted:
		if not registry or not registry.alive(entity) or not is_instance_valid(binding_owner):
			return null
		if not Objects.bind(binding_owner, self, kind, object_key,
				{&"pickup": _pickup}):
			return null
		var binding: Objects = get_meta(Objects.META)
		binding.entity = entity
		return binding

	func _pickup(epoch := -1) -> bool:
		return binding_owner._collect_bound(self, entity, epoch)

	func assign_identity(store: SlimeECS, host: Node, key: String) -> void:
		if entity:
			if _index:
				_index.remove(entity)
			if has_meta(Objects.META):
				get_meta(Objects.META).release(binding_owner)
			registry.destroy(entity)
		registry = store
		binding_owner = host
		object_key = key
		entity = store.spawn({&"pickup": null, &"view": get_instance_id()}, "pickup/" + key)
		if _index and entity:
			track(_index)

	func track(index: Spatial) -> void:
		_index = index
		if not index.insert(self, position, radius, entity):
			_index = null
			push_error("Invalid pickup index registration")
			return
		set_notify_local_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE and registry and entity:
			if has_meta(&"outdoor_wood") and is_instance_valid(binding_owner):
				binding_owner.branches.erase(self)
			# free() can arrive before _exit_tree. Remove the row while its ID is live.
			_untrack()
			registry.destroy(entity)
			entity = 0
		if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and handle:
			_index.relocate(handle, position)

	func _exit_tree() -> void:
		if water_motion:
			water_motion.clear_rest()
		_untrack()

	func _untrack() -> void:
		if _index:
			_index.remove(entity)
			_index = null

var oil_reaction: OilReaction
var outing: RefCounted
var colony: Node3D
var _body_frame := -1
var _dry := RigidWater.DryPickups.new()
var hydrate: Dictionary = {}:
	set(value):
		hydrate = value
		_dry.samples.clear()
		for item in loose:
			_set_water_policy(item)
var eat_target: Pickup
var _target_carried := false
var terrain: Node3D
var player: Node3D
var settings: Dictionary
var carried: Array[Pickup] = []
var space_bag: Array[Pickup] = []
var loose: Array[Pickup] = []
var branches: Array[Pickup] = []
# Stable insertion order is independent of the spatial index's dense row.
# Only _publish_loose and _withdraw_loose change membership.
var _loose_order: Dictionary[Pickup, int] = {}
# Select once when the world is built. The reference route remains available for replay.
var local_food := OS.get_environment("SLIME_ECS_LOCAL_FOOD") != "0"
var _next_order := 0
var _spawn_sequence := 0
var _entities: SlimeECS
var environment := preload("res://scripts/activity/environment.gd").new()
const Activity := preload("res://scripts/activity/runtime.gd")
var _activity: Activity
var _pickup_index: Spatial
var _candidates := PackedInt64Array()
var _sample_items: Array[Pickup] = []
# Indices into this sample, never dense spatial rows (which can swap on removal).
var _in_reach := PackedInt32Array()
var _in_light := PackedInt32Array()
var _distances := PackedFloat64Array()
var _light_distances := PackedFloat64Array()
var _sample_center := Vector3.INF
var _sample_transform: Transform3D
var _sample_revision := -1
var _sample_reach := -1.0
var _sample_tick := -1
var water: Dictionary
var show_backpack := false
var in_settlement := false
var visited := {}
var discover_buildings: Callable
var pickup_hint := preload("res://scripts/slime_forms/pickup_prompt.gd").new()
var pickup_card := preload("res://scripts/slime_forms/pickup_card.gd").new()
var _pickup_light := preload("res://scripts/slime_forms/pickup_light.gd").new()
var processing: RefCounted
var food_override := ""
var _damage := FallDamage.new()
var kilns: Array[Node3D] = []
var resonance: Node3D
var guard: Node
var feedback := preload("res://scripts/slime_forms/hit_feedback.gd").new()
var _revive: Timer
var _cargo_material: ShaderMaterial
var _pulse: Tween
var _release_count := 0
var _meshes: Dictionary = {}


func _init_index() -> void:
	if not _entities:
		_entities = Activity.store_for(self)
		_pickup_index = Spatial.new(Pickup.CELL_SIZE, _entities)


func pickup_entity(key: String) -> int:
	return _entities.resolve_key("pickup/" + key) if _entities and key else 0


## Resolve a retained intent from the current spatial row. Ownership and
## diet still have to be checked at the action point, even for a live row.
func pickup_for(entity: int) -> Pickup:
	var row := _pickup_index.slot(entity) if _pickup_index else -1
	if row < 0 or not _entities.alive(entity):
		return null
	var item: Pickup = _pickup_index.members[row]
	return item if is_instance_valid(item) and item.entity == entity and not item.is_queued_for_deletion() else null


func _current(item: Variant) -> bool:
	return is_instance_valid(item) and item is Pickup and not item.is_queued_for_deletion() \
			and item.binding_owner == self and _entities != null and item.registry == _entities and item.get_parent() == self \
			and _entities.alive(item.entity) and pickup_entity(item.object_key) == item.entity \
			and _entities.read(item.entity, &"view") == item.get_instance_id()


func is_loose(item: Variant) -> bool:
	if _activity and _activity.audit:
		_activity.audit.food.membership += 1
	return is_instance_valid(item) and _loose_order.has(item) and _current(item)


## The garden tracks the physical yield at a socket. Only the resource
## owner can change loose membership. A claim still requires _current().
func fixed_loose(item: Variant) -> bool:
	return is_instance_valid(item) and _loose_order.has(item) and item.freeze and not item.is_queued_for_deletion()


func _available_loose(item: Pickup) -> bool:
	return _current(item) and not item._in_transfer and not item.has_meta(&"wetland_carrier")


func can_take_loose(item: Variant, expected_entity := 0) -> bool:
	if _activity and _activity.audit:
		_activity.audit.food.membership += 1
	return is_instance_valid(item) and item is Pickup and _loose_order.has(item) and _available_loose(item) \
			and (not expected_entity or item.entity == expected_entity)


func _publish_loose(item: Pickup) -> void:
	item._holder = null
	_next_order += 1
	_loose_order[item] = _next_order
	loose.append(item)
	if item.has_meta(&"outdoor_wood"):
		branches.append(item)
	# Cancel a same-step round trip only if the entire yield came back
	# to its original plot. A checkpoint may already have reassigned it.
	var plot := item._seat
	if plot and item.freeze and plot.items.size() == plot.seats.size():
		for other in plot.items:
			if not fixed_loose(other) or other._seat != plot:
				return
		plot.changes.cancel(plot.order)


func _withdraw_loose(item: Pickup, holder: Variant) -> void:
	_loose_order.erase(item)
	loose.erase(item)
	if item.has_meta(&"outdoor_wood"):
		branches.erase(item)
	item._holder = holder
	if item._seat:
		item._seat.changes.mark(item._seat.order)


func thaw_loose(item: Variant) -> bool:
	if not can_take_loose(item) or not item.freeze:
		return false
	item.freeze = false
	if item._seat:
		item._seat.changes.mark(item._seat.order)
	return true


func hold_loose(item: Variant, holder: Object, expected_entity := 0) -> bool:
	if not is_instance_valid(holder) or not can_take_loose(item, expected_entity):
		return false
	if holder is Node and _activity and Activity.find(holder) != _activity:
		return false
	_withdraw_loose(item, holder)
	return true


func return_held(item: Variant, holder: Object) -> bool:
	if not is_instance_valid(holder) or not _current(item) or item._in_transfer or not is_same(item._holder, holder):
		return false
	_publish_loose(item)
	return true


## Validate the complete dinner before returning either serving. No callbacks
## run between the check and the ordered membership changes.
func return_dinner(items: Array, holder: Node) -> bool:
	if not is_instance_valid(holder) or items.is_empty():
		return false
	for i in items.size():
		var item: Variant = items[i]
		if not _current(item) or item._in_transfer or not is_same(item._holder, holder) or items.find(item) != i:
			return false
	for item in items:
		_publish_loose(item)
	return true


## Loading a checkpoint invalidates transient beaver reservations. The
## previous carrier cannot commit the old handle after identity restoration.
func hold_for_restore(item: Variant, restorer: RefCounted) -> bool:
	if not restorer or not is_loose(item) or item._in_transfer:
		return false
	if item.has_meta(&"wetland_carrier"):
		if item.kind != "wood" or not item.has_meta(&"outdoor_wood"):
			return false
		item.remove_meta(&"wetland_carrier")
	_withdraw_loose(item, restorer)
	return true


func pack_loose(item: Variant, storage: Array, limit: int) -> bool:
	if storage.size() >= limit or storage.is_read_only() or is_same(storage, loose) or is_same(storage, carried) \
			or not can_take_loose(item) or item in storage:
		return false
	_withdraw_loose(item, storage)
	storage.append(item)
	item._in_transfer = true
	_pack(item)
	item._in_transfer = false
	return true


func consume_stored(item: Variant, storage: Array, expected_entity: int) -> bool:
	if storage.is_read_only() or is_same(storage, carried) or is_same(storage, space_bag) \
			or not _current(item) or item.entity != expected_entity or item._in_transfer \
			or not is_same(item._holder, storage) or storage.count(item) != 1:
		return false
	storage.erase(item)
	item._holder = null
	item.queue_free()
	return true


func consume_loose(item: Variant, expected_entity := 0) -> bool:
	if not can_take_loose(item, expected_entity):
		return false
	_withdraw_loose(item, null)
	item.queue_free()
	return true


## Only loose outdoor wood belongs to the wetland roster. The logical
## origin survives temporary custody, but packing turns it into ordinary wood.
func set_branch(item: Pickup, eligible: bool) -> void:
	if not _current(item) or item.kind != "wood" or item.has_meta(&"outdoor_wood") == eligible:
		return
	if eligible:
		item.set_meta(&"outdoor_wood", true)
		item.set_meta(&"kind", "stick")
		if _loose_order.has(item):
			branches.append(item)
	else:
		if _loose_order.has(item):
			branches.erase(item)
		item.remove_meta(&"outdoor_wood")
		item.remove_meta(&"kind")


func claim_wood(item: Variant, carrier: Node) -> bool:
	if not is_instance_valid(carrier) or carrier.is_queued_for_deletion() or not can_take_loose(item) or item.kind != "wood" \
			or not item.has_meta(&"outdoor_wood") or item.get_meta(&"protected", false) \
			or Activity.find(carrier) != _activity:
		return false
	item.set_meta(&"wetland_carrier", carrier.get_instance_id())
	return true


func release_wood(item: Variant, carrier: Node, expected_entity: int) -> bool:
	if not is_instance_valid(carrier) or not is_loose(item) or item.entity != expected_entity \
			or not item.has_meta(&"outdoor_wood") or item.get_meta(&"wetland_carrier", 0) != carrier.get_instance_id():
		return false
	item.remove_meta(&"wetland_carrier")
	return true


func deliver_wood(item: Variant, carrier: Node, expected_entity: int) -> bool:
	# Release remains available for exit cleanup. Only a live local carrier can deliver.
	if not is_instance_valid(carrier) or carrier.is_queued_for_deletion() or Activity.find(carrier) != _activity:
		return false
	if not is_instance_valid(item) or not item is Pickup or item.get_meta(&"protected", false) \
			or not release_wood(item, carrier, expected_entity):
		return false
	_withdraw_loose(item, null)
	item.collision_layer = PhysicsLayers.NONE
	item.collision_mask = PhysicsLayers.NONE
	return true


func restore_held(kind: String, at: Vector3, holder: Object) -> Pickup:
	if not is_instance_valid(holder) or (holder is Node and _activity and Activity.find(holder) != _activity):
		return null
	var item := _create_item(kind, at)
	if item:
		item.freeze = true
		item._holder = holder
	return item


func setup(owner_player: Node3D, water_config: Dictionary, items := {}) -> void:
	_activity = Activity.find(self) as Activity
	_init_index()
	add_child(feedback)
	var prompts := CanvasLayer.new()
	prompts.layer = 1
	add_child(prompts)
	prompts.add_child(pickup_hint)
	prompts.add_child(pickup_card)
	player = owner_player
	water = water_config
	_pickup_light.water_level = water.get("level", -INF)
	settings = preload(SettingsPath).to_row()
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


func _fresh_key(kind: String, at: Vector3) -> String:
	_spawn_sequence += 1
	var key := "%s/%s/%d" % [kind, at, _spawn_sequence]
	while pickup_entity(key):
		_spawn_sequence += 1
		key = "%s/%s/%d" % [kind, at, _spawn_sequence]
	return key


func restore_identity(item: Pickup, restored_key: String) -> void:
	# A fresh PCG drop can occupy a saved cargo key before the checkpoint is applied.
	# The restored item keeps its key. Reissue only the generated binding.
	_init_index()
	var previous := pickup_entity(restored_key)
	if previous and previous != item.entity:
		var existing := instance_from_id(_entities.read(previous, &"view")) as Pickup
		if existing:
			existing.assign_identity(_entities, self, _fresh_key(existing.kind, existing.position))
		else:
			_entities.destroy(previous)
	item.assign_identity(_entities, self, restored_key if restored_key else _fresh_key(item.kind, item.position))


func add_item(kind: String, at: Vector3, restored_key := "") -> Pickup:
	var item := _create_item(kind, at, restored_key)
	if item:
		_publish_loose(item)
	return item


## Prepare directly into private custody for crafting and restore. No
## transient loose member or gameplay notification is visible to readers.
func _create_item(kind: String, at: Vector3, restored_key := "") -> Pickup:
	if not settings.types.has(kind):
		return null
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
	if item.cargo_tile > 0 or item.shape == "branch":
		item.rest_offset = maxf(0.0, item.radius - visual.mesh.get_aabb().size.y * 0.5)
	if not is_zero_approx(item.rest_offset):
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.add_child(visual)
	preload("res://scripts/environment/survival_finish.gd").mark(item, "pickup_body")
	restore_identity(item, restored_key)
	item.tree_entered.connect(item.track.bind(_pickup_index))
	if not item.entity:
		item.free()
		push_error("Failed to allocate pickup identity for %s" % kind)
		return null
	add_child(item)
	if not water.is_empty():
		item.water_motion = RigidWater.new()
		item.water_motion.passive = true
		item.water_motion.configure(item, collider, water, spec.buoyancy_density, 3.0, null)
		_set_water_policy(item)
	return item


func _set_water_policy(item: Pickup) -> void:
	if item.water_motion:
		var exempt: bool = not is_zero_approx(item.rest_offset) or (not hydrate.is_empty() and hydrate.inputs.has(item.kind))
		item.water_motion.dry_pickups = null if exempt else _dry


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
	var valid: bool = primitive and not was_burning and sampled_body == player.body.body_rid()
	var loss := oil_reaction.step_in_field(delta, contact_local if valid else Vector3.INF, power, primitive)
	if loss > 0.0:
		_damage.record_damage(loss, "scald")
	return not was_burning and oil_reaction.burning


func _physics_process(delta: float) -> void:
	if _damage.needs_respawn(player, settings):
		respawn(true)
	CargoInput.step(self)
	var ready: Array[Pickup] = []
	# Rebuild after input, so a pickup released above is processed this step.
	var moving := _dry.select(loose)
	var water_view := _dry.view
	if Queries.pickups and not moving.is_empty():
		Queries.pickups.pickup_step(loose, moving, water_view, delta, _step_pickup.bind(delta, water_view, ready))
	else:
		for index in moving:
			_step_pickup(loose[index], delta, water_view, ready)
	for seed in ready:
		if can_take_loose(seed) and _wet_seed(seed):
			var gel := _create_item(hydrate.output, seed.position)
			if not gel:
				continue
			if not consume_loose(seed):
				gel.free()
				continue
			gel.linear_velocity = seed.linear_velocity
			gel.angular_velocity = seed.angular_velocity
			_publish_loose(gel)
			Sounds.play_at(self, "soak", gel.global_position)
	if not hydrate.is_empty():
		eat_target = _food_target()
		_target_carried = eat_target != null and eat_target in carried
	if player.body.has_method("body_surface_mesh"):
		CargoPhysics.step(player.body, carried, delta)
	if processing != null:
		processing.step(delta)
	if _cargo_material != null:
		CargoView.draw(_cargo_material, player.body, carried, show_backpack, player.body_volume_ratio,
				settings.cargo_sway, delta)
	var target := _update_pickup_hint()
	var sample := observe_environment()
	var lights := _light_candidates(sample.center)
	_pickup_light.step(delta, sample.center, lights, target, _light_distances)


func _step_pickup(item: Pickup, delta: float, water_view: RigidWater.PickupBatch, ready: Array[Pickup]) -> void:
	if not is_zero_approx(item.rest_offset):
		# Keep a released pile resting on the bottom of its rolling sphere.
		var view := item.get_child(1) as MeshInstance3D
		var pose := Transform3D(Basis.IDENTITY, item.global_position - Vector3.UP * item.rest_offset)
		if not item.sleeping or item.wet_time > 0.0 or not view.global_transform.is_equal_approx(pose):
			view.global_transform = pose
	if item.water_motion != null and item.water_motion.pickup_touches_water(water_view):
		item.water_motion.step(delta, true)
	if not hydrate.is_empty() and hydrate.inputs.has(item.kind):
		item.wet_time = item.wet_time + delta if _wet_seed(item) else 0.0
		var progress := clampf(item.wet_time / hydrate.required_work, 0.0, 1.0)
		var seed := item.get_child(1) as MeshInstance3D
		seed.scale = Vector3.ONE * lerpf(1.0, 1.6, progress)
		seed.global_position += Vector3.UP * item.rest_offset * progress
		if item.wet_time + 0.000001 >= hydrate.required_work:
			ready.append(item)


func observe_environment() -> Dictionary:
	var body: Node3D = player.body if is_instance_valid(player) else null
	var center: Vector3 = body.body_center() if is_instance_valid(body) else Vector3.INF
	return environment.observe(self, body, center, water.get("level", -INF))


## Local results have passed can_take_loose for this synchronous read only.
## The caller owns diet, distance, sight and ties. Retained targets and
## transfers always check again. Never touch player lighting or due state.
func food_candidates(center: Vector3, radius: float, local := false) -> Array[Pickup]:
	var audit := _activity.audit if _activity else null
	if audit:
		audit.food.searches += 1
	if loose.is_empty():
		return loose
	if not local_food:
		if audit:
			audit.food.scan_rows += loose.size()
			audit.food.candidates += loose.size()
		return loose
	var result: Array[Pickup] = []
	if not _pickup_index or radius < 0 or not is_finite(radius) or not center.is_finite():
		return result
	if Queries.pickups:
		var work: Vector3i = Queries.pickups.ordered_food(self, _pickup_index, center, radius, local, result)
		if audit:
			audit.food.cells += work.x
			audit.food.candidates += work.y
			audit.food.membership += work.z
			audit.food.native_membership += work.z
		# The grid already checked membership and restored loose order.
		# Compact only local hits in place. Reservations can change without a move.
		var kept := 0
		for item in result:
			if _available_loose(item):
				result[kept] = item
				kept += 1
		result.resize(kept)
		return result
	var at := center
	var extent := Vector3(radius, 0.0, radius)
	if not local:
		var inverse := global_transform.affine_inverse()
		var axes := inverse.basis.transposed()
		at = inverse * center
		extent = Vector3(axes.x.length(), 0.0, axes.z.length()) * radius
	var handles := PackedInt64Array()
	_pickup_index.collect(at, extent, handles)
	if audit:
		var span := _pickup_index.cell(at + extent) - _pickup_index.cell(at - extent) + Vector2i.ONE
		audit.food.cells += span.x * span.y
		audit.food.candidates += handles.size()
	if handles.is_empty():
		return result
	var last := -1
	var ordered := true
	for handle in handles:
		var row := _pickup_index.slot(handle)
		var item: Pickup = _pickup_index.members[row]
		if can_take_loose(item, handle):
			var order: int = _loose_order[item]
			ordered = ordered and order > last
			last = order
			result.append(item)
	if not ordered:
		result.sort_custom(_earlier_pickup)
	return result


func _earlier_pickup(a: Pickup, b: Pickup) -> bool:
	return _loose_order[a] < _loose_order[b]


## Share only geometry within the current step. Consumers must recheck loose
## membership, interaction rules and raycasts after every ownership change.
func _sample_pickups(center: Vector3) -> void:
	var reach := float(settings.reach_m)
	var tick := Engine.get_physics_frames()
	if _sample_tick == tick and _sample_revision == _pickup_index.revision and _sample_center == center \
			and _sample_transform == global_transform and _sample_reach == reach:
		return
	var meter := _activity.audit.pickups if _activity and _activity.audit else null
	var start := Time.get_ticks_usec() if meter else 0
	for i in _in_light:
		var previous := _pickup_index.slot(_candidates[i])
		if previous >= 0:
			_pickup_index.levels[previous] = Schedule.Level.DORMANT
			_pickup_index.due_ticks[previous] = -1
	_sample_tick = tick
	_sample_center = center
	_sample_transform = global_transform
	_sample_revision = _pickup_index.revision
	_sample_reach = reach
	var inverse := _sample_transform.affine_inverse()
	var axes := inverse.basis.transposed()
	var extent := Vector3(axes.x.length(), 0.0, axes.z.length()) * maxf(reach, _pickup_light.RANGE)
	_pickup_index.collect(inverse * center, extent, _candidates)
	_in_reach.clear()
	_in_light.clear()
	_sample_items.resize(_candidates.size())
	_distances.resize(_candidates.size())
	for i in _candidates.size():
		var row := _pickup_index.slot(_candidates[i])
		_sample_items[i] = _pickup_index.members[row]
		var at := _sample_transform * _pickup_index.positions[row]
		var squared := center.distance_squared_to(at)
		_distances[i] = squared
		if squared <= reach * reach:
			_in_reach.append(i)
		if squared < _pickup_light.RANGE * _pickup_light.RANGE:
			_in_light.append(i)
			_pickup_index.levels[row] = Schedule.Level.FULL
			_pickup_index.due_ticks[row] = tick
	if meter:
		meter.schedule_us += Time.get_ticks_usec() - start
		meter.visits += _candidates.size()
		meter.batches += 1
		meter.due += _in_light.size()


func prepare_pickup_lights(landing: Vector3) -> void:
	# Populate the first draw without advancing the pulse or sampling physics.
	var nearby := _light_candidates(landing)
	_pickup_light.step(0.0, landing, nearby, null, _light_distances)


func _light_candidates(center: Vector3) -> Array[Pickup]:
	_sample_pickups(center)
	var nearby: Array[Pickup] = []
	_light_distances.clear()
	for i in _in_light:
		var item := _sample_items[i]
		if is_loose(item):
			nearby.append(item)
			_light_distances.append(_distances[i])
	return nearby


func _update_pickup_hint() -> Pickup:
	if not player.accepts_actions() or get_tree().has_group(&"open_game_menu") or (player.station and player.station.nearby()) \
			or (colony and colony.preview):
		pickup_hint.dismiss()
		return null
	pickup_hint.active = false
	var item := reachable_pickup()
	if not item:
		return null
	var binding := preload("res://scripts/core/player_bindings.gd").key_name(&"cargo_collect")
	if not binding.is_empty():
		pickup_hint.present(tr(item_label(item.kind)), binding,
				item.global_position + Vector3.UP * (item.radius + 0.24))
	return item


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


func consume_items(items: Array, settle := Callable()) -> bool:
	if items.is_empty() or not owns_items(items):
		return false
	_remove_inputs(items.duplicate() if is_same(items, carried) else items)
	if settle.is_valid():
		settle.call()
	_update_load()
	return true


func owns_items(items: Array) -> bool:
	var seen := {}
	for item in items:
		if not _current(item) or item._in_transfer or not is_same(item._holder, carried) \
				or not carried.has(item) or seen.has(item):
			return false
		seen[item] = true
	return true


func _remove_inputs(items: Array) -> void:
	for item in items:
		carried.erase(item)
		item._holder = null
		item.queue_free()


func collect_nearest() -> bool:
	return _collect(_nearby([]))


## The view can survive a control change. The selected input cannot.
func pickup_request(item: Pickup) -> Callable:
	if not player.accepts_actions() or not can_take_loose(item):
		return Callable()
	var binding: Objects = Objects.lookup(item)
	return binding.invoke.bind(self, &"pickup", [player.action_epoch]) if binding else Callable()


func _collect_bound(item: Variant, entity: int, epoch: int) -> bool:
	if not is_instance_valid(player) or not is_instance_valid(player.body) or not player.accepts_actions() \
			or epoch != player.action_epoch or not can_take_loose(item, entity):
		return false
	var center: Vector3 = player.body.body_center()
	if center.distance_to(item.global_position) > float(settings.reach_m):
		return false
	var ray := PhysicsRayQueryParameters3D.create(center, item.global_position,
			PhysicsLayers.WORLD, [player.body.body_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty() and _collect(item)


func _collect(item: Pickup) -> bool:
	if item and not can_take_loose(item):
		return false
	if collect_item(item):
		return true
	if outing == null or not outing.pickup(item):
		return false
	if item != null:
		_discover(item.kind)
	return true


func _discover(kind: String) -> void:
	var key := "item/" + kind
	if visited.has(key):
		return
	visited[key] = true
	var buildings: Array = discover_buildings.call() if discover_buildings.is_valid() else []
	var description: String = settings.types[kind].get("description", "")
	if not description.is_empty() or not buildings.is_empty():
		pickup_card.present(item_label(kind), description, buildings)


func collect_item(item: Variant, expected_entity := 0) -> bool:
	if not can_take_loose(item, expected_entity) or not _fits(item.displaced, []):
		return false
	_withdraw_loose(item, carried)
	_collect_into_body(item)
	return true


func harvest_pod(at: Vector3, settle: Callable) -> bool:
	if not settle.is_valid():
		return false
	var item := _create_item("berry", at)
	if not item:
		return false
	if not _current(item) or not _fits(item.displaced, []):
		# This pickup has never entered a holder. Release its key and row now.
		item.free()
		return false
	item.delivery_pending = true
	_collect_into_body(item, settle)
	return true


func _collect_into_body(item: Pickup, settle := Callable()) -> void:
	var at := item.global_position
	var cue: String = "harvest" if item.cultivated else PICK_SOUNDS.get(item.kind, "")
	_pickup_light.clear(item.get_child(1))
	var start := (item.get_child(1) as Node3D).global_transform
	_attach(item, false, Vector3.ZERO, Vector3.ZERO, settle)
	if is_instance_valid(item) and is_same(item._holder, carried):
		_absorb(item, start)
	if not cue.is_empty():
		Sounds.play_at(self, cue, at)
	swallowed.emit(player.body.body_center(), false)


func _absorb(item: Pickup, start: Transform3D) -> void:
	if not get_viewport().get_camera_3d():
		return
	var source := item.get_child(1) as MeshInstance3D
	var ghost := MeshInstance3D.new()
	ghost.mesh = source.mesh
	ghost.material_override = source.material_override
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ghost)
	ghost.global_transform = start
	# Respawn or immediate consumption may free either node mid-flight.
	var owner_ref: WeakRef = weakref(player.body)
	var item_ref: WeakRef = weakref(item)
	var flight := ghost.create_tween()
	flight.tween_method(func(t: float):
		var body: Node3D = owner_ref.get_ref()
		if not body or player.body != body or item_ref.get_ref() not in carried:
			ghost.queue_free()
			return
		var pos := start.origin.lerp(body.body_center(), t * t)
		pos.y += sin(PI * t) * 0.15
		ghost.global_transform = Transform3D(start.basis.scaled(Vector3.ONE * (1.0 - 0.88 * t * t)), pos)
	, 0.0, 1.0, 0.23)
	flight.tween_callback(ghost.queue_free)
	flight.tween_callback(_rebound.bind(owner_ref, _release_count))


func _rebound(owner_ref: WeakRef, releases_at_pickup: int) -> void:
	# A later heavy release owns the pulse, even if this item is still carried.
	if releases_at_pickup != _release_count:
		return
	var body: Node3D = owner_ref.get_ref()
	if not is_instance_valid(body) or player.body != body or not _cargo_material:
		return
	_pulse_skin(0.12, 0.44)


func _pulse_skin(amplitude: float, duration: float) -> void:
	if _pulse and _pulse.is_valid():
		_pulse.kill()
	var surface := _cargo_material
	_pulse = player.body.create_tween()
	_pulse.tween_method(func(t: float):
		surface.set_shader_parameter("pickup_squash", amplitude * sin(TAU * t) * (1.0 - t))
	, 0.0, 1.0, duration)


func _fits(displaced: float, removed: Array) -> bool:
	if carried.size() - removed.size() >= carry_slot_limit():
		return false
	var total := displaced
	for previous in carried:
		if previous not in removed:
			total += previous.displaced
	var volume: float = settings.base_capacity_m3 * player.volume_ratio
	return total <= volume * float(settings.capacity_ratio)


func _attach(item: Pickup, restoring := false, offset := Vector3.ZERO, tail := Vector3.ZERO,
		settle := Callable()) -> void:
	item._in_transfer = true
	item._holder = carried
	carried.append(item)
	_pack(item)
	item.gel_offset = offset
	item.gel_tail = tail
	CargoPhysics.attach(item, player.body, carried.size() - 1, carry_slot_limit())
	item._in_transfer = false
	if restoring:
		return
	if settle.is_valid():
		settle.call()
	var kind := item.kind
	_update_load()
	_discover(kind)


func restore_item(row: Dictionary, on_body: bool, storage: Array = []) -> Pickup:
	var item := _create_item(row.kind, player.body.body_center(), row.get("object_key", ""))
	if not item:
		return null
	item.delivery_pending = row.pending
	item.mill_culture = row.get("culture", false)
	if on_body:
		_attach(item, true)
	else:
		item._holder = storage
		_pack(item)
	return item


func _pack(item: Pickup) -> void:
	if item.has_meta(&"outdoor_wood"):
		set_branch(item, false)
	if item.water_motion:
		item.water_motion.clear_rest()
	_pickup_light.clear(item.get_child(1))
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
	if inputs.is_empty() or not settings.types.has(kind) or not owns_items(inputs + tools):
		return false
	var radius: float = settings.types[kind].radius_m
	if not _fits(4.0 / 3.0 * PI * pow(radius, 3.0), inputs):
		return false
	var product := _create_item(kind, player.body.body_center())
	if not product:
		return false
	# Adding the prepared node can run tree callbacks. Check the inputs again
	# before committing anything, including any tools used by this recipe.
	if not owns_items(inputs + tools) or not _fits(product.displaced, inputs):
		product.free()
		return false
	var offset := Vector3.ZERO
	var tail := Vector3.ZERO
	for item in inputs:
		product.delivery_pending = product.delivery_pending or item.delivery_pending
		offset += item.gel_offset
		tail += item.gel_tail
	_remove_inputs(inputs)
	# Continue the ingredients' path before publishing the new inventory.
	_attach(product, false, offset / inputs.size(), tail / inputs.size())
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
	if outgoing != null and not owns_items([outgoing]):
		return false
	if incoming != null and (not _current(incoming) or not is_same(incoming._holder, space_bag)
			or not _fits(incoming.displaced, [outgoing] if outgoing else [])):
		return false
	if outgoing != null:
		carried.erase(outgoing)
		outgoing._holder = space_bag
		outgoing.motion = null
	space_bag[space_index] = outgoing
	if incoming != null:
		_attach(incoming)
	else:
		_update_load()
	return true


func store_last(storage: Array, limit: int) -> bool:
	if carried.is_empty() or storage.size() >= limit or storage.is_read_only() \
			or is_same(storage, loose) or is_same(storage, carried) or not owns_items([carried.back()]):
		return false
	var item: Pickup = carried.pop_back()
	item._holder = storage
	item.motion = null
	storage.append(item)
	_update_load()
	Sounds.play_ui(self, "pack_store")
	return true


func retrieve_last(storage: Array) -> bool:
	if storage.is_empty() or storage.is_read_only() or is_same(storage, carried):
		return false
	var item: Variant = storage.back()
	if not _current(item) or item._in_transfer or not is_same(item._holder, storage) or not _fits(item.displaced, []):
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
	var packed := item in carried
	if not (owns_items([item]) if packed else can_take_loose(item)):
		return false
	if not hydrate.is_empty():
		if not is_instance_valid(eat_target) or item != eat_target or packed != _target_carried:
			return false
		if item.kind == hydrate.output:
			if player.gel_time_left > 0.0:
				return false
			_consume_food(item, packed)
			player.gel_time_left = player.evolution.digestion_s
			eat_target = null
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
	item._in_transfer = true
	if target > player.volume_ratio and not player.resize(target):
		item._in_transfer = false
		return false
	if oily:
		oil_reaction.commit_meal()
	eat_target = null
	_consume_food(item, packed)
	_update_load()
	swallowed.emit(at, true)
	return true


func _consume_food(item: Pickup, packed: bool) -> void:
	if packed:
		_remove_inputs([item])
	else:
		_withdraw_loose(item, null)
		item.queue_free()


func reachable_pickup() -> Pickup:
	var item := _nearby([])
	if item and item.kind == "wood" and colony and colony.first_fire \
			and colony.first_fire.prioritize_ignition(player.body.body_center()):
		return null
	return item if item and (_fits(item.displaced, []) or (outing and outing.can_take(item))) else null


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
	if shot.is_empty() or not owns_items([carried.back()]):
		return false
	var center: Vector3 = player.body.body_center()
	var item: Pickup = carried.pop_back()
	_release(item, shot.at, shot.velocity)
	_update_load()
	if player.form_id == "primitive" and _cargo_material and get_viewport().get_camera_3d():
		var lift: float = player.body.release_lift(item.mass)
		if not is_zero_approx(lift):
			_release_count += 1
			_pulse_skin(-lift, 0.32)
	Sounds.play_at(self, "spit", center)
	spat.emit(item)
	return true


func _nearby(kinds: Array) -> Pickup:
	var nearest: Pickup
	var reach := float(settings.reach_m)
	var distance := reach * reach
	var center: Vector3 = player.body.body_center()
	var space := get_world_3d().direct_space_state
	_sample_pickups(center)
	var eligible := PackedInt32Array()
	for i in _in_reach:
		var candidate := _sample_items[i]
		if can_take_loose(candidate, _candidates[i]) and (kinds.is_empty() or (candidate.kind in kinds and not candidate.collect_only)):
			eligible.append(i)
	if Queries.pickups and not eligible.is_empty():
		var result: Vector2i = Queries.pickups.ordered_pickup(space, _loose_order, _sample_items, eligible,
				_distances, center, distance, PhysicsLayers.WORLD, player.body.body_rid())
		if _activity and _activity.audit:
			_activity.audit.food.player_native += result.y
		return _sample_items[result.x] if result.x >= 0 else null
	var best_index := -1
	for i in eligible:
		var d := _distances[i]
		if d > distance:
			continue
		var item := _sample_items[i]
		# Preserve the last-in-loose winner, independent of swap deletion.
		if _activity and _activity.audit:
			_activity.audit.food.player_script += 1
		var index: int = _loose_order.get(item, -1)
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
	player.volume_ratio = colony.settings.player_revive_volume if fatal and colony else settings.default_volume
	player.spawn(player.form_id, player.checkpoint)


func drop_held(item: Variant, holder: Variant, at: Vector3) -> bool:
	if holder == null or not _current(item) or item._in_transfer or not is_same(item._holder, holder):
		return false
	if holder is Array:
		if holder.is_read_only() or is_same(holder, carried) or is_same(holder, space_bag) or item not in holder:
			return false
		holder.erase(item)
	item._holder = null
	_release(item, at, Vector3.ZERO)
	return true


func _release(item: Pickup, at: Vector3, velocity: Vector3) -> void:
	item.global_position = at
	item.visible = true
	item.collision_layer = PhysicsLayers.PICKUP
	item.collision_mask = PhysicsLayers.WORLD
	item.freeze = false
	item.linear_velocity = velocity
	_publish_loose(item)
