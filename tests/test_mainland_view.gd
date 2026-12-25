extends SceneTree

const Opening := preload("res://scripts/pcg/mainland/opening.gd")
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")

var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		passed = false
		push_error(message)


func _run() -> void:
	var opening := Opening.new()
	var world := Rules.Valley.new(76)
	world.mainland = Rules.Valley.Mainland.new()
	var land := world.mainland
	land.provider = Provider
	land.cave = {"frame": Transform3D(Basis.IDENTITY, Vector3.BACK * 40)}
	land.profile = {"corona_center": Vector3(0, 4, -30), "corona_radius": 3.0,
			"skyline": PackedVector3Array([Vector3(0, 0, -30)])}
	var host := Node3D.new()
	root.add_child(host)
	var body := Node3D.new()
	host.add_child(body)
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.make_current()
	var core := Vector4(0, -0.5, -4, 0.1)
	_check(opening.sync(host, world, null, null, true), "initial activation")
	var layer: Provider = opening.layer
	_check(opening.sync(host, world, null, null, true) and layer.builds == 1, "idempotent sync")
	camera.rotate_y(PI)
	opening.observe(camera, body, Vector4(0, -0.5, 4, 0.1))
	_check(not opening.responded, "backwards")
	camera.rotation = Vector3.ZERO
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.SOLID_WORLD
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1, 1, 0.5)
	collider.shape = shape
	wall.add_child(collider)
	host.add_child(wall)
	wall.position = Vector3(0, 2, -15)
	await physics_frame
	await physics_frame
	opening.observe(camera, body, core)
	_check(not opening.responded, "occluded")
	wall.free()
	await physics_frame
	opening.observe(camera, body, Vector4(0, 12, -1, 0.1))
	_check(not opening.responded, "hidden core")
	camera.fov = 20
	opening.observe(camera, body, core)
	_check(not opening.responded, "cropped corona")
	camera.fov = 70
	opening.observe(camera, body, core)
	_check(opening.responded and layer.responses == 1, "turn in place")
	world.revision += 1
	layer.refuse = true
	_check(not opening.sync(host, world, null, null, true) and layer.builds == 1, "rejected replacement")
	layer.refuse = false
	_check(opening.sync(host, world, null, null, true) and layer.builds == 2, "retry revision")
	world.revision -= 1
	_check(not opening.sync(host, world, null, null, true), "reject stale revision")
	opening.observe(camera, body, core)
	_check(layer.responses == 1, "one response across rebuild")
	_check(opening.sync(host, null, null, null, false) and not is_instance_valid(layer), "teardown")
	host.free()
	print("PASS_MAINLAND_VIEW=", passed)
	quit(0 if passed else 1)
