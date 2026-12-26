global uniform vec4 grass_contact;
global uniform vec4 grass_trail_1;
global uniform vec4 grass_trail_2;
global uniform vec4 grass_trail_3;
uniform sampler2D grass_feet : filter_nearest, repeat_disable, hint_default_black;
uniform vec3 grass_feet_area = vec3(0.0);

// Only the length above the underside can bend. Preserve the original
// planted response and fade contacts on a different level below the root.
float grass_overlap(float height, float clearance) {
	return clamp(1.0 - clearance / max(height, 0.001), 0.0, 1.0)
			* (1.0 - smoothstep(0.09, 0.45, -clearance));
}

// Each sample carries the bottom of the body in world space and its radius.
// Combine pressures without stacking them when the player stands still.
vec3 grass_push(vec3 root, vec4 sample_body, float weight, float height) {
	if (sample_body.w <= 0.0) { return vec3(0.0); }
	vec3 gap = root - sample_body.xyz;
	float reach = max(sample_body.w, 0.70 * (sample_body.w + 0.49));
	float dist = length(gap.xz);
	float pressure = weight * (1.0 - smoothstep(sample_body.w * 0.80, reach, dist));
	pressure *= grass_overlap(height, -gap.y);
	return vec3(gap.xz * (pressure / max(dist, 0.08)), pressure);
}

vec3 slime_pressure(vec3 root, float height) {
	vec3 now = grass_push(root, grass_contact, 1.0, height);
	vec3 a = grass_push(root, grass_trail_1, 0.86, height);
	vec3 b = grass_push(root, grass_trail_2, 0.53, height);
	vec3 c = grass_push(root, grass_trail_3, 0.20, height);
	float pressure = max(max(now.z, a.z), max(b.z, c.z));
	vec2 away = now.xy + a.xy + b.xy + c.xy;
	away /= max(length(away), 0.12);
	return vec3(away, pressure);
}

vec3 bend_grass(vec3 root, vec3 blade) {
	if (blade.y <= 0.0) { return blade; }
	vec3 push = vec3(0.0);
	if (grass_contact.w > 0.0 &&
			all(lessThan(abs(root.xz - grass_contact.xz), vec2(grass_contact.w + 3.0)))) {
		push = slime_pressure(root, blade.y);
	}
	vec2 local = root.xz - grass_feet_area.xy;
	vec2 uv = local * grass_feet_area.z;
	if (grass_feet_area.z > 0.0 && all(lessThan(abs(uv - 0.5), vec2(0.5)))) {
		for (int layer = 0; layer < 2; layer++) {
			vec2 at = vec2(uv.x, (uv.y + float(layer)) * 0.5);
			vec4 foot = textureLod(grass_feet, at, 0.0);
			if (foot.w <= 0.0) { continue; }
			vec2 delta = local - foot.xz;
			float dist = length(delta);
			float amount = 1.0 - smoothstep(0.25 * foot.w, foot.w, dist);
			amount *= grass_overlap(blade.y, foot.y - root.y);
			if (amount > push.z) {
				push = vec3(delta / max(dist, 0.025), amount);
			}
		}
	}
	float pressure = push.z;
	vec2 away = push.xy;
	blade.xz = mix(blade.xz, away * blade.y, pressure);
	blade.y *= 1.0 - 0.60 * pressure;
	return blade;
}
