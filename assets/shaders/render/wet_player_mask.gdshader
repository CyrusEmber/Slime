shader_type spatial;
render_mode unshaded, fog_disabled;

uniform bool gel = false;
uniform sampler2D cage_positions : filter_nearest, repeat_disable;

void vertex() {
	if (gel) {
		VERTEX = texelFetch(cage_positions, ivec2(int(CUSTOM0.x), 0), 0).xyz;
	}
}

void fragment() {
	// Separate channels keep the player source and stone destination disjoint.
	// A common marker removes the renderer's HDR scale from the depth.
	ALBEDO = vec3(float(gel), float(!gel), -VERTEX.z / 32.0);
}
