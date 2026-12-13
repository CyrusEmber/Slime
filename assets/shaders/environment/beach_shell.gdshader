shader_type spatial;
render_mode cull_disabled;

global uniform float world_wetness;

void fragment() {
	ALBEDO = COLOR.rgb * (1.0 - 0.16 * world_wetness);
	ROUGHNESS = mix(0.50, 0.22, world_wetness);
}
