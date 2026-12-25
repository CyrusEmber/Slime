shader_type spatial;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
uniform float water_clip_y = 0.0;
uniform float roughness_dry = 0.83;
uniform float roughness_wet = 0.21;
uniform float albedo_scale_dry = 1.0;
uniform float albedo_scale_wet = 0.43;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, world.y)) {
		discard;
	}
	vec2 uv = world.xz + world.y * vec2(0.62, -1.8);
	float detail = value_noise(uv * 82.0, DETAIL_HASH_SCALE);
	vec2 chart = UV * vec2(1.0, 0.5);
	vec3 intact = texture(relief, chart).rgb;
	vec3 chipped = texture(relief, chart + vec2(0.0, 0.5)).rgb;
	vec3 baked = mix(intact, chipped, UV2.x);
	float moss = smoothstep(0.03, 0.90, (1.0 - COLOR.a) * (0.71 + detail * 0.58));
	float strata = value_noise(vec2(uv.x * 7.0, (world.y - world.x * 0.16) * 24.0), DETAIL_HASH_SCALE);
	float tideline = world.y - water_clip_y + (strata - 0.5) * 0.075 + (detail - 0.5) * 0.025;
	vec2 surface = surface_history(world, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, world.xz);
	float wet = max(surface.x, 1.0 - smoothstep(0.08, 0.20, tideline));
	vec3 facet = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(facet, NORMAL) < 0.0) {
		facet = -facet;
	}
	NORMAL = normalize(mix(NORMAL, facet, 0.31 * (1.0 - moss)));
	float cavity = clamp(baked.b * 1.20, 0.18, 1.15);
	vec3 rock = COLOR.rgb * (0.72 + 0.25 * strata + 0.10 * detail) * cavity;
	vec3 lichen = vec3(0.126, 0.188, 0.026) * (0.52 + detail + 0.35 * strata);
	ALBEDO = mix(rock, lichen, moss) * mix(albedo_scale_dry, albedo_scale_wet, wet);
	AO = mix(min(cavity, 1.0), 0.91, moss);
	ROUGHNESS = mix(roughness_dry + 0.12 * detail, roughness_wet, wet * (1.0 - 0.8 * moss));
	NORMAL_MAP = vec3(baked.rg, 1.0);
	NORMAL_MAP_DEPTH = mix(0.82, 0.14, moss) * (1.0 - 0.72 * surface.y);
	ALBEDO = snowy_color(ALBEDO, surface.y) * cloud_transmission(world);
	ROUGHNESS = mix(ROUGHNESS, 0.89, surface.y);
	rain_film(world, world, 1.0, surface, 1.0 - moss, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
}
