extends SceneTree

const Forms := preload("res://data/SlimeFormTable.tres")
const Preset := preload("res://scripts/gen/preset.gd")

var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_passed = false
		push_error("Physics layers: " + label)


func _run() -> void:
	# Pin the serialized ABI independently of the production constants.
	var slots := {
		1: ["World", PhysicsLayers.WORLD], 2: ["Pickup", PhysicsLayers.PICKUP],
		3: ["Player", PhysicsLayers.PLAYER], 10: ["Target", PhysicsLayers.TARGET],
		12: ["ImpactSolid", PhysicsLayers.IMPACT_SOLID], 13: ["CameraBlocker", PhysicsLayers.CAMERA_BLOCKER],
	}
	for slot: int in slots:
		var name: String = slots[slot][0]
		_check(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % slot) == name, name)
		_check(slots[slot][1] == 1 << (slot - 1), name + " bit")
	for form in Forms.forms:
		_check(form.to_row().body.collision_layer == PhysicsLayers.PLAYER, form.id)
	_check(not ProjectSettings.has_setting("autoload/PhysicsLayers"), "constant-only class")
	for id in ["tunable_slime", "player_cage", "test_room", "crawl_playground"]:
		var fixture := Preset.build(id)
		_check(fixture != null, id)
		if fixture == null:
			continue
		if id in ["test_room", "crawl_playground"]:
			var solids := fixture.find_children("*", "PhysicsBody3D", true, false)
			_check(not solids.is_empty(), id + " solids")
			for solid in solids:
				_check(solid.collision_layer == PhysicsLayers.SOLID_WORLD
						and solid.collision_mask == PhysicsLayers.WORLD, id + "/" + solid.name)
		else:
			_check(fixture.collision_mask == PhysicsLayers.WORLD, id + " mask")
			if id == "tunable_slime":
				_check(fixture.collision_layer == PhysicsLayers.WORLD, id + " layer")
		fixture.free()
	var rail := StaticBody3D.new()
	rail.collision_layer = PhysicsLayers.WORLD
	rail.collision_mask = PhysicsLayers.PLAYER
	root.add_child(rail)
	_check(rail.collision_layer == PhysicsLayers.WORLD, "World stays World on entry")
	root.remove_child(rail)
	root.add_child(rail)
	_check(rail.collision_layer == PhysicsLayers.WORLD and rail.collision_mask == PhysicsLayers.PLAYER,
			"re-entry preserves explicit membership and contact mask")
	rail.free()
	var shape := SphereShape3D.new()
	for layer in [PhysicsLayers.SOLID_WORLD, PhysicsLayers.PICKUP, PhysicsLayers.PLAYER,
			PhysicsLayers.TARGET, PhysicsLayers.IMPACT_SOLID]:
		var body: CollisionObject3D = Area3D.new() if layer == PhysicsLayers.TARGET else StaticBody3D.new()
		body.collision_layer = layer
		body.collision_mask = PhysicsLayers.NONE
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		root.add_child(body)
		_check(body.collision_mask == PhysicsLayers.NONE, "unchanged contact mask")
	await physics_frame
	await physics_frame
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape = shape
	probe.collide_with_areas = true
	_expect(probe, PhysicsLayers.NONE, [])
	_expect(probe, PhysicsLayers.CAMERA_BLOCKER, [PhysicsLayers.SOLID_WORLD])
	_expect(probe, PhysicsLayers.WORLD_AND_PLAYER, [PhysicsLayers.SOLID_WORLD, PhysicsLayers.PLAYER])
	_expect(probe, PhysicsLayers.WORLD_AND_TARGET, [PhysicsLayers.SOLID_WORLD, PhysicsLayers.TARGET])
	_expect(probe, PhysicsLayers.IMPACT_SOLID, [PhysicsLayers.IMPACT_SOLID])
	_expect(probe, PhysicsLayers.PICKUP, [PhysicsLayers.PICKUP])
	print("PASS_physics_layers=", _passed)
	quit(0 if _passed else 1)


func _expect(probe: PhysicsShapeQueryParameters3D, mask: int, expected: Array) -> void:
	probe.collision_mask = mask
	var actual := []
	for hit in root.world_3d.direct_space_state.intersect_shape(probe):
		actual.append(hit.collider.collision_layer)
	actual.sort()
	expected.sort()
	_check(actual == expected, "mask %d got %s expected %s" % [mask, actual, expected])
