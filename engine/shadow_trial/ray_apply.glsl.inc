#if !defined(MODE_RENDER_SDF) && !defined(USE_MULTIVIEW)
if (i == 0u && sun_rays.data.length() >= 437) {
	vec3 receiver = vec4(vertex, 1.0) * scene_data_block.data.inv_view_matrix;
	vec3 point = receiver - sun_rays.data[0].xyz;
	int method = int(scene_data_block.data.directional_penumbra_shadow_kernel[0].z);
	if (dot(point,point) < 0.6*0.6) {
		ivec2 local_px = ivec2(gl_FragCoord.xy) - ivec2(652,327);
		bool glint = all(greaterThanEqual(local_px,ivec2(0))) && all(lessThan(local_px,ivec2(12))) && point.x > 0.3;
		if (method == 4 || method == 5) {
			shadow = solar_visibility(point, method == 5 ? 16 : (glint ? 4096 : 128));
		}
		if (glint && !gl_HelperInvocation && (method == 0 || method == 1 || method == 4)) {
			int slot = method == 4 ? 2 : method;
			sun_rays.data[2+slot*144+local_px.y*12+local_px.x] = vec4(point,shadow);
		}
	}
}
#endif
