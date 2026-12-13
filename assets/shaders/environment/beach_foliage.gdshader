shader_type spatial;
render_mode cull_disabled, diffuse_burley;

global uniform float world_wetness;
uniform float roughness_dry = 0.85;
uniform float roughness_wet = 0.54;
uniform float albedo_scale_dry = 1.0;
uniform float albedo_scale_wet = 0.86;

varying flat float instance_scale;

void vertex() {
	instance_scale = mix(1.0, 0.85, clamp(INSTANCE_CUSTOM.x, 0.0, 1.0));
}

void fragment() {
	// Blender exports length and width coordinates for each individual leaflet.
	// UV.x below zero marks the rachis or the flower stalk.
	float across = abs(2.0 * UV.y - 1.0);
	float feather = max(fwidth(across), 0.01);
	float midrib = 1.0 - smoothstep(0.0, 0.065 + feather, across);
	float edge = smoothstep(0.83, 1.0 + feather, across);
	float veins = sin(across * 36.0 + UV.x * 4.0) * (1.0 - smoothstep(0.02, 0.12, feather));
	float blade = step(0.0, UV.x);
	float pattern = 0.94 + midrib * 0.37 + edge * 0.24 + veins * 0.045;
	vec3 base = COLOR.rgb * instance_scale * mix(1.35, pattern, blade);
	ALBEDO = base * mix(albedo_scale_dry, albedo_scale_wet, world_wetness);
	BACKLIGHT = base * (0.24 + 0.32 * edge) * blade;
	ROUGHNESS = mix(roughness_dry, roughness_wet, world_wetness);
	SPECULAR = mix(0.14, 0.38, world_wetness);
}
