// Fixed weather history and pigment are shared by style, including articulated parts.
#define FIXED_SURFACE
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
uniform vec4 base_tint : source_color = vec4(1.0);
uniform float roughness_dry = 0.84;
uniform float roughness_wet = 0.84;
uniform float metal = 0.0;
uniform bool use_vertex_tint = true;
uniform bool vertex_srgb = false;
#ifdef DOUBLE_SIDED
uniform vec4 leaf_backlight : source_color = vec4(0.0);
#endif

#ifndef FOREST_WIND
void vertex() {
	if (vertex_srgb) {
		COLOR.rgb = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), COLOR.rgb));
	}
}
#endif

void fragment() {
#ifdef DOUBLE_SIDED
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	BACKLIGHT = leaf_backlight.rgb;
#endif
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	vec2 history = surface_history(p, up, p.xz);
	vec3 dye = base_tint.rgb;
	if (use_vertex_tint) { dye *= COLOR.rgb; }
	ALBEDO = dye * (1.0 - wet_darkening * history.x);
	METALLIC = metal;
	ROUGHNESS = mix(roughness_dry, min(roughness_wet, roughness_dry), history.x);
	if (history.x > 0.0) {
		rain_film(p, p, 1.0, history, 0.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
	ALBEDO = snowy_color(ALBEDO, history.y);
	ROUGHNESS = mix(ROUGHNESS, 0.88, history.y);
}
