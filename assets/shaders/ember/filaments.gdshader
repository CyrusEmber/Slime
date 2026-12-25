shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, fog_disabled;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/ember/solar_cloud.gdshaderinc"

uniform float elapsed;
uniform float pulse;
uniform bool celestial;
uniform float cover;
uniform float horizon_fade = 1.0;

varying float emission;
varying vec2 plane;

float random_at(float id, float channel) {
	return hash_2d(vec2(id, channel), DETAIL_HASH_SCALE);
}

float field(float distance_along, float seed) {
	return value_noise(vec2(distance_along, seed), DETAIL_HASH_SCALE) - 0.5;
}

void vertex() {
	// Each adjacent pair shares a changing path. Reseed only at zero opacity.
	float id = float(INSTANCE_ID / 2);
	bool fork = (INSTANCE_ID % 2) == 1;
	float side = mod(id, 2.0) * 2.0 - 1.0;
	float period = mix(6.5, 13.0, random_at(id, 1.0));
	float clock = elapsed / period + random_at(id, 2.0);
	float age = fract(clock);
	float seed = 127.0 * random_at(id, 3.0 + floor(clock));
	float seconds = age * period;

	// Trace only the part between separation and reunion for the second strip.
	float split = mix(0.08, 0.46, random_at(seed, 4.0));
	float join = mix(split + 0.22, 0.97, random_at(seed, 5.0));
	float u = fork ? mix(split, join, UV.x) : UV.x;
	float reach = mix(1.6, 5.85, sqrt(random_at(seed, 6.0)));
	float x = u * reach;
	float root = (random_at(seed, 7.0) - 0.5) * 1.95;
	float lift = smoothstep(0.72, 4.8, x);
	float drift = x - seconds * mix(0.22, 0.63, random_at(seed, 8.0));
	float bow = sin(PI * u) * (random_at(seed, 9.0) - 0.5);
	// Neighbouring paths collect into currents, then fan back out at the tips.
	float lane = floor(5.0 * random_at(seed, 20.0)) - 2.0;
	float bind = smoothstep(0.0, 1.1, x) * (1.0 - 0.73 * lift);
	float wandering = field(x * 0.72 - elapsed * 0.24, lane + side * 11.0);
	float guide = lane * (0.13 + 0.22 * sin(1.56 * x + side)) + 0.42 * wandering;
	float spread = sin(root) + bow * 1.2 + lift * (random_at(seed, 10.0) - 0.5);
	float y = mix(spread, guide, bind * 0.84) + lift * (1.05 + 0.34 * side);
	y += smoothstep(0.0, 1.2, x) * (0.32 * field(drift * 0.8, seed)
			+ 0.11 * field(drift * 1.73, seed + 3.0) + 0.032 * field(drift * 4.1, seed + 9.0));
	if (fork) {
		float arc = sin(PI * UV.x);
		y += arc * arc * (0.94 * (random_at(seed, 11.0) - 0.5)
				+ 0.24 * field(2.0 * drift, seed + 17.0));
	}

	// A growing front, then a broken tail that burns away from the root.
	float growth = mix(0.32, 0.56, random_at(seed, 12.0));
	float front = age / growth - (fork ? 0.09 : 0.0);
	float knots = field(x * 6.3 - seconds * 1.3, seed + (fork ? 13.0 : 14.0));
	float life = smoothstep(0.0, 0.12, front - u);
	life *= 1.0 - smoothstep(0.57, 0.81, age - u * 0.18 + knots * 0.21);
	life *= 1.0 - smoothstep(0.87, 1.0, age);
	life *= 1.0 - smoothstep(0.68, 1.0, u);
	if (fork) {
		life *= 0.68 * smoothstep(0.0, 0.13, min(UV.x, 1.0 - UV.x));
	}
	float flow = field(2.2 * x - seconds * 2.4, seed + 18.0);
	float flare = smoothstep(0.24, 0.48, flow);
	float heat = (0.51 + 0.65 * knots + 1.55 * flare) * (1.0 + pulse);
	heat *= mix(0.36, 1.36, random_at(seed, 21.0)) * (1.0 - 0.35 * u);

	// Use the same projected limb as the diffuse corona. Conserve subpixel light.
	float scale = length(MODELVIEW_MATRIX[0].xyz);
	float dist = length(MODELVIEW_MATRIX[3].xyz) / scale;
	float center = dist - 0.35;
	float radius = dist * inversesqrt(max(center * center - 1.0, 0.01));
	float pixel = 2.0 * dist / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y * radius);
	float width = mix(0.032, 0.083, random_at(seed, 19.0)) * (1.0 - u * 0.55);
	float extent = max(width, 5.5 * pixel);
	emission = life * heat * width / extent;
	plane = vec2(side * (cos(root) + x), y + extent * (2.0 * UV.y - 1.0));
	VERTEX = vec3(plane * radius, 0.0);
}

void fragment() {
	vec3 ray = mat3(INV_VIEW_MATRIX) * (-VIEW);
	if (celestial && ray.y < 0.0) { discard; }
	float v = abs(2.0 * UV.y - 1.0);
	float thread = exp(-v * v * 92.0) + 0.23 * exp(-v * v * 5.0);
	float cloud = celestial ? solar_cloud(CAMERA_POSITION_WORLD, ray) : 0.0;
	ALBEDO = vec3(1.0, 0.84, 0.62) * thread * emission;
	ALPHA = smoothstep(0.98, 1.04, length(plane)) * (1.0 - cloud * 0.68)
			* (1.0 - cover * 0.28) * horizon_fade;
}
