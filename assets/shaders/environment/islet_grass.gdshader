shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/environment/weather_wind.gdshaderinc"
uniform vec4 rim_lift : source_color = vec4(0.62, 0.76, 0.34, 1.0);
uniform float roughness_dry = 0.86;
uniform float roughness_wet = 0.86;
uniform float albedo_scale_dry = 1.0;
uniform float albedo_scale_wet = 1.0;

varying float height_t;
varying flat float instance_darkening;

void vertex() {
	height_t = clamp(VERTEX.y * 3.2, 0.0, 1.0);
	instance_darkening = clamp(INSTANCE_CUSTOM.x, 0.0, 1.0);
	VERTEX += wind_offset(MODEL_MATRIX, VERTEX, height_t * height_t * 0.12,
			wind_response, wind_stiffness);
}

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 surface = surface_history(p, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y), p.xz);
	float scale = mix(albedo_scale_dry, albedo_scale_wet, surface.x);
	vec3 albedo = COLOR.rgb * scale * mix(1.0, 0.85, instance_darkening);
	ALBEDO = albedo;
	// Sun behind a blade lights it through; this is the strongest stylised cue on the meadow.
	BACKLIGHT = albedo * 0.30 + rim_lift.rgb * 0.14 * height_t;
	ROUGHNESS = mix(roughness_dry, roughness_wet, surface.x);
	SPECULAR = 0.10;
	float frost = surface.y * smoothstep(0.24, 0.82, height_t);
	float sunlight = cloud_transmission(p);
	ALBEDO = snowy_color(ALBEDO, frost) * sunlight;
	BACKLIGHT *= (1.0 - frost) * sunlight;
	rain_film(p, p, 1.0, surface, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
}
