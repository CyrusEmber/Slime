// Same world-space sources on both sides of slab joints and terrain seams.
// The two arrays match SurfaceImpacts.CAPACITY. Empty slots have zero impulse.
uniform bool puddle_active = false;
uniform vec4 puddle_sources[16];
uniform vec4 puddle_motion[16];

vec3 puddle_response(vec3 p, float pixel) {
	vec2 bend = vec2(0.0);
	float crest = 0.0;
	for (int i = 0; i < 16; i++) {
		vec4 motion = puddle_motion[i];
		if (motion.w <= 0.0) { continue; }
		vec4 source = puddle_sources[i];
		vec2 offset = p.xz - source.xz;
		float t = source.w;
		float size = motion.z;
		float reach = (size * 0.72 + t * 1.44 + 0.45) * 1.76 + 0.23;
		if (abs(p.y - source.y) > 0.22 || dot(offset, offset) > reach * reach) { continue; }

		// Faster strokes push the crest ahead, leaving a narrow tail behind.
		float speed = length(motion.xy);
		vec2 axis = motion.xy / max(speed, 0.001);
		float drive = smoothstep(0.3, 5.0, speed);
		offset -= axis * drive * min(0.23, t * 1.5);
		float along = dot(offset, axis);
		offset -= axis * along * drive * 0.43;
		float r = length(offset);
		float front = size * 0.72 + (0.85 + motion.w * 0.55) * t;
		float width = 0.026 + 0.039 * size + 0.022 * t + 1.4 * pixel;
		float u = (r - front) / width;
		if (u < -5.0 || u > 3.0) { continue; }
		float fade = (1.0 - smoothstep(0.055, 0.82, t)) * (1.0 - smoothstep(0.09, 0.22, abs(p.y - source.y)));
		float strength = fade * motion.w;
		float peak = exp(-u * u);
		float v = u + 2.35;
		float tail = exp(-v * v) * smoothstep(0.025, 0.15, t);
		bend += offset / max(r, 0.001) * (u * peak + 0.52 * v * tail) * strength;
		crest = max(crest, strength * (peak + 0.39 * tail));
	}
	return vec3(bend, crest);
}
