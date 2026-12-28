shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#ifdef SHORE_MIRROR_CLIP
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
#endif

uniform float water_clip_y = 0.0;
#include "res://assets/shaders/environment/swash.gdshaderinc"
uniform float swash_width = 0.0;
uniform vec2 swash_center = vec2(0.0);
uniform vec2 islet_origin = vec2(-3.2, 2.8);
uniform vec2 islet_radii = vec2(7.3, 5.5);
uniform vec4 sand_contact_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D sand_contact : filter_linear, repeat_disable, hint_default_white;
uniform vec4 beach_rect = vec4(0.0);
uniform sampler2D beach_contacts : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform vec4 inland_rect = vec4(0.0);
uniform sampler2D inland_contacts : filter_linear_mipmap, repeat_disable, hint_default_black;
uniform vec4 scorch_rect = vec4(0.0);
uniform sampler2D scorch_map : filter_linear, repeat_disable, hint_default_black;
uniform float facet : hint_range(0.0, 1.0) = 1.0;
uniform float sand_darkening : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_dry = 0.93;
uniform float roughness_wet = 0.24;
instance uniform vec4 fire_light = vec4(0.0);
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#define PUDDLE_RECEIVER
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/gel_focus.gdshaderinc"

varying vec3 world_pos;

const float BAND_Y[12] = float[](-2.0, -1.55, -0.54, -0.23, -0.02, 0.04, 0.14, 0.30, 0.55, 0.80, 0.94, 1.05);
const vec3 BAND_C[12] = vec3[](
	vec3(0.322, 0.435, 0.463), vec3(0.349, 0.494, 0.502), vec3(0.522, 0.608, 0.569),
	vec3(0.722, 0.682, 0.549), vec3(0.868, 0.742, 0.616), vec3(0.898, 0.780, 0.655),
	vec3(0.871, 0.690, 0.490), vec3(0.922, 0.757, 0.565), vec3(0.902, 0.745, 0.541),
	vec3(0.788, 0.678, 0.471), vec3(0.588, 0.596, 0.353), vec3(0.467, 0.529, 0.306));

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
#ifdef SHORE_MIRROR_CLIP
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, world_pos.y)) {
		discard;
	}
#endif
	// Screen derivatives can reverse the face in the main or reflected view.
	vec3 smooth_normal = normalize(NORMAL);
	vec3 plane = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	if (dot(plane, NORMAL) < 0.0) {
		plane = -plane;
	}
	NORMAL = normalize(mix(smooth_normal, plane, facet));
	vec2 xz = world_pos.xz;
	float y = world_pos.y + 0.045 * (value_noise(xz * 1.3, ISLET_HASH_SCALE) - 0.5)
		+ 0.018 * (value_noise(xz * 4.7, ISLET_HASH_SCALE) - 0.5);

	vec3 col = BAND_C[0];
	for (int i = 1; i < 12; i++) {
		col = mix(col, BAND_C[i], smoothstep(BAND_Y[i - 1], BAND_Y[i], y));
	}
	col = pow(col, vec3(2.2));
	// Limit reflected light in the sand bands, leaving deep water and turf alone.
	float sand = smoothstep(-0.54, 0.04, y) * (1.0 - smoothstep(0.55, 0.94, y));
	col *= 1.0 - 0.32 * sand;

	float ripple_band = smoothstep(-0.62, -0.30, y) * (1.0 - smoothstep(-0.06, 0.02, y));
	if (ripple_band > 0.0) {
		float shore = length((xz - islet_origin) / islet_radii);
		float ripple = sin(shore * 92.0 + 5.0 * value_noise(xz * 0.9, ISLET_HASH_SCALE));
		col *= 1.0 + 0.07 * ripple_band * smoothstep(0.2, 0.9, ripple);
	}

	float grain = value_noise(xz * 17.0, ISLET_HASH_SCALE) * 0.6 + value_noise(xz * 41.0, ISLET_HASH_SCALE) * 0.4;
	col *= 0.955 + 0.09 * grain;

	float occlusion = texture(sand_contact, (xz - sand_contact_rect.xy) / sand_contact_rect.zw).r;
	if (beach_rect.z > 0.0) {
		vec2 local = (xz - beach_rect.xy) / beach_rect.zw;
		occlusion *= 1.0 - 0.61 * texture(beach_contacts, local).r;
	}
	if (inland_rect.z > 0.0) {
		vec2 local = (xz - inland_rect.xy) / inland_rect.zw;
		occlusion *= 1.0 - 0.43 * texture(inland_contacts, local).r;
	}
	float height_wet = 1.0 - smoothstep(0.03, 0.17, y);
	// Deposits follow the geometric slope even when facet shading is softened.
	float up = abs((mat3(INV_VIEW_MATRIX) * plane).y);
	vec2 surface = surface_history(world_pos, up, world_pos.xz);
	float wet = max(height_wet, surface.x);
	if (swash_width > 0.0) {
		vec2 uv = (xz - swash_center) / swash_width + 0.5;
		float trail = all(lessThan(abs(uv - 0.5), vec2(0.5))) ? swash_trail(uv) : 0.0;
		trail *= smoothstep(-0.24, -0.04, world_pos.y - water_clip_y);
		col *= 1.0 - 0.36 * trail;
		wet = max(wet, trail);
	}
	// Wet sand has a strong specular response. Suppress the low-poly facet
	// normal there so the waterline does not expose triangle-shaped highlights.
	float wet_facet = facet * (1.0 - smoothstep(0.08, 0.42, wet));
	NORMAL = normalize(mix(smooth_normal, plane, wet_facet));
	ALBEDO = col * mix(1.0, occlusion, 0.7) * (1.0 - sand_darkening * (wet - height_wet));
	AO = occlusion;
	if (fire_light.w > 0.0) {
		vec3 delta = fire_light.xyz - world_pos;
		float falloff = 1.0 - smoothstep(0.15, 2.15, length(delta));
		EMISSION = vec3(1.0, 0.25, 0.028) * fire_light.w * falloff * falloff
				* smoothstep(0.0, 0.3, delta.y) * occlusion;
	}

	ROUGHNESS = mix(roughness_dry, roughness_wet, wet);
	SPECULAR = mix(0.22, 0.55, wet);
	ALBEDO = snowy_color(ALBEDO, surface.y) * mix(1.0, mix(0.94, 1.04, grain) * occlusion, surface.y * 0.65);
	ROUGHNESS = mix(ROUGHNESS, 0.89, surface.y);
	snow_imprint(world_pos, surface.y, up, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS);
	SPECULAR = mix(SPECULAR, 0.22, surface.y);
	// The glossy air/water film belongs on exposed wet sand. Below the
	// swash zone the ocean surface already supplies that reflection.
	float submerged = smoothstep(0.12, 0.85, water_clip_y - world_pos.y);
	ROUGHNESS = mix(ROUGHNESS, 0.86, submerged);
	SPECULAR = mix(SPECULAR, 0.04, submerged);
	if (scorch_rect.z > 0.0 && world_pos.y > water_clip_y) {
		float soot = texture(scorch_map, (xz - scorch_rect.xy) / scorch_rect.zw).r;
		if (soot > 0.0) {
			float mottling = value_noise(xz * 7.8, ISLET_HASH_SCALE) * 0.5 + grain * 0.5;
			soot = smoothstep(0.0, 1.0, soot + (mottling - 0.5) * 2.8 * soot * (1.0 - soot));
			float ash = dot(ALBEDO, vec3(0.21, 0.72, 0.07)) * (0.09 + 0.27 * smoothstep(0.22, 0.8, mottling));
			ALBEDO = mix(ALBEDO, mix(vec3(ash), ALBEDO * 0.24, 0.16), soot);
			ROUGHNESS = mix(ROUGHNESS, 0.97, soot);
			SPECULAR *= 1.0 - 0.7 * soot;
			EMISSION *= 1.0 - 0.8 * soot;
		}
	}
	ALBEDO *= cloud_transmission(world_pos);
	EMISSION += gel_focus(world_pos, up, ALBEDO);
	rain_film(world_pos, world_pos, 1.0, surface, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
}
