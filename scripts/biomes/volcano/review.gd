extends SceneTree

## Hidden draft capture only. No scene, preset or world registration.
const Profile := preload("profile_fixture.gd")
const Region := preload("region.gd")
const Brush := preload("res://assets/models/biomes/volcano/brush.gd")
const Camera := preload("res://scripts/camera/camera_follow.gd")

class Probe extends StaticBody3D:
	func body_center() -> Vector3:
		return global_position

	func body_rid() -> RID:
		return get_rid()

var _view := SubViewport.new()
var _region := Region.new()
var _probe := Probe.new()
var _camera := Camera.new()
var _args := OS.get_cmdline_user_args()
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Profile.generate(2485)
	_view.size = Vector2i(640, 360)
	_view.own_world_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_view)
	_view.add_child(_region)
	_region.generate(world, true)
	_terrain(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, -36, 0)
	sun.light_color = Color("ffdfbc")
	sun.light_energy = 1.8
	sun.shadow_enabled = true
	_view.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a98e83")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e2d6dc")
	env.ambient_light_energy = 0.56
	env.fog_enabled = true
	env.fog_light_color = Color("bc9483")
	env.fog_density = 0.016
	_camera.environment = env
	_view.add_child(_probe)
	_camera.configure_play()
	var water: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/slime_forms/water.json"))
	_camera.follow_form(_probe, water.camera)
	_view.add_child(_camera)
	var route: Array = _region.plan.route
	_probe.position = route.front() + Vector3.UP * 0.5
	for i in 18:
		await physics_frame
	for i in 360:
		var t := (route.size() - 1) * i / 360.0
		_probe.position = route[int(t)].lerp(route[int(t) + 1], fmod(t, 1.0)) + Vector3.UP * 0.5
		_region.advance(1.0 / 60, {"position":_probe.position, "form":"water"})
		await RenderingServer.frame_post_draw
		if i % 3 == 0:
			_save(_args[0].path_join("%03d.png" % (i / 3)))
	_view.size = Vector2i(3840, 2160)
	_view.msaa_3d = Viewport.MSAA_4X
	for i in 15:
		await RenderingServer.frame_post_draw
	_save(_args[1].path_join("viewpoint.png"))
	_view.size = Vector2i(1280, 720)
	_view.msaa_3d = Viewport.MSAA_DISABLED
	for at in [0, 9, 14]:
		_probe.position = route[at] + Vector3.UP * 0.5
		for i in 40:
			_region.advance(1.0 / 60, {})
			await RenderingServer.frame_post_draw
		_save(_args[1].path_join("route-%d.png" % at))
	for i in 90:
		_region.advance(1.0 / 60, {})
	var close := Camera3D.new()
	close.environment = env
	_view.add_child(close)
	close.current = true
	for actor in _region.actors.values():
		var center: Vector3 = actor.position
		if actor.site.species == "cave_bat":
			center.y -= 0.26
		elif actor.site.layer == "ground":
			center.y += 0.17
		var eye := Vector3(0.64, 0.46, 0.87)
		if actor.site.species == "cave_bat":
			eye = Vector3(0.38, -0.42, 0.74)
		close.global_position = center + actor.basis * eye
		close.look_at(center)
		for i in 4:
			await RenderingServer.frame_post_draw
		_save(_args[1].path_join(actor.site.species + ".png"))
		if actor.site.species == "spark_spirit":
			await _intercept(actor, close)
			break
	_region.hide()
	var builder := Region.Builder.new()
	close.projection = Camera3D.PROJECTION_ORTHOGONAL
	close.size = 6.6
	close.global_position = Vector3(3, 3.4, 8)
	close.look_at(Vector3.UP * 2.55)
	for id in Region.Survey.new().roster.trees:
		for variant in 3:
			var tree := builder.instantiate(id, variant)
			_view.add_child(tree)
			for i in 3:
				await RenderingServer.frame_post_draw
			_save(_args[1].path_join("%s-%d.png" % [id, variant]))
			tree.free()
	quit(0 if _ok else 1)


func _intercept(actor: Region.Actor, camera: Camera3D) -> void:
	var fuel: Vector3 = actor.site.ground + Vector3.BACK * 2.0
	fuel.y = _region.ground_height(fuel)
	var center := actor.position.lerp(fuel, 0.5)
	camera.position = center + Vector3(2.75, 1.24, 0.56)
	camera.look_at(center)
	for frame in 150:
		_region.advance(1.0 / 60, {"fuel":fuel})
		if frame == 55:
			var p := actor.position
			if actor.action != "dive" or not _region.projectile(p + Vector3.BACK, p + Vector3.FORWARD, 0.08):
				_ok = false
		await RenderingServer.frame_post_draw
		if frame in [0, 40, 75, 149]:
			_save(_args[1].path_join("dive-%d.png" % frame))
		if frame % 3 == 0:
			_save(_args[0].path_join("dive-%03d.png" % (frame / 3)))
	_ok = _ok and actor.action == "dark"


func _save(path: String) -> void:
	var shot := _view.get_texture().get_image()
	if shot == null or shot.get_size() != _view.size or shot.save_png(path) != OK:
		push_error("Capture failed " + path)
		_ok = false


func _terrain(world: Dictionary) -> void:
	var rock := Brush.new()
	var lava := Brush.new()
	var gas := Brush.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = world.terrain_seed
	for c in world.cells.values():
		var point: Vector3 = c.position
		var pigment := Color("534e51").lightened(rng.randf_range(0.0, 0.17))
		if c.surface == "lava":
			lava.stem(point - Vector3.UP, point, 0.9, 0.83, Color("f67022"), 8)
			for i in rng.randi_range(0, 3):
				var patch := point + Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
				var crust := patch + Vector3.UP * rng.randf_range(0.03, 0.19)
				var radius := rng.randf_range(0.17, 0.62)
				rock.stem(patch, crust, radius, radius * 0.85, Color("532c29"), rng.randi_range(5, 8))
			continue
		if c.surface == "fissure":
			point.y -= 0.31
		if c.surface == "vent":
			for i in 9:
				var plume := point + Vector3(rng.randf_range(-0.23,0.23), i * 0.18, rng.randf_range(-0.23,0.23))
				gas.oval(plume, Vector3.ONE * (0.13 + i * 0.017), Color("cfc0aa"), 6)
		if c.zone == "cave":
			var roof := Vector3(point.x, c.ceiling, point.z)
			rock.stem(roof, roof + Vector3.UP * rng.randf_range(0.45, 1.13), 0.73, 0.58, pigment)
			if not world.cells.has(Vector2i(point.x,point.z - 1)) or world.cells[Vector2i(point.x,point.z - 1)].zone != "cave":
				rock.stem(point, roof, 0.61, 0.68, pigment)
		if c.surface == "crust":
			pigment = pigment.darkened(0.4)
		rock.stem(point - Vector3.UP * 2, point - Vector3.UP * 0.055, 0.75, 0.73, pigment.darkened(0.25), 8)
		rock.stem(point - Vector3.UP * 0.055, point, 0.7, rng.randf_range(0.51, 0.56), pigment, 8)
	var ground := rock.finish(_region, "Basalt")
	ground.create_trimesh_collision()
	ground.get_child(0).collision_layer = PhysicsLayers.SOLID_WORLD
	lava.finish(_region, "Lava", Vector3.ZERO, false, true)
	var steam := gas.finish(_region, "Vents")
	var material := steam.mesh.surface_get_material(0) as StandardMaterial3D
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color.a = 0.23
