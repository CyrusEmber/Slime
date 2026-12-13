#[compute]
#version 450

// Crest-Godot update_dyn_waves + inject_dyn_waves (MIT, see LICENSE).
// One moving cascade, using Slime's completed current and waterline footprint.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set=0,binding=0) uniform sampler2D previous_wave;
layout(set=0,binding=1,rgba16f) uniform writeonly image2D next_wave;
layout(set=0,binding=2,rgba32f) uniform readonly image2D flow;
layout(set=0,binding=3) uniform sampler2D bed;
layout(set=0,binding=4,rgba32f) uniform writeonly image2D surface;

layout(push_constant, std430) uniform Params {
	vec4 grid;       // moving origin xz, spacing, seconds
	vec3 lake;       // bed extent, level, active depth
	uint unused;
	vec4 body;       // contact centre xz, radius, load or negative settling rate
	vec2 motion;
	int shift;
	int rotation;
} pc;

// RG and BA each hold height and vertical velocity, for detail and bow respectively.
const vec2 sphere_weight = vec2(0.28, 2.0);
const float damping = 0.9;

// Resolution-independent falloff (band-filtered step, Ottosson).
float interaction_falloff(float a, float x) {
	float ax = a * x;
	float ax2 = ax * ax;
	return ax / (1.0 + ax2 * ax2 * ax2);
}

float inject_sphere(vec2 world_pos, float min_wavelength, float strength) {
	if (pc.body.w <= 0.0 || pc.body.z <= 0.0) return 0.0;
	float radius = pc.body.z * 1.1;
	float lod_weight = smoothstep(0.5, 1.5, radius / pc.grid.z);
	vec2 offset = world_pos - pc.body.xy;
	float dist = length(offset);
	float signed_dist = dist - radius;
	vec2 sdf_normal = offset / max(dist, 1e-4);

	// The existing impact solver owns vertical entry and exit.
	// Horizontal motion: raise in the direction of motion, drop behind.
	float force_horiz = 0.0;
	if (signed_dist > 0.0 || signed_dist < -radius * 0.109) {
		force_horiz = sign(signed_dist) * dot(sdf_normal, pc.motion)
			* interaction_falloff(1.43 / min_wavelength, abs(signed_dist));
		if (signed_dist < 0.0) {
			force_horiz *= 1.55;
		}
	}

	float weight = 0.75 * strength * pc.body.w;
	return lod_weight * weight * force_horiz * 0.2 / min_wavelength;
}

void main() {
	ivec2 id = ivec2(gl_GlobalInvocationID.xy);
	ivec2 dims = imageSize(next_wave);
	if (any(greaterThanEqual(id, dims))) return;
	float grid_size = pc.grid.z;
	float dt = pc.grid.w;
	vec2 world_pos = pc.grid.xy + (vec2(id) + 0.5) * grid_size;
	float water_depth = pc.lake.y - textureLod(bed, world_pos / pc.lake.x + 0.5, 0.0).r;
	bool bow = (pc.rotation & (1 << 30)) != 0;
	if (water_depth < 0.003) {
		if (bow) imageStore(surface, id, vec4(0.0));
		imageStore(next_wave, id, vec4(0.0));
		return;
	}

	// Spread the bow force over a fraction of the actual contact radius.
	vec2 wavelength = vec2(2.0 * grid_size, max(2.0 * grid_size, 0.72 * pc.body.z));
	vec2 c2 = 9.81 * vec2(wavelength.x / 6.2831853, min(water_depth, pc.lake.z));
	float speed_limit = 0.7 * grid_size / dt;
	c2 = min(c2, speed_limit * speed_limit);
	vec4 current = imageLoad(flow, id);
	vec2 flow_vel = current.yz / max(0.025, min(water_depth, pc.lake.z) + current.x);
	ivec2 shift = ivec2(bitfieldExtract(pc.shift, 0, 16), pc.shift >> 16);
	vec2 uv_src = (vec2(id + shift) + 0.5 - dt * flow_vel / grid_size) / vec2(dims);
	float dist_to_edge = min(min(uv_src.x, 1.0 - uv_src.x), min(uv_src.y, 1.0 - uv_src.y));
	float weight_edge = mix(0.95, 1.0, clamp(dist_to_edge / 0.1, 0.0, 1.0));

	vec4 fv = textureLod(previous_wave, uv_src, 0.0);
	vec2 f = fv.xz;
	vec2 v = fv.yw;
	vec2 e = 1.0 / vec2(dims);
	vec2 fxm = textureLod(previous_wave, uv_src - vec2(e.x, 0.0), 0.0).xz;
	vec2 fxp = textureLod(previous_wave, uv_src + vec2(e.x, 0.0), 0.0).xz;
	vec2 fzm = textureLod(previous_wave, uv_src - vec2(0.0, e.y), 0.0).xz;
	vec2 fzp = textureLod(previous_wave, uv_src + vec2(0.0, e.y), 0.0).xz;

	// Wave equation (explicit Euler).
	vec2 laplacian = fxm + fxp + fzm + fzp - 4.0 * f;
	v += dt * c2 / (grid_size * grid_size) * laplacian;
	v *= 1.0 - min(1.0, damping * dt);
	v *= weight_edge;
	f = (f + dt * v) * weight_edge;

	// Attenuate in shallows (wave breaking).
	vec2 depth_mul = 1.0 - (1.0 - clamp(2.0 * water_depth / vec2(wavelength.x, 2.0 * pc.lake.z), 0.0, 1.0)) * dt * 2.0;
	f *= depth_mul;

	// A trough cannot push the surface below the sea floor (it would expose
	// the seabed through the surface). Clamp to a fraction of the water
	// column; a no-op in deep water.
	f = max(f, -0.9 * water_depth);

	// Clear newly exposed cells on a window shift. A current cannot wrap a wake.
	if (dist_to_edge < 0.0) {
		f = vec2(0.0);
		v = vec2(0.0);
	}
	vec2 uv = (vec2(id) + 0.5) / vec2(dims);
	float feather = clamp(min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)) / 0.1, 0.0, 1.0);
	v.x += inject_sphere(world_pos, wavelength.x, sphere_weight.x) * feather * dt;
	if (bow) v.y += inject_sphere(world_pos, wavelength.y, sphere_weight.y) * feather * dt;
	vec4 result = vec4(f.x, v.x, f.y, v.y) * exp(dt * min(0.0, pc.body.w));
	if (any(isnan(result)) || any(isinf(result))) result = vec4(0.0);
	imageStore(next_wave, id, result);
	if (bow) {
		current.x = clamp(current.x + result.z, max(-0.11, 0.003 - water_depth), 0.11);
		imageStore(surface, id, current);
	}
}
