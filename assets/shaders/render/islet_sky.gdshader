shader_type sky;
render_mode use_half_res_pass;

#include "res://assets/shaders/noise_2d.gdshaderinc"
#include "res://assets/shaders/render/cloud_field.gdshaderinc"

uniform vec2 cloud_phase = vec2(0.0);
uniform float daylight = 0.0;
uniform vec3 eclipse_gain = vec3(1.0);
uniform float dawn = 0.0;
uniform vec3 sun_transmission = vec3(1.0);
uniform float night = 0.0;
uniform float pulse = 0.0;
uniform vec3 strike_direction = vec3(0.0, 1.0, 0.0);
uniform float overcast : hint_range(0.0, 1.0) = 0.0;
uniform vec4 horizon : source_color = vec4(0.99, 0.72, 0.57, 1);
uniform vec4 upper_sky : source_color = vec4(0.44, 0.60, 0.77, 1);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.35;
uniform vec4 cloud_bottom : source_color = vec4(1.0, 0.788, 0.627, 1);
uniform vec4 cloud_top : source_color = vec4(0.557, 0.651, 0.784, 1);
uniform vec4 cloud_rim : source_color = vec4(1.0, 0.902, 0.784, 1);

// Integrate a slab of rising cumulus. The projected bank sets the footprint,
// while erosion and the vertical envelope shape the interior.
vec4 cloud_volume(vec3 eye, vec3 ray, vec3 sun) {
	if (ray.y <= 0.035 || eye.y >= CLOUD_BASE + CLOUD_DEPTH) { return vec4(0.0); }
	// Compress the distant slab into its optical midpoint near the horizon.
	// Otherwise the interval between adjacent samples exceeds the cloud width.
	float low = max(CLOUD_BASE, eye.y);
	float span = CLOUD_BASE + CLOUD_DEPTH - low;
	float thickness = ray.y * 0.70;
	float step_m = span / (12.0 * ray.y);
	vec2 footprint = (eye.xz + ray.xz * ((low + span * 0.45 - eye.y) / ray.y)) * CLOUD_SCALE - cloud_phase;
	// Project small features once per column. Resampling them at every depth
	// makes thin edges appear as evenly spaced bands along grazing rays.
	vec2 curl;
	float erosion = cloud_erosion(footprint, curl);
	float through = 1.0;
	vec3 scattered = vec3(0.0);
	float forward = pow(max(dot(ray, sun), 0.0), 6.0);
	vec3 cool = mix(cloud_top.rgb * 0.54, vec3(0.32, 0.43, 0.65), daylight);
	vec3 warm = mix(cloud_bottom.rgb, vec3(1.0, 0.97, 0.91), daylight);
	for (int i = 0; i < 12; i++) {
		float y = low + span * ((float(i) + 0.5) / 12.0);
		float z = (y - CLOUD_BASE) / CLOUD_DEPTH;
		float path = (mix(low + span * 0.45, y, thickness) - eye.y) / ray.y;
		vec2 p = (eye.xz + ray.xz * path) * CLOUD_SCALE - cloud_phase;
		float density = cloud_bank(p + curl * 0.14, cloud_coverage) + erosion;
		density -= 0.65 * (z - 0.4) * (z - 0.4);
		if (density <= 0.0) { continue; }
		float opacity = 1.0 - exp(-density * step_m * 1.65);
		float obstacle = cloud_bank(p + sun.xz * 0.16, cloud_coverage);
		float light = exp(-max(0.0, obstacle + density * 0.35) * (1.0 - z) * 16.0);
		vec3 lit = mix(cool, warm * 1.30, light * (0.48 + 0.52 * z));
		lit += cloud_rim.rgb * light * (0.23 + forward * 0.86) * (1.0 - opacity);
		scattered += through * opacity * lit;
		through *= 1.0 - opacity;
		if (through < 0.015) { break; }
	}
	return vec4(scattered, 1.0 - through) * smoothstep(0.055, 0.24, ray.y);
}

// Single scattering through a finite optical column. Integrate the view
// attenuation analytically, keeping the solar path common to land and water.
vec3 atmosphere(vec3 ray, vec3 sun, float h) {
	float mu = clamp(dot(ray, sun), -1.0, 1.0);
	vec3 molecular = vec3(0.043, 0.098, 0.208);
	float aerosol = 0.012 + overcast * 0.016;
	vec3 extinction = molecular + aerosol;
	vec3 scatter = 1.0 - exp(-extinction * inversesqrt(h*h + 0.0025));
	float rayleigh = 0.75 * (1.0 + mu*mu);
	const float g = 0.72;
	float mie = (1.0 - g*g) / pow(1.0 + g*g - 2.0*g*mu, 1.5);
	vec3 phase = (molecular * rayleigh + aerosol * mie) / extinction;
	vec3 low_sun = mix(vec3(1.0, 0.59, 0.32), vec3(1.0), daylight);
	return scatter * (0.14 + phase * sun_transmission * low_sun * 1.12);
}

#ifdef WATER_SKY
uniform mat3 sky_axes;
#endif

void sky() {
	vec3 sight = EYEDIR;
#ifdef WATER_SKY
	vec2 p = (SCREEN_UV - 0.5) * vec2(2.0, -2.0);
	float r = length(p);
	if (r > 0.50) {
		float angle_out = mix(atan(0.5 * sqrt(3.0)), PI, min(1.0, 2.0 * r - 1.0));
		sight = sky_axes * vec3(p * (sin(angle_out) / r), -cos(angle_out));
	}
#endif
	float h = max(sight.y, 0.0);
	vec3 base = mix(horizon.rgb, upper_sky.rgb, smoothstep(0.0, 0.68, h));
	base = mix(base, mix(vec3(0.94, 0.64, 0.49), vec3(0.14, 0.35, 0.64),
			smoothstep(0.0, 0.56, h)), dawn);
	vec3 sun = LIGHT0_ENABLED ? LIGHT0_DIRECTION : vec3(0.0, 1.0, 0.0);
	if (AT_HALF_RES_PASS) {
		vec4 volume = cloud_volume(POSITION, sight, sun);
		COLOR = volume.rgb;
		ALPHA = volume.a;
	} else {
		float cover = clamp(HALF_RES_COLOR.a, 0.0, 1.0);
		vec3 lit = HALF_RES_COLOR.rgb / max(cover, 0.001);
		base = mix(base, mix(vec3(0.72, 0.86, 1.0), vec3(0.13, 0.39, 0.78),
				smoothstep(0.0, 0.72, h)), daylight);
		vec3 sky_color = mix(base, lit, cover);
		float gray = dot(sky_color, vec3(0.2126, 0.7152, 0.0722));
		// Use the same clear-sky radiance for the background, reflections and sky fill.
		vec3 clear_sky = 0.49 * max(vec3(0.0), mix(vec3(gray), sky_color, 1.95));
		// Retain the pale horizon where the view runs along the water.
		clear_sky = mix(0.67 * sky_color, clear_sky, smoothstep(0.0, 0.11, h));
		if (LIGHT0_ENABLED) {
			vec3 air = atmosphere(sight, LIGHT0_DIRECTION, h);
			clear_sky = mix(clear_sky, air, (0.24 + daylight * 0.20) * (1.0 - cover));
		}
		// Keep the low sun warm as the longer path filters blue light.
		float golden = (1.0 - daylight) * (1.0 - dawn) * (1.0 - night);
		clear_sky *= mix(vec3(1.0), vec3(0.90, 0.75, 0.68), golden);
		COLOR = mix(clear_sky, mix(sky_color, vec3(gray * 0.88), 0.65), overcast);
		float source = pow(max(0.0, dot(sight, strike_direction)), 8.0);
		COLOR *= mix(vec3(1.0), vec3(0.49, 0.56, 0.66), overcast);
		// Keep a little scattered light along the horizon under the darkened sky.
		float eclipse = 1.0 - eclipse_gain.b;
		COLOR = mix(COLOR, vec3(dot(COLOR, vec3(0.2126, 0.7152, 0.0722))), 0.55 * eclipse);
		COLOR *= mix(sqrt(eclipse_gain), eclipse_gain, smoothstep(0.0, 0.34, h));
		// Forward scattering peaks at the thin edges of the backlit cloud column.
		float angle = length(sight - sun);
		float scatter = exp(-angle * 4.3) * smoothstep(-0.12, 0.10, sun.y);
		float lining = 4.0 * cover * (1.0 - cover);
		COLOR += cloud_rim.rgb * scatter * (0.15 + 0.88 * lining) * (1.0 - 0.65 * overcast);
		vec3 dusk = mix(vec3(0.052, 0.089, 0.17), vec3(0.005, 0.011, 0.035), smoothstep(0.0, 0.58, h));
		dusk = mix(dusk, vec3(0.046, 0.071, 0.13) * (0.4 + lit.r), cover);
		COLOR = mix(COLOR, dusk * (1.0 - 0.55 * overcast), night);
		float visibility = (1.0 - cover) * (1.0 - overcast) * smoothstep(0.0, 0.08, h);
		if (night > 0.0 && h > 0.0) {
			// Stereographic projection keeps the star field fixed as the camera turns.
			vec2 point = sight.xz * 215.0 / (1.0 + h);
			float seed = hash_2d(floor(point), DETAIL_HASH_SCALE);
			vec2 center = 0.25 + 0.5 * fract(seed * vec2(153.7, 359.3));
			float star = 1.0 - smoothstep(0.0, 0.22, length(fract(point) - center));
			COLOR += vec3(0.68, 0.82, 1.0) * star * smoothstep(0.97, 1.0, seed) * night * visibility;
		}
		COLOR += vec3(0.41, 0.60, 1.0) * pulse * (0.036 + source * (0.065 + 0.32 * cover));
	}
}
