shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
#include "res://assets/shaders/gel_focus.gdshaderinc"

uniform sampler2D leaf_ribs : filter_linear_mipmap, repeat_disable;
uniform float roughness_dry = 0.87;
uniform float roughness_wet = 0.43;
varying vec3 world_pos;

void vertex() {
	// Shared tip positions use the same weight on both sides of each joint.
	VERTEX += wind_offset(MODEL_MATRIX, VERTEX, UV.x, wind_response, wind_stiffness);
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, world_pos.y)) {
		discard;
	}
	float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	// With no retained liquid or snow, shelter cannot change the result.
	// Receiver overrides and thaw history still take the full weather path.
	bool dry = receiver_weather.x < 0.0 && (weather_history.x < 0.0
			? world_wetness == 0.0 : all(equal(weather_history, vec3(0.0))));
	vec2 history = dry ? vec2(0.0) : surface_history(world_pos, up, world_pos.xz);
	float wet = max(history.x, 1.0 - smoothstep(0.0, 0.18, world_pos.y));
	vec3 col = max(COLOR.rgb, vec3(0.0)) * (1.0 - wet_darkening * wet);
	float transmission = 0.0;
	if (UV.y > 0.5) {
		vec3 ribs = texture(leaf_ribs, UV2).rgb;
		vec2 bump = (ribs.rg - vec2(128.0 / 255.0)) * vec2(0.392, 0.256);
		NORMAL = normalize(NORMAL + TANGENT * bump.x + BINORMAL * bump.y);
		col *= (1.0 + 0.29 * ribs.b) * (0.88 + 0.27 * smoothstep(-0.72, 0.92, up));
		transmission = 0.14 + 0.10 * (1.0 - max(dot(NORMAL, VIEW), 0.0));
	}
	ALBEDO = snowy_color(col, history.y) * cloud_transmission(world_pos);
	ROUGHNESS = mix(mix(roughness_dry, roughness_wet, wet), 0.9, history.y);
	SPECULAR = mix(0.18, 0.48, wet);
	BACKLIGHT = vec3(transmission * (1.0 - max(wet, history.y)));
	EMISSION = gel_focus(world_pos, up, ALBEDO);
	if (!dry) {
		rain_film(world_pos, world_pos, 1.0, history, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
}
