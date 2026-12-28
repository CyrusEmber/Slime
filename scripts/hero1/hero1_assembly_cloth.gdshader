shader_type spatial;
render_mode cull_disabled;

#include "res://scripts/hero1/hero1_cloth_motion.gdshaderinc"

uniform vec4 dye : source_color;
uniform float roughness;
uniform float metallic;

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 world = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	// The static cape has no UVs. The inner collar is sheltered by its outer fold.
	vec2 surface = upper ? vec2(0.0) : snow_sample(wearer_weather.xyw, world.y, up, cloth_rest, snow_slope, snow_retention);
	ALBEDO = snowy_color(dye.rgb * (1.0 - surface.x * wet_darkening), surface.y);
	ROUGHNESS = mix(mix(roughness, min(roughness, roughness_wet), surface.x), 0.89, surface.y);
	METALLIC = metallic;
	damp_fabric(surface, ALBEDO, ROUGHNESS, SPECULAR);
}
