@tool
extends Node

const CFG_PATH := "res://data/scene_gen.json"

const _TerrainField  := preload("res://scripts/gen/terrain_field.gd")
const _Vegetation    := preload("res://scripts/gen/vegetation.gd")
const _TerraceWall   := preload("res://scripts/gen/terrace_wall.gd")
const _Props         := preload("res://scripts/gen/props.gd")

func _ready() -> void:
	_build()

func _build() -> void:
	for child in get_children():
		child.queue_free()

	var file := FileAccess.open(CFG_PATH, FileAccess.READ)
	if not file:
		push_error("gen_scene.gd: cannot open " + CFG_PATH)
		return
	var json  := JSON.new()
	var err   := json.parse(file.get_as_text())
	file.close()
	if err != OK:
		push_error("gen_scene.gd: JSON parse error: " + json.get_error_message())
		return
	var cfg: Dictionary = json.get_data()
	var seed_val: int   = int(cfg.get("seed", 12345))

	var terrain_cfg: Dictionary = {}
	terrain_cfg.merge(cfg.get("terrain", {}))
	terrain_cfg.merge(cfg.get("terrace", {}))
	terrain_cfg["palette"] = cfg.get("palette", {})

	var field := _TerrainField.new()
	field.setup(terrain_cfg, seed_val)

	# --- terrain mesh + collision + water ---
	var terrain_root := field.build()
	add_child(terrain_root)
	terrain_root.owner = self

	# --- grass ---
	var grass_cfg: Dictionary = cfg.get("grass", {})
	grass_cfg["grass_budget"] = cfg.get("perf", {}).get("grass_budget", 20000)
	var grass_root := _Vegetation.build_grass(field, grass_cfg, seed_val)
	add_child(grass_root)
	grass_root.owner = self

	# --- flowers (round 2+) ---
	var flower_cfg: Dictionary = cfg.get("flower", {})
	var flower_root := _Vegetation.build_flowers(field, flower_cfg, seed_val)
	add_child(flower_root)
	flower_root.owner = self

	# --- terrace wall ---
	var props_cfg: Dictionary = cfg.get("props", {})
	var wall_root := _TerraceWall.build(field, props_cfg, seed_val)
	add_child(wall_root)
	wall_root.owner = self

	# --- palms ---
	var palm_root := _Props.build_palms(field, props_cfg, seed_val)
	add_child(palm_root)
	palm_root.owner = self

	# --- rocks ---
	var rock_root := _Props.build_rocks(field, props_cfg, seed_val)
	add_child(rock_root)
	rock_root.owner = self

	# --- lighting ---
	_build_light(cfg.get("light", {}))

	# --- post / environment ---
	_build_environment(cfg.get("post", {}), cfg.get("light", {}))

	# --- camera ---
	_build_camera(cfg.get("camera", {}))


func _build_camera(ccfg: Dictionary) -> void:
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	cam.fov  = float(ccfg.get("fov", 40.0))
	cam.near = 0.05
	cam.far  = 220.0
	add_child(cam)
	cam.current = true

	var eye_arr: Array    = ccfg.get("eye",    [-2.0, 1.78, -3.5])
	var target_arr: Array = ccfg.get("target", [0.6, 0.55, 4.0])
	var eye    := Vector3(eye_arr[0], eye_arr[1], eye_arr[2])
	var target := Vector3(target_arr[0], target_arr[1], target_arr[2])
	cam.look_at_from_position(eye, target, Vector3.UP)


func _build_light(lcfg: Dictionary) -> void:
	# azimuth 0 = sun sits in front of the camera, behind the subject: backlight.
	# travel direction is from the sun toward the scene.
	var azimuth:   float = deg_to_rad(float(lcfg.get("azimuth_deg",   20.0)))
	var elevation: float = deg_to_rad(float(lcfg.get("elevation_deg", 12.0)))
	var intensity: float = float(lcfg.get("intensity", 2.4))

	var travel := Vector3(
		-sin(azimuth) * cos(elevation),
		-sin(elevation),
		-cos(azimuth) * cos(elevation)).normalized()

	var sun        := DirectionalLight3D.new()
	sun.name       = "Sun"
	sun.position    = -travel * 60.0
	sun.basis       = Basis.looking_at(travel, Vector3.UP)
	sun.light_energy     = intensity
	sun.light_color      = Color(1.0, 0.90, 0.74)
	sun.shadow_enabled   = true
	sun.directional_shadow_mode     = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 70.0
	sun.shadow_blur      = float(lcfg.get("shadow_blur", 1.4))
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 2.2

	var vol_energy: float = float(lcfg.get("volumetric_energy", 0.55))
	sun.light_volumetric_fog_energy = vol_energy

	add_child(sun)
	sun.owner = self

	var ambient := WorldEnvironment.new()
	ambient.name = "WorldEnv"
	add_child(ambient)
	ambient.owner = self


func _build_environment(post: Dictionary, _lcfg: Dictionary) -> void:
	var environment         := Environment.new()
	environment.background_mode  = Environment.BG_SKY
	var sky              := Sky.new()
	var sky_mat          := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color       = Color(0.28, 0.50, 0.88)
	sky_mat.sky_horizon_color   = Color(0.95, 0.86, 0.70)
	sky_mat.ground_bottom_color = Color(0.62, 0.56, 0.44)
	sky_mat.sky_energy_multiplier = 0.55
	sky.sky_material            = sky_mat
	environment.sky                     = sky

	# fixed-color ambient prevents the sky darkening shadows below shadow_floor
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color  = Color(0.55, 0.64, 0.72)
	environment.ambient_light_energy = 0.80
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	match str(post.get("tonemap", "AgX")):
		"AgX":
			environment.tonemap_mode = Environment.TONE_MAPPER_AGX
		"ACES":
			environment.tonemap_mode = Environment.TONE_MAPPER_ACES
		_:
			environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = float(post.get("tonemap_white", 4.0))

	environment.glow_enabled        = true
	environment.glow_hdr_threshold  = float(post.get("bloom_threshold", 1.15))
	environment.glow_intensity      = float(post.get("bloom_intensity", 0.25))
	environment.glow_bloom          = 0.02
	environment.glow_blend_mode     = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	environment.glow_strength       = 1.0

	# aerial perspective: light shafts from the low sun, plus depth separation
	environment.volumetric_fog_enabled       = true
	environment.volumetric_fog_density       = float(post.get("volumetric_density", 0.004))
	environment.volumetric_fog_albedo        = Color(0.92, 0.90, 0.82)
	environment.volumetric_fog_anisotropy    = 0.50
	environment.volumetric_fog_length        = 64.0
	environment.volumetric_fog_detail_spread = 2.0
	environment.volumetric_fog_ambient_inject = 0.20
	environment.volumetric_fog_sky_affect    = 0.0

	# SSAO off: cost > benefit at this grass density; re-enable in round 4 if budget allows
	environment.ssao_enabled = false

	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.04
	environment.adjustment_contrast   = 1.03

	var we := get_node_or_null("WorldEnv") as WorldEnvironment
	if we:
		we.environment = environment
	else:
		var we2       := WorldEnvironment.new()
		we2.name      = "WorldEnv"
		we2.environment = environment
		add_child(we2)
		we2.owner = self
