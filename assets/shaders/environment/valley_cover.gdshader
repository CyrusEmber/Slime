shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
#include "res://assets/shaders/gel_focus.gdshaderinc"

uniform float roughness_dry = 0.87;
uniform float roughness_wet = 0.43;
varying vec3 world_pos;
varying vec3 rest;

// Interpolate neighbouring slices to avoid projecting stripes down steep crowns.
float foliage(vec3 p) {
	float level = floor(p.y);
	float f = fract(p.y);
	vec2 layer = vec2(13.0, 27.0);
	return mix(value_noise(p.xz + level * layer, ISLET_HASH_SCALE),
			value_noise(p.xz + (level + 1.0) * layer, ISLET_HASH_SCALE), f * f * (3.0 - 2.0 * f));
}

void vertex() {
	rest = VERTEX;
	// UV.x is the leaf weight. Timber and stone keep their collision poses.
	if (UV.x > 0.0) {
		VERTEX += wind_offset(MODEL_MATRIX, VERTEX, UV.x, wind_response, wind_stiffness);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, world_pos.y)) {
		discard;
	}
	if (!IN_SHADOW_PASS) {
		float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
		// Keep the pattern attached to the leaf clusters as they sway.
		float pixel = length(fwidth(rest));
		float fleck = mix(foliage(rest * 8.0), 0.5, smoothstep(0.045, 0.16, pixel));
		float grain = mix(value_noise(rest.xz * 23.0 + rest.y * 18.7, ISLET_HASH_SCALE), 0.5, smoothstep(0.015, 0.07, pixel));
		float leaf = step(0.001, UV.x);
		vec2 history = surface_history(world_pos, up, world_pos.xz);
		float wet = max(history.x, 1.0 - smoothstep(0.0, 0.18, world_pos.y));
		// MSAA can extrapolate vertex colours beyond the triangle on narrow leaf edges.
		vec3 col = max(COLOR.rgb, vec3(0.0)) * (0.86 + 0.19 * fleck + 0.09 * grain) * (1.0 - wet_darkening * wet);
		float transmission = 0.0;
		if (leaf > 0.0) {
			float cluster = foliage(rest * 3.7);
			float gaps = smoothstep(0.34, 0.71, mix(cluster, fleck, 0.49) + 0.24 * (grain - 0.5));
			float crown = smoothstep(-0.72, 0.92, up + (cluster - 0.5) * 0.87);
			col *= (0.82 + 0.36 * gaps) * (0.88 + 0.32 * crown);
			float rim = 1.0 - max(dot(NORMAL, VIEW), 0.0);
			transmission = (0.25 + 0.75 * gaps) * (0.11 + 0.24 * crown + 0.25 * rim);
		} else if (UV.y < 0.5) {
			float bark = value_noise(rest.xz * 13.0 + rest.y * vec2(0.61, 0.42), ISLET_HASH_SCALE);
			col *= 0.67 + 0.52 * bark + 0.15 * smoothstep(0.0, 1.25, rest.y);
		}
		if (UV.y > 0.5) {
			float strata = world_pos.y + 0.12 * world_pos.x + 0.05 * world_pos.z;
			float seam = value_noise(vec2(dot(world_pos.xz, vec2(0.41, 0.26)), strata * 1.86 + fleck * 0.25), ISLET_HASH_SCALE);
			col *= 0.84 + 0.29 * smoothstep(0.25, 0.63, seam);
			float moss = smoothstep(0.52, 0.84, up) * smoothstep(0.49, 0.86, seam + fleck * 0.23);
			col = mix(col, col * vec3(0.70, 0.89, 0.44), moss);
		}
		ALBEDO = snowy_color(col, history.y) * cloud_transmission(world_pos);
		ROUGHNESS = mix(mix(roughness_dry, roughness_wet, wet), 0.9, history.y);
		SPECULAR = mix(0.25, 0.48, wet);
		// Forward+ applies the leaf pigment and each light's colour and attenuation.
		BACKLIGHT = vec3(transmission * (1.0 - max(wet, history.y)));
		EMISSION = gel_focus(world_pos, up, ALBEDO);
		rain_film(world_pos, world_pos, 1.0, history, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
}
