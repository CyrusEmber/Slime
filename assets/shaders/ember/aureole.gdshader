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

void vertex() {
	plane = VERTEX.xy;
	// Project the sphere's tangent circle onto the plane behind the two arcs.
	float scale = length(MODELVIEW_MATRIX[0].xyz);
	float distance = length(MODELVIEW_MATRIX[3].xyz) / scale;
	float center = distance - 0.35;
	apparent_radius = distance * inversesqrt(max(center * center - 1.0, 0.01));
}

float noise_at(vec2 p) {
	return value_noise(p, DETAIL_HASH_SCALE);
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
	// Keep the measured limb and soft scattered light under the live strands.
	vec2 q = p / (1.0 + smoothstep(0.98, 4.8, radius) * vec2(0.64, 0.15));
	vec2 uv = (vec2(762.0, 502.0) + q * vec2(184.0, -184.0)) / vec2(1536.0, 1024.0);
	vec3 wisps = textureLod(plasma_map, uv, 4.0 * smoothstep(0.0, 0.95, d)).rgb;
	vec2 fade = smoothstep(vec2(0.0), vec2(0.12), min(uv, 1.0 - uv));
	wisps = pow(wisps, vec3(0.69)) * fade.x * fade.y;
	vec3 pearl = vec3(1.0,0.84,0.62);
	vec3 plasma = mix(vec3(1.0,0.50,0.19), pearl, exp(-d * 16.0));
	float cloud = celestial ? solar_cloud(CAMERA_POSITION_WORLD, mat3(INV_VIEW_MATRIX) * (-VIEW)) : 0.0;
	vec3 diffuse = wisps * mix(1.35, 0.95, smoothstep(0.0, 1.5, d));
	ALBEDO = (plasma * core * 0.82 + diffuse) * (1.0 + pulse);
	ALPHA = smoothstep(0.976, 1.0, radius) * (1.0 - cloud * 0.68) * (1.0 - cover * 0.28) * horizon_fade;
}
