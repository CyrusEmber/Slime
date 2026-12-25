extends "res://scripts/environment/islet_graybox.gd"

## A sheltered, level nursery on the crown of a single island.
## Use the normal terrain rings, beach materials, foliage, erosion and Crest sea.
const Rig := preload("res://scripts/render/islet_sunset.gd")
const Weather := preload("res://scripts/environment/weather_state.gd")
const DUSK := 18.93
const PLAY_RADIUS := 1.92
const CENTER := Vector3(ORIGIN.x, 0.94, ORIGIN.y)
var rig := Rig.new()
var air := Weather.new()
var _render_settings: Dictionary


func build(camera: Camera3D) -> void:
	var env: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	_render_settings = JSON.parse_string(FileAccess.get_file_as_string("res://data/render.json"))
	air.configure(_render_settings, "sunset", 0.0)
	add_child(rig)
	rig.configure(Rig.weather_profile(_render_settings, "sunset"), true, env.water.rain.streak_speed)
	rig.track_camera(camera, env.water.level)
	# No church sources on this island. Use the renderer's normal coastal eclipse.
	rig.set_ember(null, Vector3(0.48, 0, -0.88))
	rig.sample(air, DUSK)
	camera.cull_mask &= ~IslandProps.SHORE_MASK
	if not RenderingServer.get_rendering_device():
		return
	var ids: Array[String] = ["islet_sand", "beach_sedge", "beach_stone", "beach_bark", "beach_frond"]
	if not _prepare_land(env, ids):
		push_error("Could not load title island materials")
		return
	_stretch = Vector2.ONE
	_terrace = CENTER
	_grove(env)
	_build_land(env, _material_library.get_material("islet_sand"))
	_build_crest(env.water.level)
	_build_grass(env.grass_patches, _material_library.get_material("beach_sedge"))
	_short_grass()
	_build_dune_details(env, _material_library.get_material("beach_stone"))
	_build_palm(env)
	_headlands()


func _ground_height(x: float, z: float, ground: float) -> float:
	var radius := Vector2(x, z).distance_to(ORIGIN)
	return lerpf(CENTER.y, ground, smoothstep(PLAY_RADIUS, PLAY_RADIUS + 1.52, radius))


func _grove(env: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(env.beach_seed)
	env.grass_patches = []
	env.land_stones_xz = []
	env.flower_groups_xz = []
	# Leave a clear playable circle. The seaward rim carries short grasses only.
	for i in 16:
		var dir := Vector2.from_angle(TAU * i / 16.0)
		var foot := ORIGIN + dir * rng.randf_range(2.24, 2.76)
		var width := rng.randf_range(0.36, 0.59)
		env.grass_patches.append([foot.x, foot.y, width, width * 0.81])
		if absf(dir.x) > 0.53:
			env.flower_groups_xz.append([foot.x, foot.y])
			if i % 2 == 0:
				env.land_stones_xz.append([foot.x, foot.y])
		if i == 9:
			env.palm_xz = [foot.x, foot.y]


func _short_grass() -> void:
	# The trampling gradient leaves the common play area open at juvenile eye height.
	var rng := RandomNumberGenerator.new()
	rng.seed = 9137
	var tufts: Array[Transform3D] = []
	for i in 1320:
		var radius := sqrt(rng.randf()) * 2.28
		var at := ORIGIN + Vector2.from_angle(rng.randf() * TAU) * radius
		var growth := smoothstep(0.83, 2.18, radius)
		var height := rng.randf_range(0.06, 0.16) + growth * rng.randf_range(0.12, 0.56)
		var width := 0.36 + growth * 0.4
		var axes := Basis.from_scale(Vector3(width, height, width)).rotated(Vector3.UP, rng.randf() * TAU)
		tufts.append(Transform3D(axes, Vector3(at.x, height_at(at.x, at.y) - 0.006, at.y)))
	_add_grass_batch(IsletAssets.grass_tuft(6), _material_library.get_material("beach_sedge"), tufts)


func _headlands() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9221
	var stacks := SurfaceTool.new()
	stacks.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		for i in 24:
			var slope := float(i) / 23.0
			var z := lerpf(58.0, 15.0, slope)
			var x: float = (0.21 + slope * 0.52) * z * side
			var foot := CENTER + Vector3(x, -2.4, -z)
			var radii := Vector2(rng.randf_range(1.7, 3.6), 2.6)
			var height := 1.7 + rng.randf_range(0.5, 2.4) * (1.0 + sin(slope * TAU * 2.0))
			IsletAssets.add_stack(stacks, foot, radii, height, rng)
	stacks.generate_normals()
	var rock := StandardMaterial3D.new()
	rock.vertex_color_use_as_albedo = true
	_place_mesh(stacks.commit(), Vector3.ZERO, rock)


func _physics_process(delta: float) -> void:
	air.step(delta, CENTER)
	rig.sample(air, DUSK)
