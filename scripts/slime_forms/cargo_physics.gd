extends RefCounted

const CargoMotion := preload("res://scripts/slime/slime_cargo_motion.gd")


static func attach(item: RigidBody3D, body: Node3D, index: int, slots: int) -> void:
	item.motion = null
	if body.has_method("body_surface_mesh"):
		item.motion = CargoMotion.new()
		item.motion.configure(body.body_surface_mesh())
		var angle := index * TAU / float(slots)
		var offset: Vector3 = Vector3(cos(angle), 0.0, sin(angle)) * item.radius * 1.6
		item.motion.reset(body.body_center() + offset, body.body_velocity(), item.radius)


static func step(body: Node3D, carried: Array, delta: float) -> void:
	if carried.size() > 1:
		_separate_items(carried)
	var points: PackedVector3Array = body.body_surface_points(false)
	var previous: PackedVector3Array = body.body_surface_points(true)
	var strongest: RigidBody3D
	for item in carried:
		item.motion.step(points, previous, body.body_center(), body.body_velocity(), item.radius, 0.35, delta)
		if strongest == null or item.motion.reaction_velocity.length_squared() > strongest.motion.reaction_velocity.length_squared():
			strongest = item
	_reduce_overlapping_visuals(carried)
	if strongest != null and not strongest.motion.reaction_velocity.is_zero_approx():
		body.apply_cargo_impact(strongest.motion.impact_point, strongest.motion.reaction_velocity)


static func _separate_items(carried: Array) -> void:
	for i in carried.size():
		var first: RigidBody3D = carried[i]
		for j in range(i + 1, carried.size()):
			var second: RigidBody3D = carried[j]
			var offset: Vector3 = first.motion.position - second.motion.position
			var separation: float = first.motion.visible_radius + second.motion.visible_radius
			var distance := offset.length()
			if distance >= separation:
				continue
			var direction := offset / distance if distance > 0.0001 else Vector3.RIGHT
			var overlap := direction * (separation - distance)
			var share := second.mass / (first.mass + second.mass)
			first.motion.position += overlap * share
			second.motion.position -= overlap * (1.0 - share)


static func _reduce_overlapping_visuals(carried: Array) -> void:
	for i in carried.size():
		var first: RigidBody3D = carried[i]
		for j in range(i + 1, carried.size()):
			var second: RigidBody3D = carried[j]
			var distance: float = first.motion.position.distance_to(second.motion.position)
			var diameter: float = first.motion.visible_radius + second.motion.visible_radius
			var scale := minf(1.0, distance / maxf(diameter, 0.0001))
			first.motion.visible_radius *= scale
			second.motion.visible_radius *= scale
