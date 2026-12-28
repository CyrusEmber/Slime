shader_type spatial;
#ifdef PICKUP_OVER_WATER
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
#else
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
uniform float roughness_wet = 0.25;
uniform bool glint_enabled = true;
uniform bool use_vertex_tint = false;
varying vec3 pickup_world;
varying vec3 pickup_local;
#endif
#include "res://assets/shaders/pickup_light.gdshaderinc"

uniform vec4 pigment : source_color = vec4(1.0);

void vertex() {
#ifndef PICKUP_OVER_WATER
	pickup_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pickup_local = VERTEX;
#endif
	projected_bounds = project_pickup(MODELVIEW_MATRIX);
}

void fragment() {
#ifdef PICKUP_OVER_WATER
	ALBEDO = pickup_emission(NORMAL, VIEW, VERTEX);
	ALPHA = 1.0;
#else
	vec2 history = surface_history(pickup_world, (mat3(INV_VIEW_MATRIX) * NORMAL).y, pickup_local.xz);
	vec3 tint = use_vertex_tint ? pow(COLOR.rgb, vec3(2.2)) : pigment.rgb;
	ALBEDO = snowy_color(tint * (1.0 - wet_darkening * history.x), history.y);
	ROUGHNESS = mix(mix(1.0, roughness_wet, history.x), 0.88, history.y);
	if (history.x > 0.0) {
		rain_film(pickup_world, pickup_local, receiver_weather.z, history, 0.0, 0.0,
				mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
	if (glint_enabled) { EMISSION = pickup_emission(NORMAL, VIEW, VERTEX); }
#endif
}
