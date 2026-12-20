shader_type spatial;
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

varying float world_y;

void vertex() {
	world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (CAMERA_VISIBLE_LAYERS != 2u || outside_shore_mirror(CAMERA_VISIBLE_LAYERS, world_y)) {
		discard;
	}
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
}
