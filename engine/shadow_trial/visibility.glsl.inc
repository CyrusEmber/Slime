// Within the directional PCSS path, before the material lighting response.
#if !defined(MODE_RENDER_SDF) && !defined(USE_MULTIVIEW)
if (i == 0u && scene_data_block.data.directional_penumbra_shadow_kernel[0].z >= 2.0) {
	ivec2 size_px = ivec2(round(1.0 / scene_data_block.data.screen_pixel_size));
	ivec2 pixel = ivec2(gl_FragCoord.xy);
	if (sun_next.values.length() == size_px.x * size_px.y && sun_next.values.length() > 64) {
		// Edge-aware spatial estimate from the adjacent fragments of this quad.
		vec2 flip = vec2(1.0) - 2.0 * mod(floor(gl_FragCoord.xy), vec2(2.0));
		vec2 ds = flip * vec2(dFdxFine(shadow), dFdyFine(shadow));
		vec2 dz = abs(vec2(dFdxFine(depth_z), dFdyFine(depth_z))) / max(depth_z, 0.001);
		vec2 dn = vec2(length(dFdxFine(geo_normal)), length(dFdyFine(geo_normal)));
		vec2 w = (1.0 - smoothstep(vec2(0.22),vec2(0.65),abs(ds))) *
				(1.0 - smoothstep(vec2(0.005),vec2(0.035),dz)) *
				(1.0 - smoothstep(vec2(0.12),vec2(0.4),dn));
		shadow += dot(w, ds) / (1.0 + w.x + w.y);
#ifdef TRIAL_HISTORY_CHECK
		float current_s = shadow;
		bool protect_umbra = int(scene_data_block.data.directional_penumbra_shadow_kernel[0].z) % 10 == 2;
#endif

		// Reproject this receiver, including forward transparent surfaces.
		vec3 world = vec4(vertex, 1.0) * scene_data_block.data.inv_view_matrix;
		vec3 old_view = vec4(world, 1.0) * scene_data_block.prev_data.view_matrix;
#undef projection_matrix
		vec4 clip = scene_data_block.prev_data.projection_matrix * vec4(old_view, 1.0);
#define projection_matrix scene_data.projection_matrix
		vec2 old_pixel = (clip.xy / max(clip.w, 0.0001) * 0.5 + 0.5) * vec2(size_px);
		vec3 n = normalize(vec4(geo_normal, 0.0) * scene_data_block.data.inv_view_matrix);
		ivec3 bins = ivec3(round((n * 0.5 + 0.5) * vec3(7.0,7.0,3.0)));
		uint normal_code = uint(bins.x | (bins.y << 3) | (bins.z << 6));
		if (clip.w > 0.0 && all(greaterThanEqual(old_pixel,vec2(0.0))) && all(lessThan(old_pixel,vec2(size_px)))) {
			ivec2 prev_px = ivec2(old_pixel);
			uint packed_old = sun_prior.values[prev_px.y * size_px.x + prev_px.x];
			if (packed_old != 0u) {
				float old_z = unpackHalf2x16((~packed_old) >> 16u).x;
				uint code = (packed_old >> 8u) & 255u;
				vec3 old_n = vec3(code & 7u, (code >> 3u) & 7u, code >> 6u) / vec3(7.0,7.0,3.0) * 2.0 - 1.0;
				float old_s = float(packed_old & 255u) / 255.0;
				float trust = 1.0 - smoothstep(0.002,0.015,abs(old_z + old_view.z) / max(depth_z,0.001));
				trust *= smoothstep(0.75,0.94,dot(n,normalize(old_n)));
				trust *= 1.0 - smoothstep(0.12,0.38,abs(old_s - shadow));
#ifdef TRIAL_HISTORY_CHECK
				// The three current receivers agree on complete occlusion.
				if (protect_umbra && current_s <= 0.0 && all(lessThanEqual(abs(ds),vec2(0.00001)))) {
					trust = 0.0;
				}
#endif
				float limit = 0.07 + 0.35 * max(abs(ds.x),abs(ds.y));
				shadow = mix(shadow, clamp(old_s,shadow-limit,shadow+limit), 0.86 * trust);
			}
		}
		// Reversed half depth in high bits makes nearest writes win overdraw.
		uint zcode = ~packHalf2x16(vec2(0.0, min(depth_z,65504.0))) & 0xffff0000u;
		float encoded_s = clamp(shadow,0.0,1.0)*255.0;
		uint stored_s = uint(round(encoded_s));
#ifdef TRIAL_HISTORY_CHECK
		// Rounding 0.86 * 3 to 3 can retain a false sun highlight indefinitely.
		// Quantize toward the instantaneous 8-bit target to allow convergence.
		if (protect_umbra) {
			float target_s = round(clamp(current_s,0.0,1.0)*255.0);
			stored_s = uint(encoded_s > target_s ? floor(encoded_s) : ceil(encoded_s));
		}
#endif
		uint value = zcode | (normal_code << 8u) | stored_s;
		if (!gl_HelperInvocation && all(lessThan(pixel,size_px))) {
			atomicMax(sun_next.values[pixel.y * size_px.x + pixel.x], value);
		}
	}
}
#endif
