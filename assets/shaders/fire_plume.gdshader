shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, fog_disabled;

#include "res://assets/shaders/fire_field.gdshaderinc"
uniform vec2 lean;
uniform vec3 spread_origin = vec3(0.0);
uniform float spread = 1.0;

// Stable for one lifetime. New loops can start anywhere on the ellipsoid.
vec3 ring_seed(float slot, float generation) {
	vec3 p = fract(vec3(slot, generation, slot + generation) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

void fragment() {
	if (!air_capture(CAMERA_VISIBLE_LAYERS) && submerged_view(SCREEN_UV, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX)) { discard; }
	// Project the silhouette of the simulated bounds and reject foreground occluders.
	vec3 ray = mat3(INV_VIEW_MATRIX) * normalize(VERTEX);
	vec3 origin = (CAMERA_POSITION_WORLD - fire_origin) / fire_extent;
	vec3 slope = ray / fire_extent;
	vec3 axis = normalize(slope);
	float closest = -dot(origin, axis);
	vec3 mid = origin + axis * closest;
	float edge = length(mid);
	if (edge >= 1.52 || closest < 0.0) { discard; }
	float depth = textureLod(opaque_depth, SCREEN_UV, 0.0).r;
	vec4 hit = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float stop = length(hit.xyz / hit.w) * length(slope);
	// Each group of six contributes three tips, two half arcs and one full arch.
	float groups = 2.0 * burn * burn + 3.0 * burn;
	vec3 light = vec3(0.0);
	float opacity = 0.0;
	for (int i = 0; i < 30; i++) {
		float slot = float(i);
		float amount = groups - floor(slot / 6.0);
		if (amount <= 0.0) { break; }
		float clock = fire_time * (0.61 + 0.29 * fract(slot * 0.382)) + slot * 0.618;
		float age = fract(clock);
		float life = smoothstep(0.0, 0.26, age) * (1.0 - smoothstep(0.61, 1.0, age));
		vec3 seed = ring_seed(slot + 1.0, floor(clock));
		float y = seed.x * 2.0 - 1.0;
		float azimuth = seed.y * TAU;
		vec2 xz = vec2(cos(azimuth), sin(azimuth)) * sqrt(max(0.0, 1.0 - y * y));
		vec3 anchor = vec3(xz.x, y, xz.y);
		// Some eruptions shed one side, leaving just a short hooked tip.
		float shape = fract(seed.z * 17.3);
		bool short_tip = i % 2 == 0;
		bool broken = i % 6 != 5;
		float radius = (0.092 + 0.086 * seed.z) * (0.42 + 0.58 * life);
		if (broken) { radius *= short_tip ? 0.64 : 0.82; }
		vec3 center = anchor * (1.0 + radius * 0.24);
		center.xz += lean * radius * 0.24;
		float along = dot(center, axis);
		vec3 delta = mid + axis * along - center;
		if (dot(delta, delta) > radius * radius * 2.56 || closest + along > stop) { continue; }

		// Foreshorten loops on the near surface and hide the far side behind the gel.
		float visible = smoothstep(-0.04, 0.04, max(edge - 1.0, -along));
		// Only draw dry filaments.
		visible *= dry_fraction(fire_origin + (center + delta) * fire_extent);
		// Keep the expression legible when a loop crosses the front of the core.
		visible *= 0.03 + 0.97 * smoothstep(0.60, 1.04, edge);
		visible *= 1.0 - smoothstep(1.18, 1.6, length(delta) / radius);
		vec3 tangent = normalize(cross(axis, anchor) + vec3(0.00001));
		vec3 outward = cross(tangent, axis);
		vec2 uv = vec2(dot(delta, tangent), dot(delta, outward)) / radius;
		float height = uv.y / (1.0 - 0.48 * abs(dot(anchor, axis))) + 0.24;
		visible *= smoothstep(-0.14, 0.10, height);
		float n = fire_flow(anchor + delta * 3.6);
		float skew = (seed.y - 0.5) * 0.88 - dot(vec3(lean.x, 0.0, lean.y), tangent);
		uv.x += height * (skew + n * 0.48);
		uv.y = (height - 0.21) * 0.94;
		if (broken) {
			float side = fract(shape * 2.0) < 0.5 ? -uv.x : uv.x;
			visible *= smoothstep(-0.28, 0.56, side + n);
			if (short_tip) { visible *= 1.0 - smoothstep(0.52, 1.0, height); }
		}
		// Two drifting filaments share a foot and separate toward the crown.
		float band = length(uv) - 0.87 + n * 0.53;
		float strand = exp(-abs(band) * 13.0);
		strand += 0.45 * exp(-abs(band + height * (0.15 + n)) * 19.0);
		float cooling = smoothstep(0.0, 1.38, height + n);
		vec3 color = mix(vec3(3.6, 2.15, 0.28), vec3(1.62, 0.19, 0.005), cooling);
		float alpha = 0.61 * strand * life * visible * min(1.0, amount);
		light += (1.0 - opacity) * alpha * color;
		opacity += (1.0 - opacity) * alpha;
	}
	// Hot air rises and bends rays most near the shell. The mask fades below water.
	float plume = smoothstep(-0.65, 0.9, mid.y);
	float gap = edge - 1.0;
	// A thin fringe of short flames follows the skin between larger prominences.
	if (edge > 0.78 && edge < 1.38 && closest < stop && burn > 0.01) {
		vec3 root = normalize(mid);
		vec3 flow = root * 3.3 - vec3(0.0, fire_time * 0.32, 0.0);
		float tuft = fire_flow(flow + vec3(0.0, gap * 2.2, 0.0));
		float fine = fire_flow(flow * 2.4 + gap * 1.8);
		float reach = (0.045 + 0.14 * smoothstep(-0.12, 0.29, tuft + fine * 0.44)) * burn;
		reach *= 0.40 + 0.67 * plume;
		float dist = max(gap, 0.0);
		float mask = 1.0 - smoothstep(reach * 0.12, reach, dist);
		float fringe = mask * burn * dry_fraction(fire_origin + mid * fire_extent);
		vec3 flame = fire_radiance(clamp(0.76 + 0.42 * fine - 2.8 * dist, 0.28, 0.91));
		light += (1.0 - opacity) * fringe * flame;
		opacity += (1.0 - opacity) * fringe;
	}
	if (!air_capture(CAMERA_VISIBLE_LAYERS) && gap > 0.0 && gap < 0.50 && closest < stop) {
		vec3 point = fire_origin + mid * fire_extent;
		float wave = fire_flow(mid * 1.42);
		float haze = smoothstep(0.0, 0.045, gap) * (1.0 - smoothstep(0.06, 0.23 + 0.24 * plume, gap));
		float distortion = haze * dry_fraction(point) * burn * (0.34 + 0.48 * plume);
		vec2 shift = vec2(wave, fire_flow(mid * 1.7 + 0.43) * 0.56) * (0.056 * burn);
		shift *= vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]) * 1.65 * fire_extent.y / max(0.01, distance(CAMERA_POSITION_WORLD, point));
		vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(point, 1.0);
		vec2 uv = fire_uv(SCREEN_UV, shift, clip.z / clip.w);
		distortion *= background_visibility(uv, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
		vec3 behind = textureLod(fire_screen, uv, 0.0).rgb;
		light += (1.0 - opacity) * distortion * behind;
		opacity += (1.0 - opacity) * distortion;
	}
	ALBEDO = light / max(opacity, 0.0001);
	ALPHA = opacity * smoothstep(0.0, 0.08, burn);
}
