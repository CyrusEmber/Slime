// Reconstruct view-space position from depth texture sample.
// d: raw depth value from hint_depth_texture (do NOT remap).
vec3 position_from_depth(vec2 uv, float d, mat4 inv_proj) {
	vec4 view = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return view.xyz / view.w;
}
