shader_type spatial;

global uniform float world_wetness;
uniform float roughness_dry = 1.0;
uniform float roughness_wet = 1.0;
uniform float albedo_scale_dry = 1.0;
uniform float albedo_scale_wet = 1.0;

void fragment() {
	ALBEDO = COLOR.rgb * mix(albedo_scale_dry, albedo_scale_wet, world_wetness);
	ROUGHNESS = mix(roughness_dry, roughness_wet, world_wetness);
}
