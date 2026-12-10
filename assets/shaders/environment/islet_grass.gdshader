shader_type spatial;
render_mode cull_disabled, diffuse_burley;

global uniform float world_wetness;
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
}

void fragment() {
	float scale = mix(albedo_scale_dry, albedo_scale_wet, world_wetness);
	vec3 albedo = COLOR.rgb * scale * mix(1.0, 0.85, instance_darkening);
	ALBEDO = albedo;
	// Sun behind a blade lights it through; this is the strongest stylised cue on the meadow.
	BACKLIGHT = albedo * 0.30 + rim_lift.rgb * 0.14 * height_t;
	ROUGHNESS = mix(roughness_dry, roughness_wet, world_wetness);
	SPECULAR = 0.10;
}
