shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, fog_disabled;

#include "res://assets/shaders/noise_2d.gdshaderinc"

#include "res://assets/shaders/ember/solar_cloud.gdshaderinc"

uniform float pulse;
uniform bool celestial;
uniform float cover;
uniform float elapsed;
uniform float horizon_fade = 1.0;
uniform sampler2D plasma_map : source_color, filter_linear_mipmap, repeat_disable;
varying vec2 plane;
varying float apparent_radius;
varying float wide;

void vertex() {
	plane = VERTEX.xy;
	// Project the sphere's tangent circle onto the plane behind the two arcs.
	float scale = length(MODELVIEW_MATRIX[0].xyz);
	float distance = length(MODELVIEW_MATRIX[3].xyz) / scale;
	float center = distance - 0.35;
	apparent_radius = distance * inversesqrt(max(center * center - 1.0, 0.01));
	// Small projected discs need broader bundles to survive filtering.
	wide = 1.0 - smoothstep(1.6, 4.6, PROJECTION_MATRIX[1][1]);
}

float noise_at(vec2 p) {
	return value_noise(p, DETAIL_HASH_SCALE);
}

// Bend thin bundles of light along a shared flow, then spread them into fans.
float threads(vec2 p, float time, float width) {
	float bend = noise_at(p * vec2(0.97, 1.9) - vec2(time, 0.0));
	float v = p.y + 0.38 * (bend - 0.5);
	float twist = noise_at(vec2(p.x * 2.2 - time, v * 6.0));
	float strand = (v + twist * 0.09) * width;
	float fine = noise_at(vec2(p.x * 4.75 - time, strand));
	float ridge = abs(noise_at(vec2(p.x * 1.63 - time, strand * 0.21)) - 0.5);
	float aa = smoothstep(0.35, 1.55, fwidth(strand));
	float thread = mix(exp(-ridge * 16.0), 0.19, aa);
	return (0.072 + thread * 0.96) * mix(0.16 + fine * fine * 2.1, 0.78, aa);
}

void fragment() {
	if (celestial && (mat3(INV_VIEW_MATRIX) * VIEW).y > 0.0) { discard; }
	vec2 p = plane / apparent_radius;
	float radius = length(p);
	float d = max(radius - 1.0, 0.0);
	float t = elapsed * 0.064;
	vec2 n = p / max(radius, 0.001);
	float corona = noise_at(n * 9.0 + t) + 0.55 * noise_at(n * 28.0 - t);
	float fringe = noise_at(n * 77.0 + n.yx * d * 9.0 + t);
	float jets = smoothstep(0.41, 1.26, corona) * (0.30 + fringe * fringe);
	float core = exp(-d * 54.0) * 1.55 + exp(-d * 7.0) * (0.21 + jets * 1.7);
	float brush = noise_at(n * 37.0 + n.yx * (d * 14.0 + t));
	core += exp(-d * 3.1) * (0.05 + brush * brush * jets * 0.67);
	// Two asymmetric streamers rise from the east and west limbs.
	float x = max(abs(p.x) - 0.76, 0.0) / (1.0 + wide * 0.43);
	float side = sign(p.x);
	float lift = smoothstep(0.0, 3.0, x);
	float base = p.y - lift * (0.91 + 0.26 * side) - 0.094 * sin(x * 3.3 + t + side);
	float y = base / (0.57 + 0.155 * x);
	float stream = y + 0.23 * sin(3.3*x + 1.2*side - t);
	float fan = threads(vec2(x + side * 4.0, stream), t, 57.0) * exp(-stream*stream * 4.8);
	float fork = y - side * 0.76 * sin(2.5*x - side * 0.32);
	fan += threads(vec2(x - side * 2.0, fork), -t * 0.65, 68.0) * exp(-fork*fork * 4.0) * 0.62;
	float mist = threads(vec2(x, y * 0.73 + side), t * 0.52, 49.0);
	fan += mist * exp(-y * y * 0.72) * 0.47;
	// A returning filament fans away from the main sheet, then rejoins it.
	float branch = y + (0.85 + 0.31 * side) * sin(1.52*x + 0.22 * sin(t + side));
	float lace = threads(vec2(x + 2.1, branch), t * 0.8, 31.0);
	fan += (0.08 + lace) * exp(-branch*branch * 7.0) * 0.78;
	float veil = fan * exp(-x * 0.39) * (1.0 - smoothstep(2.65, 4.42, x));
	veil *= smoothstep(0.54, 0.96, abs(p.x)) * (1.0 - smoothstep(2.1, 2.78, abs(p.y)));
	// Pin the texture's measured 182 px inner limb. Stretch the outer field
	// along the equator and move its fine curls independently of the ribbons.
	vec2 q = p / (1.0 + smoothstep(0.98, 4.8, radius) * vec2(0.64, 0.15));
	q += n.yx * (noise_at(p * 1.6 - t) - 0.5) * min(0.14, d * 0.13);
	vec2 uv = (vec2(762.0, 502.0) + q * vec2(184.0, -184.0)) / vec2(1536.0, 1024.0);
	vec3 wisps = texture(plasma_map, uv).rgb;
	vec2 fade = smoothstep(vec2(0.0), vec2(0.12), min(uv, 1.0 - uv));
	wisps = pow(wisps, vec3(0.69)) * fade.x * fade.y;
	vec3 pearl = vec3(1.0,0.84,0.62);
	vec3 plasma = mix(vec3(1.0,0.50,0.19), pearl, exp(-d * 16.0));
	float cloud = celestial ? solar_cloud(CAMERA_POSITION_WORLD, mat3(INV_VIEW_MATRIX) * (-VIEW)) : 0.0;
	vec3 filaments = pearl * veil * (0.49 + wide * 0.43) + wisps * (0.92 + wide * 0.48);
	ALBEDO = (plasma * core * 0.82 + filaments) * (1.0 + pulse);
	ALPHA = smoothstep(0.976, 1.0, radius) * (1.0 - cloud * 0.68) * (1.0 - cover * 0.28) * horizon_fade;
}
