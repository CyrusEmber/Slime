shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
#include "res://assets/shaders/gel_focus.gdshaderinc"

uniform float roughness_dry = 0.87;
uniform float roughness_wet = 0.43;
varying vec3 world_pos;

void vertex() {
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
	float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	float fleck = value_noise(world_pos.xz * 8.0 + world_pos.y * 4.5, ISLET_HASH_SCALE);
	float grain = value_noise(world_pos.xz * 23.0 + world_pos.y * 18.7, ISLET_HASH_SCALE);
	float leaf = step(0.001, UV.x);
	vec2 history = surface_history(world_pos, up, world_pos.xz);
	float wet = max(history.x, 1.0 - smoothstep(0.0, 0.18, world_pos.y));
	vec3 col = COLOR.rgb * (0.86 + 0.19 * fleck + 0.09 * grain) * (1.0 - wet_darkening * wet);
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
	EMISSION = gel_focus(world_pos, up, ALBEDO) + 0.055 * leaf * ALBEDO;
}
