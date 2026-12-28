shader_type spatial;
render_mode cull_disabled;

#include "res://scripts/hero1/hero1_cloth_motion.gdshaderinc"

uniform sampler2D albedo : source_color, filter_linear_mipmap;
uniform float roughness;

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	float height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	vec2 surface = snow_sample(wearer_weather.xyw, height, up, UV, snow_slope, snow_retention);
	ALBEDO = snowy_color(texture(albedo, UV).rgb * (1.0 - surface.x * wet_darkening), surface.y);
	ROUGHNESS = mix(mix(roughness, min(roughness, roughness_wet), surface.x), 0.89, surface.y);
	damp_fabric(surface, ALBEDO, ROUGHNESS, SPECULAR);
}
