shader_type sky;

uniform float cloud_phase = 0.0;
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform vec4 horizon : source_color = vec4(0.99, 0.72, 0.57, 1);
uniform vec4 upper_sky : source_color = vec4(0.44, 0.60, 0.77, 1);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.35;
uniform vec4 cloud_bottom : source_color = vec4(1.0, 0.788, 0.627, 1);
uniform vec4 cloud_top : source_color = vec4(0.557, 0.651, 0.784, 1);
uniform vec4 cloud_rim : source_color = vec4(1.0, 0.902, 0.784, 1);

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float field(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i), hash21(i+vec2(1,0)), u.x),
		mix(hash21(i+vec2(0,1)), hash21(i+vec2(1,1)), u.x), u.y);
}

float cloud(vec2 p) {
	float sum = 0.0;
	float weight = 0.52;
	for (int i=0; i<5; i++) {
		sum += field(p) * weight;
		p = mat2(vec2(1.65,1.17), vec2(-1.17,1.65))*p + vec2(8.3, 4.2);
		weight *= 0.5;
	}
	return sum;
}

void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 base = mix(horizon.rgb, upper_sky.rgb, smoothstep(0.0, 0.68, h));
	vec2 p = EYEDIR.xz / (0.23 + h) * vec2(2.4, 3.4);
	float bank = cloud(p + vec2(cloud_phase, 1.8));
	float wisps = cloud(p*1.75 - vec2(cloud_phase*0.45, 1.2));
	float density = bank * 0.80 + wisps * 0.20;
	float threshold = mix(1.0, 0.0, cloud_coverage);
	// Map the central coverage range to the narrower distribution of five-octave noise.
	threshold = mix(threshold, 0.5 + (0.5 - cloud_coverage) * 0.34,
		smoothstep(0.0, 0.25, min(cloud_coverage, 1.0 - cloud_coverage)));
	float cover = smoothstep(threshold - 0.009, threshold + 0.009, density) * smoothstep(0.0, 0.11, h);
	vec3 lit = cloud_top.rgb;
	if (LIGHT0_ENABLED) {
		vec2 toward_sun = LIGHT0_DIRECTION.xz * vec2(2.4, 3.4);
		float facing = density - (0.80 * cloud(p + vec2(cloud_phase, 1.8) + toward_sun * 0.055)
			+ 0.20 * cloud(p * 1.75 - vec2(cloud_phase * 0.45, 1.2) + toward_sun * 0.096));
		float sunward = smoothstep(0.10, 0.95, dot(EYEDIR, LIGHT0_DIRECTION));
		float warm_face = smoothstep(0.011, 0.042, facing);
		lit = mix(cloud_top.rgb, cloud_bottom.rgb, 0.16 + 0.84 * warm_face);
		float rim = 1.0 - smoothstep(threshold + 0.004, threshold + 0.033, density);
		lit = mix(lit, cloud_rim.rgb, rim * sunward * warm_face);
	}
	vec3 sky_color = mix(base, lit, cover);
	float gray = dot(sky_color, vec3(0.2126, 0.7152, 0.0722));
	COLOR = mix(sky_color, vec3(gray * 0.88), overcast * 0.65);
}
