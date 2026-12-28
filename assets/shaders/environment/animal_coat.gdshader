shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// One deposit per animal, shared by all articulated pieces.
#include "res://assets/shaders/environment/weather_snow.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/render/cloud_shadow.gdshaderinc"

uniform vec4 wearer_weather = vec4(0.0);
uniform float roughness_dry = 0.78;
uniform float roughness_wet = 0.46;
uniform float wet_darkening = 0.22;
uniform float snow_retention = 0.36;
uniform float snow_slope = 46.0;
varying vec3 coat_world;
varying vec3 coat_rest;

void vertex() {
	coat_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	coat_rest = VERTEX;
}

void fragment() {
	float up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;
	vec2 anchor = coat_rest.xz + coat_rest.y * vec2(0.3, 0.5);
	vec2 history = snow_sample(wearer_weather.xyw, coat_world.y, up, anchor, snow_slope, snow_retention);
	vec3 dye = COLOR.rgb * (1.0 - wet_darkening * history.x);
	ALBEDO = snowy_color(dye, history.y) * cloud_transmission(coat_world);
	ROUGHNESS = mix(mix(roughness_dry, roughness_wet, history.x), 0.88, history.y);
	if (history.x > 0.0) {
		rain_film(coat_world, coat_rest, wearer_weather.z, history, 0.0, 0.0,
				mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
}
