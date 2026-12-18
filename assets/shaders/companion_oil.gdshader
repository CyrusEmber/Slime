shader_type spatial;
render_mode unshaded, depth_draw_never;
#include "res://assets/shaders/oil_layer.gdshaderinc"

varying vec3 skin;

void vertex() {
	skin = VERTEX;
}

void fragment() {
	vec3 sight = normalize(inverse(mat3(VIEW_MATRIX * MODEL_MATRIX)) * VIEW);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec4 layer = oil_layer(normalize(skin), skin, sight, facing);
	// Keep the projected life core and the two eyes clear.
	vec3 delta = skin + vec3(0.0, 0.12, 0.0);
	float core = length(delta - sight * dot(delta, sight));
	float eyes = length(vec3(abs(skin.x), skin.yz) - vec3(0.34, 0.04, 0.93));
	ALBEDO = layer.rgb;
	ALPHA = layer.a * smoothstep(0.32, 0.43, core) * smoothstep(0.13, 0.21, eyes);
}
