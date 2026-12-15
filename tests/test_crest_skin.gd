extends SceneTree

const Contact := preload("res://scripts/environment/crest_skin.gd")
const FACES := [0, 2, 1, 0, 3, 2, 4, 5, 6, 4, 6, 7, 0, 1, 5, 0, 5, 4,
		3, 7, 6, 3, 6, 2, 0, 4, 7, 0, 7, 3, 1, 2, 6, 1, 6, 5]
var failed := false


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)


func _initialize() -> void:
	var skin := Contact.new()
	var points := PackedVector3Array()
	for z in [-0.5, 0.5]:
		for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			points.append(Vector3(corner.x * 0.5, corner.y * 0.5, z))
	var faces := PackedInt32Array(FACES)
	var shifted := Vector3(5, 0, 7)
	for size in [Vector3.ONE, Vector3(2, 0.5, 1)]:
		var box := Transform3D(Basis.from_scale(size), shifted) * points
		for count in [8, 16]:
			skin.measure(box, faces, shifted, 0.0, Vector2.ZERO, count)
			_check(absf(skin.submerged - 0.5) < 0.0001, "Half volume")
			_check(absf(skin.area - size.x) < 0.0001, "Waterline area")
			_check(absf(skin.centroid.y + size.y / 4.0) < 0.0001, "Mass centre")
			var share := 0.0
			for sector in skin.sectors:
				share += sector.share
			_check(absf(share - 1.0) < 0.0001, "Overlap normalization")
	skin.measure(points, faces, Vector3.ZERO, 0, Vector2(0.5, 0))
	_check(absf(skin.centroid.x - 1.0 / 12) < 0.0001, "Tilted centre")
	var weights := skin.lift_weights(points, Vector3.ZERO)
	var total := 0.0
	var torque := Vector3.ZERO
	for i in points.size():
		total += weights[i]
		torque += points[i].cross(Vector3.UP * weights[i])
	_check(absf(total - 1.0) < 0.0001 and absf(torque.z - 1.0 / 12) < 0.0001, "Hydrostatic wrench")
	skin.measure(points, faces, Vector3.ZERO, 1, Vector2.ZERO)
	_check(absf(skin.submerged - 1.0) < 0.0001 and skin.sectors.is_empty(), "Full immersion")
	skin.measure(points, faces, Vector3.ZERO, -1, Vector2.ZERO)
	_check(skin.submerged == 0.0 and skin.sectors.is_empty(), "Dry")
	var floating := preload("res://scripts/environment/crest_floating.gd")
	_check(floating.sphere_fraction(0, 0.5) == 0.5 and floating.sphere_fraction(3, 0.5) == 1.0 \
			and floating.sphere_fraction(-1, 0.5) == 0.0, "Bounded displacement of released spheres")
	_budget()
	_secondary()
	print("PASS_crest_skin=", not failed)
	quit(int(failed))


func _budget() -> void:
	var preview := preload("res://scripts/environment/crest_preview.gd").new()
	preview._last_id = 41
	var inputs := []
	for i in 40:
		for probe in 2:
			inputs.append({"position": Vector3(i, 0, probe), "query_id": Vector2i(i, probe),
					"velocity": Vector3.RIGHT * probe, "radius": 0.4, "_Weight": 0.5, "owner": 1, "player": i == 39})
	var forward := preview.limit_contacts(inputs)
	inputs.reverse()
	var reverse := preview.limit_contacts(inputs)
	_check(forward == reverse and forward.size() == 64 and forward[0].player, "Deterministic spheres")
	var retained := {}
	var weight := 0.0
	var momentum := Vector3.ZERO
	for item in forward:
		retained[item.query_id.x] = true
		weight += item._Weight
		momentum += item.velocity * item._Weight
	_check(retained.size() == 40 and is_equal_approx(weight, 40) and momentum.is_equal_approx(Vector3.RIGHT * 20),
			"Each body represented once at full weight")
	_check(preview.merged == 32 and preview.dropped == 0, "Merge accounting")
	var requests := {}
	var backward := {}
	for i in 1030:
		requests[i] = {"body": i, "probe": -1, "physical": i != 41, "width": 0.1, "position": Vector2(i, 0)}
	for i in range(1029, -1, -1):
		backward[i] = requests[i]
	var kept := preview.limit_queries(requests)
	_check(kept.keys() == preview.limit_queries(backward).keys() and kept.size() == 1024 \
			and kept.has(41) and preview.dropped == 12, "Ordered queries")


func _secondary() -> void:
	var spray := preload("res://scripts/environment/water_spray.gd").new()
	spray.boundary = func(_at, probe):
		return {"wet": true, "height": 1.0, "flow": Vector3.RIGHT, "key": Vector2i(1, probe)}
	spray._drops.append(spray.Drop.new(Vector3(0, 1.01, 0), Vector3.DOWN, 0.05))
	spray._drops.append(spray.Drop.new(Vector3(0, 1.01, 0), Vector3.DOWN, 0.02))
	spray.entrain(Vector2.ZERO, 0.5, 1.0, Vector3.ZERO)
	spray.advance(1.0 / 60)
	_check(spray.impacts.size() == 1 and spray.impacts[0].position.y == 1.0, "Large drop return")
	_check(spray.active_count() == 8 and spray._drops[0].velocity.x == 1.0, "Bubbles drift")
	for i in 90:
		spray.advance(1.0 / 60)
	_check(spray.active_count() == 0 and spray.impacts.size() == 1, "No repeated hit")
	var solver := preload("res://scripts/environment/crest_simulation.gd")
	var sphere := {"position": Vector3.ZERO, "radius": 0.25, "_Weight": 0.35, "shear": 0.0}
	_check(solver.contact_foam([sphere], 1).is_empty(), "Quiet co-drift")
	sphere.shear = 1.0
	var foam := solver.contact_foam([sphere, sphere], 1)
	_check(foam.size() == 1 and foam[0].value.x > 0 and foam[0]._Blend == 1, "Advected shear input")
