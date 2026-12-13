shader_type spatial;
render_mode cull_disabled;

global uniform float world_wetness;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

varying float world_height;

void vertex() {
	world_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (below_mirror_plane(CAMERA_VISIBLE_LAYERS, world_height)) {
		discard;
	}
	vec3 fibre = texture(grain, UV).rgb;
	float tone = mix(1.0, fibre.b * 1.53, COLOR.a);
	ALBEDO = COLOR.rgb * tone * (1.0 - 0.26 * world_wetness);
	ROUGHNESS = mix(0.95, 0.62, world_wetness);
	AO = min(1.0, tone);
	NORMAL_MAP = vec3(fibre.rg, 1.0);
	NORMAL_MAP_DEPTH = COLOR.a * 0.88;
}
