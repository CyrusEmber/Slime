shader_type spatial;
render_mode ambient_light_disabled, specular_disabled, fog_disabled, depth_test_disabled, depth_draw_never;

void vertex() {
	// Other cameras can share the world without seeing the receiver.
	if ((CAMERA_VISIBLE_LAYERS & 1048575u) != 5u) {
		POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	ALBEDO = vec3(1.0);
	ALPHA = 1.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT = vec3(ATTENUATION);
	}
}
