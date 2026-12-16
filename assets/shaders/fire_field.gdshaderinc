uniform sampler3D fire_noise : repeat_enable, filter_linear;
uniform sampler3D fire_bake : repeat_disable, filter_linear;
uniform vec3 fire_origin;
uniform vec3 fire_extent = vec3(0.5);
uniform float burn = 0.4;
uniform float fire_time;
uniform float flicker = 1.0;
#ifndef SLIME_FIRE
#include "res://assets/shaders/slime_water.gdshaderinc"
uniform bool has_surface = false;
uniform sampler2D fire_screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;

float surface_distance(vec3 point) {
	if (!has_surface) { return 1.0; }
	return point.y - slime_surface(point.xz);
}

float dry_fraction(vec3 point) {
	return smoothstep(-0.015, 0.045, surface_distance(point));
}

// Transparent water isn't in the screen copy. Don't project the seabed into the air.
float background_visibility(vec2 uv, mat4 inv_projection, mat4 inv_view) {
	if (!has_surface) { return 1.0; }
	float depth = textureLod(opaque_depth, uv, 0.0).r;
	vec4 hit = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	vec4 world = inv_view * hit;
	return smoothstep(-0.12, 0.12, world.y / max(world.w, 0.00001) - water_level);
}

// Avoid pulling foreground geometry or the edge of the screen into the lens.
vec2 fire_uv(vec2 uv, vec2 offset, float front_depth) {
	vec2 target = uv + offset;
	vec2 margin = min(target, 1.0 - target);
	float depth = textureLod(opaque_depth, target, 0.0).r;
	return uv + offset * step(depth, front_depth) * smoothstep(0.0, 0.02, min(margin.x, margin.y));
}

#endif

// One filtered volume per frame, stacked along Z. Keep taps inside their own frame.
float fuel(vec3 p, float phase) {
	vec3 uv = vec3(p.x * 0.32 + 0.5, p.y, p.z * 0.38 + 0.5);
	if (any(lessThan(uv, vec3(0.0))) || any(greaterThan(uv, vec3(1.0)))) { return 0.0; }
	float t = mod(fire_time * 30.0 + phase, 48.0);
	float z = (uv.z * 31.0 + 0.5) / 32.0;
	float a = textureLod(fire_bake, vec3(uv.xy, (floor(t) + z) / 48.0), 0.0).r;
	float b = textureLod(fire_bake, vec3(uv.xy, (mod(floor(t) + 1.0, 48.0) + z) / 48.0), 0.0).r;
	return mix(a, b, fract(t));
}

// Layer a slowly folding plume with faster, vertically stretched fine eddies.
float fire_flow(vec3 p) {
	vec3 uv = p * vec3(0.28, 0.085, 0.28);
	uv.y -= fire_time * 0.44;
	float fold = textureLod(fire_noise, uv, 0.0).r - 0.5;
	uv.y += 0.06 * sin(p.x * 4.0 + p.z * 2.4 + fire_time * 2.6);
	uv.x += 0.05 * sin(p.y * 3.1 - fire_time * 3.6 + p.z);
	uv.xz += vec2(0.31, -0.26) * fold;
	float sheet = textureLod(fire_noise, uv * 2.17 + vec3(0.3, fire_time * 0.22, 0.0), 0.0).r;
	float wisps = textureLod(fire_noise, uv * 5.31 + vec3(0.0, fire_time * 0.54, 0.6), 0.0).r;
	return fold * 0.76 + (sheet - 0.5) * 0.42 + (wisps - 0.5) * 0.11;
}

vec3 fire_radiance(float heat) {
	float t = clamp(heat, 0.0, 1.0);
	vec3 palette = mix(vec3(0.54, 0.018, 0.002), vec3(1.0, 0.16, 0.005), smoothstep(0.0, 0.48, t));
	palette = mix(palette, vec3(1.0, 0.62, 0.045), smoothstep(0.48, 0.83, t));
	palette = mix(palette, vec3(1.0, 0.94, 0.64), smoothstep(0.83, 1.0, t));
	return palette * (0.26 + 4.45 * t * t) * flicker;
}
