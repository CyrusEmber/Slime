shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
uniform float roughness_dry = 0.50;
uniform float roughness_wet = 0.22;

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 surface = surface_history(p, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, p.xz);
	ALBEDO = COLOR.rgb * (1.0 - wet_darkening * surface.x);
	ROUGHNESS = mix(roughness_dry, roughness_wet, surface.x);
	ALBEDO = snowy_color(ALBEDO, surface.y) * cloud_transmission(p);
	ROUGHNESS = mix(ROUGHNESS, 0.89, surface.y);
	rain_film(p, p, 1.0, surface, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
}
