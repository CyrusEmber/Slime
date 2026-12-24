#if !defined(MODE_RENDER_SDF) && !defined(USE_MULTIVIEW)
if (i == 0u && !gl_HelperInvocation && motion_samples.values.length() == 1024*640) {
	ivec2 xy = ivec2(gl_FragCoord.xy)-ivec2(128,40);
	if (all(greaterThanEqual(xy,ivec2(0))) && all(lessThan(xy,ivec2(1024,640)))) {
		uint depth_bits = (~packHalf2x16(vec2(0.0, min(depth_z,65504.0))) & 0x7fff0000u) << 1u;
		uint gel_bit = ((instances.data[instance_index].layer_mask & (1u << 18u)) != 0u) ? 65536u : 0u;
		uint raw_s = uint(round(clamp(motion_current,0.0,1.0)*255.0));
		uint final_s = uint(round(clamp(shadow,0.0,1.0)*255.0));
		atomicMax(motion_samples.values[xy.y*1024+xy.x], depth_bits | gel_bit | (raw_s << 8u) | final_s);
	}
}
#endif
