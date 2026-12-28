extends "res://tests/slime_physics_fixture.gd"

const Kingdom = preload("res://scripts/gen/kingdom.gd")
const Library = preload("res://scripts/materials/material_library.gd")
const PROVIDER := "res://scripts/pcg/ember/ember_landmarks.gd"
const Rig := preload("res://scripts/render/islet_sunset.gd")

class SkyHost extends Node3D:
	var _render_settings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var library := Library.new()
	if not library.load_config(Library.CONFIG_PATH, ["outpost_masonry", "outpost_wood",
			"beach_bark", "beach_frond"]):
		quit(1)
		return
	var weather := Kingdom.WeatherState.new()
	weather.air.wind_speed = 0.0
	if args.is_empty():
		await _walk(library, weather)
		quit(1 if _failed else 0)
		return
	var city := Kingdom.new()
	root.add_child(city)
	city.preview(Vector3.UP * Kingdom.Surface.LIFT, 173, library, weather, true)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	root.world_3d.environment = env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.shadow_enabled = true
	var ground := MeshInstance3D.new()
	ground.mesh = BoxMesh.new()
	ground.scale = Vector3(280, 1, 280)
	ground.position.y = -0.5
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Kingdom.Surface.MOSS
	ground.material_override = grass
	root.add_child(ground)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 47
	var sites: Array[Dictionary] = [
		{"id": 1, "seed": 72, "kind": "chapel", "frame": Transform3D(Basis.IDENTITY, Vector3(-31, 0, 26))},
		{"id": 2, "seed": 73, "kind": "cathedral", "frame": Transform3D(Basis.IDENTITY, Vector3(32, 0, 23))}]
	var layer: Node3D
	if args[0] != "v1":
		layer = load(PROVIDER).new()
		root.add_child(layer)
		var profile: Dictionary = layer.describe({"center": Vector3.ZERO, "seed": 173, "region_id": 1,
				"bounds": Rect2(-26, -22, 52, 58), "gate": Vector3(0, 0, 34.5)})
		if not layer.rebuild(profile, sites, library, weather, false):
			quit(1)
			return
	if args[0] == "probe":
		await _probe(layer, camera, args[2])
		quit(1 if _failed else 0)
		return
	if args[0] in ["eclipse", "metal"]:
		sun.free()
		root.world_3d.environment = null
		var host := SkyHost.new()
		root.add_child(host)
		weather.configure(host._render_settings, "sunset", 0)
		var rig := Rig.new()
		host.add_child(rig)
		rig.configure(host._render_settings.sunset, true, 0.0)
		rig.track_camera(camera, 0.0)
		if rig.has_method("set_ember"):
			rig.call("set_ember", layer, Vector3.FORWARD)
		var detail := args[0] == "metal"
		for i in (49 if detail else 99):
			var hour := 6.0 + 18.0 * float(i) / 95.0
			camera.position = Vector3(0, 5, 165)
			var track := minf(hour, 18.0)
			var yaw := deg_to_rad((track - 6.0) * 15.0)
			var elevation := 11.0 + 55.0 * (1.0 - smoothstep(0.0, 6.0, absf(track - 12.0)))
			var target := camera.position + Vector3(0, tan(deg_to_rad(elevation)), 1).rotated(Vector3.UP, yaw)
			var file := args[1] + "/%03d.png" % i
			if detail:
				hour = 12.0 + 6.0 * smoothstep(2, 45, i)
				camera.fov = 22.0 if i < 48 else 47.0
				if i == 48:
					file = args[2] + "/opening.png"
			elif i >= 96:
				hour = [18.0, 12.0, 0.0][i - 96]
				target = Vector3(0, 38, -12) if i == 96 else camera.position + Vector3(1, 2.246, 0)
				file = args[2] + "/" + ["opening", "noon", "midnight"][i - 96] + ".png"
			rig.sample(weather, hour)
			if detail:
				target = camera.position + rig.sun_direction() if i < 48 else Vector3(0, 38, -12)
			camera.look_at(target)
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(file) != OK:
				quit(1)
				return
		quit(0)
		return
	if args[0] == "corona":
		var focus: Vector3 = layer._effects.get_child(0).position
		for i in 99:
			var night := i >= 64 and i < 96
			env.background_color = Color("202238") if night else Color("aec4d4")
			env.ambient_light_energy = 0.11 if night else 0.52
			sun.light_energy = 0.0 if night else 1.4
			sun.rotation_degrees = Vector3(-28, 165 if i == 98 else -32, 0)
			camera.position = focus + Vector3(0, -7, 35).rotated(Vector3.UP, PI * i / 95.0)
			var target := focus
			var file := args[1] + "/%03d.png" % i
			if i >= 96:
				camera.position = [Vector3(0, 6, 95), Vector3(0, 10, 62), Vector3(-11, 32, 11)][i - 96]
				target = [Vector3(0, 19, -6), Vector3(0, 26, -12), focus][i - 96]
				file = args[2] + "/" + ["opening", "kingdom", "backlit"][i - 96] + ".png"
			camera.look_at(target)
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(file) != OK:
				quit(1)
				return
		quit(0)
		return
	if args[0] == "crest":
		env.background_color = Color("aec4d4")
		env.ambient_light_energy = 0.52
		sun.light_energy = 1.4
		sun.rotation_degrees = Vector3(-28, -32, 0)
		var center := Vector3(32, 0, 23) + Vector3(-4.35, 4.12, 4.25) * 1.22
		for i in 96:
			var angle := deg_to_rad(66.0 * (i - 47) / 95.0)
			camera.position = center + Vector3(0, 0, 2.38).rotated(Vector3.UP, angle)
			camera.look_at(center)
			await RenderingServer.frame_post_draw
			if root.get_texture().get_image().save_png(args[1] + "/%03d.png" % i) != OK:
				quit(1)
				return
		quit(0)
		return
	var shots := {96: "chapel", 97: "cathedral", 98: "backlight", 99: "abbey",
			100: "portal", 101: "apse", 102: "skyline"}
	for i in 103:
		var night := i >= 64 and i < 96
		env.background_color = Color("202238") if night else Color("aec4d4")
		env.ambient_light_energy = 0.11 if night else 0.52
		sun.light_energy = 0.0 if night else 1.4
		sun.rotation_degrees = Vector3(-28, 165 if i == 98 else -32, 0)
		camera.position = Vector3(0, 6, 95).rotated(Vector3.UP, PI * i / 95.0)
		var aim := Vector3(0, 19, -6)
		if i in [96, 97]:
			aim = sites[i - 96].frame.origin + Vector3.UP * (5 if i == 96 else 9)
			camera.position = aim + Vector3(7, -3, 17) * (1.0 if i == 96 else 1.6)
		if i == 98:
			camera.position = Vector3(-13, 24, 15)
			aim = Vector3(0, 36, -12)
		if i >= 99:
			camera.position = [Vector3(-22, 15, 6), Vector3(31, 1, 36),
					Vector3(16, 10, 2), Vector3(0, 13, 40)][i - 99]
			aim = [Vector3(-13, 14, -12), Vector3(32, 5, 26),
					Vector3(32, 8, 22), Vector3(0, 18, -12)][i - 99]
		camera.look_at(aim)
		await RenderingServer.frame_post_draw
		var path := args[1] + "/%03d.png" % i
		if i >= 96:
			path = args[2] + "/" + shots[i] + ".png"
		if root.get_texture().get_image().save_png(path) != OK:
			quit(1)
			return
	quit(0)


func _probe(layer: Node3D, camera: Camera3D, path: String) -> void:
	var fx: Node3D = layer._effects
	fx.set_process(false)
	var form := WaterForm.new()
	form.setup(Profiles.load_form("primitive"), Vector3(0, 0.6, 91), Vector3.ZERO, 1.0, {})
	form.body_surface_material().shader = preload("res://assets/shaders/slime_jelly_water.gdshader")
	root.add_child(form)
	_add_floor(Vector3(0, -0.5, 91), Vector3(8, 1, 8))
	camera.position = Vector3(0, 1.25, 95)
	camera.look_at(Vector3(0, 10, -12))
	await _ticks(60)
	var material := form.body_surface_material()
	var center := form.body_center() + Vector3(0.235, 0.16, 0)
	material.set_shader_parameter("cargo_sphere", Vector4(center.x, center.y, center.z, 0.105))
	material.set_shader_parameter("cargo_color", Color("ffb36a"))
	var orb: MeshInstance3D = fx.get_child(0)
	var samples := []
	for stage in ["ambient", "onset", "peak", "rest"]:
		await process_frame
		if stage == "onset":
			layer.play_resonance(form)
		elif stage == "peak":
			fx._process(0.18)
		elif stage == "rest":
			fx._process(1.1)
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		_check(frame.save_png(path + "/" + stage + ".png") == OK, stage)
		var core := Vector2i(camera.unproject_position(center))
		var sky := Vector2i(camera.unproject_position(orb.position))
		var light := frame.get_region(Rect2i(sky - Vector2i(90, 90), Vector2i(180, 180)))
		var total := 0.0
		for y in range(0, 180, 4):
			for x in range(0, 180, 4):
				total += light.get_pixel(x, y).get_luminance()
		samples.append(Vector2(frame.get_pixelv(core).get_luminance(), total / 2025.0))
	print("core/shell ", samples)
	_check(samples[1].x > samples[0].x and samples[1].y > samples[0].y, "paired_pixels")
	_check(absf(samples[3].x - samples[0].x) < 0.05, "core_rest")
	var spark: Vector3 = fx.sparks.get_instance_transform(1).origin
	camera.position = spark + Vector3.BACK * 6.0
	camera.look_at(spark)
	var wall := MeshInstance3D.new()
	wall.mesh = BoxMesh.new()
	wall.position = spark + Vector3.BACK * 3.0
	root.add_child(wall)
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color.BLACK
	wall.material_override = dark
	for blocked in [false, true]:
		wall.visible = blocked
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var pixel := frame.get_pixelv(Vector2i(camera.unproject_position(spark)))
		_check(pixel.r < 0.1 if blocked else pixel.r > 0.9, "depth_" + str(blocked))


func _walk(library: Library, weather: Kingdom.WeatherState) -> void:
	var layer: Node3D = load(PROVIDER).new()
	layer.name = "EmberLandmarks"
	root.add_child(layer)
	var profile: Dictionary = layer.describe({"center": Vector3.ZERO, "seed": 173})
	var sites: Array[Dictionary] = []
	for kind: String in ["chapel", "cathedral"]:
		var at := Vector3(40 + sites.size() * 30, 0, 0)
		sites.append({"kind": kind, "seed": 73, "id": sites.size(), "frame": Transform3D(Basis.IDENTITY, at)})
	_check(layer.rebuild(profile, sites, library, weather, false), "preview_build")
	var region := Node3D.new()
	root.add_child(region)
	var city := Kingdom.new()
	region.add_child(city)
	city.preview(Vector3.ZERO, 173, library, weather, true)
	_check(city.position == Vector3.UP * Kingdom.Surface.LIFT, "preview_lift")
	region.free()
	_check(layer.rebuild(profile, sites, library, weather, true), "church_build")
	for site in sites:
		var door: Vector3 = site.frame * profile.lots[site.kind].door
		var ground := _add_floor(door + Vector3.DOWN * 0.5, Vector3(12, 1, 24))
		var form := WaterForm.new()
		form.setup(Profiles.load_form("primitive"), door + Vector3(0, 0.6, 1), Vector3.ZERO, 1.0, {})
		root.add_child(form)
		await _ticks(60)
		Input.action_press("move_forward")
		for i in 420:
			await physics_frame
			if form.body_center().z < 2.5:
				break
		Input.action_release("move_forward")
		_check(form.body_center().z < 2.5 and form.body_center().y > 0, site.kind + "_threshold")
		form.free()
		ground.free()
		await _ticks(2)
