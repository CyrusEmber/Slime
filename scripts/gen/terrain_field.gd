class_name TerrainField
extends RefCounted

var cfg: Dictionary
var _seed: int
var _n_edge: FastNoiseLite
var _n_ground: FastNoiseLite

const GRID_SIZE   := 320
const WORLD_SIZE  := 40.0
const BASE_EDGE_Z := 1.5
const WATER_Y     := -0.35
const BEACH_SLOPE := 0.085

# cross-section, from grass inward to water:
#   lip    0.30 m  rounded grass lip
#   riser  0.35 m  near-vertical soil face, hidden behind the stone wall
#   beach  6.0 m   dry sand down to the water line
func setup(config: Dictionary, seed_value: int) -> void:
	cfg   = config
	_seed = seed_value

	_n_edge = FastNoiseLite.new()
	_n_edge.noise_type   = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_edge.seed         = seed_value
	_n_edge.frequency    = 0.12

	_n_ground = FastNoiseLite.new()
	_n_ground.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_n_ground.seed       = seed_value + 1
	_n_ground.frequency  = 0.30

func edge_z(x: float) -> float:
	return BASE_EDGE_Z + 1.5 * _n_edge.get_noise_1d(x)

func _grass_top() -> float:
	return float(cfg.get("grass_top_m", 1.1))

func _lip_run() -> float:
	return float(cfg.get("lip_run_m", 0.30))

func _slope_run() -> float:
	return float(cfg.get("riser_run_m", 0.35))

func _beach_start() -> float:
	return _lip_run() + _slope_run()

func height_at(x: float, z: float) -> float:
	var top: float = _grass_top()
	var lip: float = _lip_run()
	var riser: float = _slope_run()
	var t: float = z - edge_z(x)

	if t <= 0.0:
		return top + 0.055 * _n_ground.get_noise_2d(x, z) \
			+ 0.018 * _n_ground.get_noise_2d(x * 0.35, z * 0.35)
	if t < lip:
		return top - 0.06 * smoothstep(0.0, 1.0, t / lip)
	if t < lip + riser:
		return lerpf(top - 0.06, 0.0, (t - lip) / riser)

	var b: float = t - lip - riser
	var y: float = -BEACH_SLOPE * b + 0.02 * minf(b, 1.0) * _n_ground.get_noise_2d(x, z)
	return maxf(y, -1.2)

func grass_mask_at(x: float, z: float) -> float:
	var t: float = z - edge_z(x)

	var base_mask: float
	if t <= -0.10:
		base_mask = 1.0
	elif t < 0.18:
		base_mask = smoothstep(0.18, -0.10, t)
	else:
		base_mask = 0.0

	# only the last metre before the lip is broken up; the terrace stays solid
	var speckle_w: float = smoothstep(-1.6, -0.10, t)
	var speckle: float = lerpf(1.0,
		clampf(0.82 + 0.36 * _n_ground.get_noise_2d(x * 3.0, z * 3.0), 0.0, 1.0),
		speckle_w)
	return base_mask * speckle

func beach_line_z(x: float) -> float:
	# where the sand reaches the water plane
	return edge_z(x) + _beach_start() + (-WATER_Y) / BEACH_SLOPE

func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain"

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step: float = WORLD_SIZE / float(GRID_SIZE)
	var half: float = WORLD_SIZE * 0.5

	var heights := PackedFloat32Array()
	heights.resize((GRID_SIZE + 1) * (GRID_SIZE + 1))
	for zi in range(GRID_SIZE + 1):
		for xi in range(GRID_SIZE + 1):
			heights[zi * (GRID_SIZE + 1) + xi] = height_at(-half + xi * step, -half + zi * step)

	var w: int = GRID_SIZE + 1
	for zi in range(GRID_SIZE):
		for xi in range(GRID_SIZE):
			var wx0: float = -half + xi * step
			var wz0: float = -half + zi * step
			var wx1: float = wx0 + step
			var wz1: float = wz0 + step

			var h00: float = heights[zi       * w + xi    ]
			var h10: float = heights[zi       * w + xi + 1]
			var h01: float = heights[(zi + 1) * w + xi    ]
			var h11: float = heights[(zi + 1) * w + xi + 1]

			var v00 := Vector3(wx0, h00, wz0)
			var v10 := Vector3(wx1, h10, wz0)
			var v01 := Vector3(wx0, h01, wz1)
			var v11 := Vector3(wx1, h11, wz1)

			var n00 := _finite_diff_normal(xi,     zi,     step, heights)
			var n10 := _finite_diff_normal(xi + 1, zi,     step, heights)
			var n01 := _finite_diff_normal(xi,     zi + 1, step, heights)
			var n11 := _finite_diff_normal(xi + 1, zi + 1, step, heights)

			var m00: float = grass_mask_at(wx0, wz0)
			var m10: float = grass_mask_at(wx1, wz0)
			var m01: float = grass_mask_at(wx0, wz1)
			var m11: float = grass_mask_at(wx1, wz1)

			st.set_color(Color(m00, 0.0, 0.0)); st.set_normal(n00); st.add_vertex(v00)
			st.set_color(Color(m10, 0.0, 0.0)); st.set_normal(n10); st.add_vertex(v10)
			st.set_color(Color(m01, 0.0, 0.0)); st.set_normal(n01); st.add_vertex(v01)

			st.set_color(Color(m10, 0.0, 0.0)); st.set_normal(n10); st.add_vertex(v10)
			st.set_color(Color(m11, 0.0, 0.0)); st.set_normal(n11); st.add_vertex(v11)
			st.set_color(Color(m01, 0.0, 0.0)); st.set_normal(n01); st.add_vertex(v01)

	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = st.commit()
	mi.set_surface_override_material(0, _make_terrain_material())
	root.add_child(mi)

	# HeightMapShape3D: map_data is the raw height at 1 m spacing, scaled by step.
	var hmap := PackedFloat32Array()
	hmap.resize(w * w)
	for zi in range(w):
		for xi in range(w):
			hmap[zi * w + xi] = heights[zi * w + xi]

	var shape        := HeightMapShape3D.new()
	shape.map_width   = w
	shape.map_depth   = w
	shape.map_data    = hmap

	var body     := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.name     = "TerrainBody"
	var col      := CollisionShape3D.new()
	col.shape     = shape
	col.scale     = Vector3(step, 1.0, step)
	body.add_child(col)
	root.add_child(body)

	var water_mesh    := PlaneMesh.new()
	water_mesh.size   = Vector2(WORLD_SIZE, 30.0)
	var water_mi      := MeshInstance3D.new()
	water_mi.name     = "Water"
	water_mi.mesh     = water_mesh
	water_mi.position = Vector3(0.0, WATER_Y, 20.0)
	var wmat          := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.16, 0.42, 0.55, 0.75)
	wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wmat.roughness    = 0.12
	wmat.metallic_specular = 0.7
	water_mi.set_surface_override_material(0, wmat)
	root.add_child(water_mi)

	return root

func _finite_diff_normal(xi: int, zi: int, step: float, heights: PackedFloat32Array) -> Vector3:
	var w: int = GRID_SIZE + 1
	var idx: int = zi * w + xi

	var hl: float = heights[idx - 1]            if xi > 0         else heights[idx]
	var hr: float = heights[idx + 1]            if xi < GRID_SIZE  else heights[idx]
	var hd: float = heights[(zi - 1) * w + xi]  if zi > 0         else heights[idx]
	var hu: float = heights[(zi + 1) * w + xi]  if zi < GRID_SIZE  else heights[idx]

	var dx: float = (hr - hl) / (2.0 * step)
	var dz: float = (hu - hd) / (2.0 * step)
	return Vector3(-dx, 1.0, -dz).normalized()

func _make_terrain_material() -> ShaderMaterial:
	var shader_path := "res://assets/shaders/terrain_blend.gdshader"
	var shader: Shader
	if ResourceLoader.exists(shader_path):
		shader = load(shader_path)
	else:
		shader = Shader.new()
		shader.code = _fallback_terrain_shader()

	var mat := ShaderMaterial.new()
	mat.shader = shader

	var palette: Dictionary = cfg.get("palette", {})
	mat.set_shader_parameter("noise_tex",
		ImageTexture.create_from_image(make_noise_texture(_seed + 11, 0.028, 5)))
	mat.set_shader_parameter("soil_color",     Color(palette.get("grass_dark",  "#4e7a24")))
	mat.set_shader_parameter("sand_color",     Color(palette.get("sand",        "#e8d9a8")))
	mat.set_shader_parameter("sand_wet_color", Color(palette.get("sand_wet",    "#c9b98a")))
	mat.set_shader_parameter("blend_scale",    0.22)
	mat.set_shader_parameter("wet_z",          float(cfg.get("wet_band_z", 6.0)))
	return mat

static func make_noise_texture(seed_value: int, freq: float, octaves: int = 4) -> Image:
	var n := FastNoiseLite.new()
	n.noise_type      = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed            = seed_value
	n.frequency       = freq
	n.fractal_octaves = octaves
	return n.get_seamless_image(256, 256)

func _fallback_terrain_shader() -> String:
	return """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
void fragment() {
	ALBEDO = mix(vec3(0.31,0.48,0.14), vec3(0.91,0.85,0.66), 1.0 - COLOR.r);
}
"""
