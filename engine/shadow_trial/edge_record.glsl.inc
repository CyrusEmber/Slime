#if !defined(MODE_RENDER_SDF) && !defined(USE_MULTIVIEW)
int edge_mode = int(scene_data_block.data.directional_penumbra_shadow_kernel[0].z);
if (i == 0u && edge_mode >= 10 && edge_mode < 14 && !gl_HelperInvocation &&
		sun_rays.data.length() == 1+4*192*192) {
	ivec2 loc = ivec2(gl_FragCoord.xy) - ivec2(544,264);
	vec3 receiver = vec4(vertex, 1.0) * scene_data_block.data.inv_view_matrix;
	vec3 point = receiver - sun_rays.data[0].xyz;
	if (point.x > 0.24 && dot(point,point) < 0.36 && all(greaterThanEqual(loc,ivec2(0))) && all(lessThan(loc,ivec2(192)))) {
		sun_rays.data[1+(edge_mode-10)*192*192+loc.y*192+loc.x] = vec4(point,shadow);
	}
}
#endif
