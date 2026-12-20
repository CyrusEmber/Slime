shader_type sky;

#include "res://assets/shaders/noise_2d.gdshaderinc"

uniform vec2 cloud_phase = vec2(0.0);
uniform float daylight = 0.0;
uniform float night = 0.0;
uniform float celestial_energy = 1.0;
uniform float pulse = 0.0;
uniform vec3 strike_direction = vec3(0.0, 1.0, 0.0);
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform vec4 horizon : source_color = vec4(0.99, 0.72, 0.57, 1);
uniform vec4 upper_sky : source_color = vec4(0.44, 0.60, 0.77, 1);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.35;
uniform vec4 cloud_bottom : source_color = vec4(1.0, 0.788, 0.627, 1);
uniform vec4 cloud_top : source_color = vec4(0.557, 0.651, 0.784, 1);
uniform vec4 cloud_rim : source_color = vec4(1.0, 0.902, 0.784, 1);

float cloud(vec2 p) {
	float sum = 0.0;
	float weight = 0.52;
	for (int i=0; i<5; i++) {
		sum += value_noise(p, ISLET_HASH_SCALE) * weight;
		p = mat2(vec2(1.65,1.17), vec2(-1.17,1.65))*p + vec2(8.3, 4.2);
		weight *= 0.5;
	}
	return sum;
}

void sky() {
	float h = max(EYEDIR.y, 0.0);
	vec3 base = mix(horizon.rgb, upper_sky.rgb, smoothstep(0.0, 0.68, h));
	vec2 p = EYEDIR.xz / (0.23 + h) * vec2(2.4, 3.4);
	p -= cloud_phase * vec2(1.0, 3.4 / 2.4);
	float bank = cloud(p + vec2(0.0, 1.8));
	float wisps = cloud(p*1.75 - vec2(0.0, 1.2));
	float density = bank * 0.80 + wisps * 0.20;
	float threshold = mix(1.0, 0.0, cloud_coverage);
	// Map the central coverage range to the narrower distribution of five-octave noise.
	threshold = mix(threshold, 0.5 + (0.5 - cloud_coverage) * 0.34,
		smoothstep(0.0, 0.25, min(cloud_coverage, 1.0 - cloud_coverage)));
	float cover = smoothstep(threshold - 0.009, threshold + 0.009, density) * smoothstep(0.0, 0.11, h);
	vec3 lit = cloud_top.rgb;
	if (LIGHT0_ENABLED && cover > 0.0) {
		vec2 toward_sun = LIGHT0_DIRECTION.xz * vec2(2.4, 3.4);
		float facing = density - (0.80 * cloud(p + vec2(0.0, 1.8) + toward_sun * 0.055)
			+ 0.20 * cloud(p * 1.75 - vec2(0.0, 1.2) + toward_sun * 0.096));
		float sunward = smoothstep(0.10, 0.95, dot(EYEDIR, LIGHT0_DIRECTION));
		float warm_face = smoothstep(0.011, 0.042, facing);
		lit = mix(cloud_top.rgb, cloud_bottom.rgb, 0.16 + 0.84 * warm_face);
		float rim = 1.0 - smoothstep(threshold + 0.004, threshold + 0.033, density);
		lit = mix(lit, cloud_rim.rgb, rim * sunward * warm_face);
	}
	base = mix(base, mix(vec3(0.72, 0.86, 1.0), vec3(0.13, 0.39, 0.78),
			smoothstep(0.0, 0.72, h)), daylight);
	lit = mix(lit, vec3(dot(lit, vec3(0.3, 0.5, 0.2))) * vec3(0.94, 0.99, 1.05), daylight);
	vec3 sky_color = mix(base, lit, cover);
	float gray = dot(sky_color, vec3(0.2126, 0.7152, 0.0722));
	// Use the same clear-sky radiance for the background, reflections and sky fill.
	vec3 clear_sky = 0.49 * max(vec3(0.0), mix(vec3(gray), sky_color, 1.95));
	// Retain the pale horizon where the view runs along the water.
	clear_sky = mix(0.67 * sky_color, clear_sky, smoothstep(0.0, 0.11, h));
	COLOR = mix(clear_sky, mix(sky_color, vec3(gray * 0.88), 0.65), overcast);
	float source = pow(max(0.0, dot(EYEDIR, strike_direction)), 8.0);
	COLOR *= mix(vec3(1.0), vec3(0.49, 0.56, 0.66), overcast);
	vec3 dusk = mix(vec3(0.052, 0.089, 0.17), vec3(0.005, 0.011, 0.035), smoothstep(0.0, 0.58, h));
	dusk = mix(dusk, vec3(0.046, 0.071, 0.13) * (0.4 + lit.r), cover);
	COLOR = mix(COLOR, dusk * (1.0 - 0.55 * overcast), night);
	float visibility = (1.0 - cover) * (1.0 - overcast) * smoothstep(0.0, 0.08, h);
	if (night > 0.0 && h > 0.0) {
		// Stereographic projection keeps the star field fixed as the camera turns.
		vec2 point = EYEDIR.xz * 215.0 / (1.0 + h);
		float seed = hash_2d(floor(point), DETAIL_HASH_SCALE);
		vec2 center = 0.25 + 0.5 * fract(seed * vec2(153.7, 359.3));
		float star = 1.0 - smoothstep(0.0, 0.22, length(fract(point) - center));
		COLOR += vec3(0.68, 0.82, 1.0) * star * smoothstep(0.97, 1.0, seed) * night * visibility;
	}
	if (LIGHT0_ENABLED) {
		float angle = length(EYEDIR - LIGHT0_DIRECTION);
		float disk = 1.0 - smoothstep(0.013, 0.016, angle);
		vec3 tint = mix(vec3(1.0, 0.76, 0.45), vec3(0.69, 0.82, 1.0), night);
		COLOR += tint * visibility * celestial_energy * (night * disk * 5.0 + max(daylight, night) * 0.48 * exp(-angle * 19.0));
	}
	COLOR += vec3(0.41, 0.60, 1.0) * pulse * (0.036 + source * (0.065 + 0.32 * cover));
}
