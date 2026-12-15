shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, fog_disabled;

#include "res://assets/shaders/fire_field.gdshaderinc"
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec2 lean;
uniform sampler2D heat_screen : hint_screen_texture, repeat_disable, filter_linear;

void fragment() {
	// Clip the plume against the actual deformed gel and opaque scene.
	vec3 dir = normalize(VERTEX);
	vec3 ray = mat3(INV_VIEW_MATRIX) * dir;
	vec3 origin = (CAMERA_POSITION_WORLD - fire_origin) / fire_extent;
	vec3 slope = ray / fire_extent;
	float depth = textureLod(opaque_depth, SCREEN_UV, 0.0).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float stop = min(length(VERTEX), length(hit.xyz / hit.w));
	// Intersect the ellipsoid expanded by a thin, buoyant layer of hot air.
	vec3 axis = normalize(slope);
	float closest = -dot(origin, axis);
	vec3 mid = origin + axis * closest;
	float edge = length(mid);
	float limit = 1.52;
	if (edge >= limit || closest < 0.0) { discard; }
	float span = sqrt(limit * limit - edge * edge);
	float start = max(0.0, closest - span);
	float end = min(stop * length(slope), closest + span);
	if (end <= start) { discard; }
	float ds = (end - start) / 28.0;
	vec3 light = vec3(0.0);
	float opacity = 0.0;
	float haze = 0.0;
	float smoke = 0.0;
	float shield = smoothstep(0.72, 1.01, edge);
	for (int i = 0; i < 28; i++) {
		vec3 p = origin + axis * (start + (float(i) + 0.5) * ds);
		float gap = length(p) - 1.0;
		if (gap < -0.08 || p.y < -0.96) { continue; }
		float rise = 0.2 + 0.8 * smoothstep(-0.84, 1.0, p.y);
		vec3 q = p;
		q.xz -= lean * max(0.0, gap);
		float n = fire_flow(q * 1.43);
		float layer = 0.022 + 0.058 * burn;
		float burst = smoothstep(0.08, 0.35, n) * burn;
		float reach = layer + rise * burst * 0.32;
		float heat = (reach - gap) / layer + n * 1.42 - 0.57;
		float root = smoothstep(-0.08, 0.015, gap) * smoothstep(-0.96, -0.5, p.y);
		float gas = fire_sheet(heat * 0.48) * root * shield * (0.12 + burn * 0.95);
		float a = (1.0 - opacity) * (1.0 - exp(-gas * ds * 4.6));
		float temp = clamp(0.51 + 0.9 * n - 1.68 * max(0.0, gap) + 0.13 * heat, 0.0, 1.0);
		light += fire_radiance(temp) * a;
		opacity += a;
		float vapor = smoothstep(0.025, 0.17, gap) * (1.0 - smoothstep(0.17, 0.51, gap)) * ds;
		haze += vapor * rise * (0.7 + n);
		smoke += vapor * smoothstep(0.04, 0.28, n) * smoothstep(0.5, 1.16, p.y);
	}
	// Restrict screen refraction to the silhouette. Sample only opaque scene colour.
	float air = smoothstep(1.0, 1.09, edge) * burn;
	float distortion = clamp(haze * air * 1.85, 0.0, 0.58);
	if (distortion > 0.001) {
		float wave = fire_flow(mid * 1.6);
		vec2 shift = vec2(wave, sin(wave * 8.0) * 0.21) * 0.012 * burn;
		vec3 behind = textureLod(heat_screen, SCREEN_UV + shift, 0.0).rgb;
		vec3 tint = mix(behind, vec3(0.16, 0.12, 0.10), min(0.25, smoke * 0.7));
		light += (1.0 - opacity) * distortion * tint;
		opacity += (1.0 - opacity) * distortion;
	}
	ALBEDO = light / max(opacity, 0.0001);
	ALPHA = opacity * smoothstep(0.0, 0.08, burn);
}
