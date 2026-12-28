extends "res://tests/slime_physics_fixture.gd"

const Surface := preload("res://scripts/environment/world_surface.gd")
const Terrain := preload("res://scripts/environment/terrain_surface.gd")
const Ground := preload("res://scripts/pcg/valley_ground.gd")
const Field := preload("res://scripts/pcg/valley_field.gd")


func _ray(x: float, z: float) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(x, 40, z), Vector3(x, -5, z), PhysicsLayers.WORLD))


func _terrain() -> void:
	var field := Field.new()
	var count := Field.SIDE * (Ground.ROW + 1)
	field.heights.resize(count)
	field.beds.resize(count)
	field.vegetation.resize(count)
	field.track.resize(count)
	field.paving.resize(count)
	field.wear.resize(count)
	for row in Ground.ROW:
		for col in Ground.STEPS * 2 + 1:
			var i := row * Field.SIDE + col
			field.heights[i] = 2.0
			if col < 6:
				field.heights[i] = -0.3
			elif col < 12:
				field.heights[i] = 0.2
			elif col > 40 and col < 54:
				field.heights[i] = 24.0
			elif col >= 20 and col <= 34:
				field.track[i] = 1.0
				field.paving[i] = 1.0 if col > 26 else 0.0
	var host := Node3D.new()
	root.add_child(host)
	host.position = Vector3(500, 0, 32)
	var cell := Node3D.new()
	cell.position = Vector3(Field.ORIGIN.x, 0, 0)
	host.add_child(cell)
	var ground := Ground.new()
	ground._tile(cell, field, Vector2i.ZERO, true)
	ground._tile(cell, field, Vector2i(32, 0), true)
	await _ticks(3)
	var first := _ray(53.25, 40.2)
	var bed := Surface.from_hit(first)
	_check(bed.get("material") == &"sand" and is_equal_approx(bed.water_depth, 0.3), "submerged_bed")
	var expected := {4: &"sand", 8: &"grass", 11: &"dirt", 15: &"rock", 23: &"rock", 29: &"grass"}
	for offset: int in expected:
		var hit := _ray(52.0 + offset + 0.32, 40.25)
		_check(hit.get("collider") == first.get("collider") and Surface.from_hit(hit).get("material") == expected[offset],
				"same_tile_%s" % offset)
	for x in [83.99, 84.0, 84.01]:
		_check(Surface.from_hit(_ray(x, 40.25)).get("material") == &"grass", "tile_seam")
	host.free()


func _run() -> void:
	await _terrain()
	var patches := PackedVector4Array([Vector4(0, 0, 2, 1)])
	_check(Terrain.island(Vector3(0, 0.5, 0), patches, 0.0).material == &"grass"
			and Terrain.island(Vector3(3, 0.5, 0), patches, 0.0).material == &"sand"
			and Terrain.island(Vector3(3, 1, 0), patches, 0.0).material == &"grass", "island_bands")
	_check(Surface.from_hit({}).is_empty(), "no_contact")
	var floor_body := _add_floor(Vector3(0, -0.5, 0), Vector3(4, 1, 4))
	_check(Surface.sample(floor_body, Vector3.ZERO).material == &"hard", "unknown_solid")
	floor_body.set_meta(&"impact_material", &"metal")
	floor_body.set_meta(&"weapon_material", &"wood")
	_check(Surface.sample(floor_body, Vector3.ZERO).material == &"metal"
			and Surface.sample(floor_body, Vector3.ZERO, -1, true).material == &"wood", "legacy_weapon")
	var plank := floor_body.get_child(0) as CollisionShape3D
	plank.set_meta(&"surface_material", &"wood")
	var rock := CollisionShape3D.new()
	rock.shape = plank.shape
	rock.position.x = 5.0
	rock.set_meta(&"surface_material", &"rock")
	floor_body.add_child(rock)
	await _ticks(3)
	_check(Surface.from_hit(_ray(0, 0)).material == &"wood"
			and Surface.from_hit(_ray(5, 0)).material == &"rock", "compound")
	var gel := WaterForm.new()
	gel.setup(Profiles.load_form("primitive"), Vector3.UP, Vector3.ZERO, 1.0, {})
	root.add_child(gel)
	var stone := preload("res://scripts/slime_forms/stone.gd").new()
	stone.setup(Profiles.load_form("stone"), Vector3(5, 1, 0), Vector3.ZERO, 1.0, {})
	root.add_child(stone)
	await _ticks(60)
	_check(gel.support_surface().get("material") == &"wood", "gel_support")
	_check(stone.support_surface().get("material") == &"rock", "rigid_support")
	_check(Surface.sample(gel.get_node("Slime"), Vector3.ZERO).material == &"gel", "gel_identity")
	var last_hit := _ray(1.5, 0)
	floor_body.free()
	_check(Surface.from_hit(last_hit).is_empty(), "freed_support")
	await _ticks(3)
	_check(gel.support_surface().is_empty() and stone.support_surface().is_empty(), "lost_support")
	_case_done(1 if _failed else 0)
