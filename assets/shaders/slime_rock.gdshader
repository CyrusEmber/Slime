shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 stone_color : source_color;
uniform vec4 vein_color : source_color;
uniform vec4 moss_color : source_color;
uniform float roughness : hint_range(0.0, 1.0) = 0.78;
uniform float vein_strength : hint_range(0.0, 1.0) = 0.58;
uniform float moss_line : hint_range(0.4, 0.9) = 0.65;

varying vec3 local_point;

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float noise3(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	vec3 t = f * f * (3.0 - 2.0 * f);
	float a = mix(hash3(cell).x, hash3(cell + vec3(1, 0, 0)).x, t.x);
	float b = mix(hash3(cell + vec3(0, 1, 0)).x, hash3(cell + vec3(1, 1, 0)).x, t.x);
	float c = mix(hash3(cell + vec3(0, 0, 1)).x, hash3(cell + vec3(1, 0, 1)).x, t.x);
	float d = mix(hash3(cell + vec3(0, 1, 1)).x, hash3(cell + vec3(1, 1, 1)).x, t.x);
	return mix(mix(a, b, t.y), mix(c, d, t.y), t.z);
}

// The nearest two seeds give low, irregular seams between broad weathered faces.
vec2 rock_cells(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	float near_dist = 8.0;
	float next_dist = 8.0;
	float shade = 0.0;
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 offset = vec3(float(x), float(y), float(z));
				vec3 random = hash3(cell + offset);
				vec3 delta = offset + 0.16 + 0.68 * random - f;
				float distance_squared = dot(delta, delta);
				if (distance_squared < near_dist) {
					next_dist = near_dist;
					near_dist = distance_squared;
					shade = random.y;
				} else {
					next_dist = min(next_dist, distance_squared);
				}
			}
		}
	}
	return vec2(next_dist - near_dist, shade);
}

vec3 surface_normal(vec3 normal, vec3 vertex, float relief) {
	vec3 along_x = dFdx(vertex);
	vec3 along_y = dFdy(vertex);
	vec3 across_y = cross(along_y, normal);
	vec3 across_x = cross(normal, along_x);
	float det = dot(along_x, across_y);
	vec3 gradient = sign(det) * (dFdx(relief) * across_y + dFdy(relief) * across_x);
	return normalize(max(abs(det), 1e-8) * normal - gradient);
}

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	vec3 p = local_point;
	float weather = noise3(p * 4.7 + 3.9);
	float chips = noise3(p * 21.0);
	float grain = noise3(p * 67.0 + 8.2);
	vec2 cells = rock_cells(p * vec3(3.25, 4.1, 3.8) + 0.23 * (chips - 0.5));
	float seam = 1.0 - smoothstep(0.006, 0.056, cells.x);
	float deposits = smoothstep(0.40, 0.62, noise3(p * 10.5 + 2.3) * 0.75 + chips * 0.25);
	float veins = seam * deposits * vein_strength;
	float weathered_face = mix(0.82, 1.13, cells.y) * mix(0.64, 1.26, weather);
	float mineral_grain = smoothstep(0.50, 0.84, grain) * mix(0.10, 0.26, chips);
	float base_shade = mix(0.65, 1.0, smoothstep(-0.65, -0.35, p.y + weather * 0.14));
	vec3 rock = stone_color.rgb * weathered_face * base_shade * (0.84 + mineral_grain);
	rock = mix(rock, vein_color.rgb, veins);

	float crown = p.y - 0.21 * p.x + (weather - 0.5) * 0.53 + (chips - 0.5) * 0.22;
	float moss_grain = noise3(p * 93.0 + 4.7);
	float moss = smoothstep(moss_line - 0.015, moss_line + 0.05, crown + (moss_grain - 0.5) * 0.06);
	float clumps = smoothstep(0.28, 0.73, noise3(p * 38.0 + 8.0));
	vec3 foliage = moss_color.rgb * (0.48 + 0.54 * weather + 0.57 * clumps + 0.23 * moss_grain);
	float relief = 0.014 * weather + 0.007 * chips + 0.0015 * grain - 0.0013 * seam;
	relief += moss * (0.011 * clumps + 0.002 * moss_grain);
	vec3 color = mix(rock, foliage, moss);
	float surface_roughness = mix(clamp(roughness + 0.16 * (chips - 0.5), 0.0, 1.0), 0.93, moss);

	float specular = 0.36;
	if (p.z > 0.45) {
		float side = sign(p.x);
		vec2 front = vec2(abs(p.x), p.y);
		vec2 eye_p = (front - vec2(0.274, 0.105)) / vec2(0.096, 0.142);
		float eye_d = length(eye_p);
		float eye = 1.0 - smoothstep(0.92, 1.0, eye_d);
		float rim = smoothstep(0.95, 1.03, eye_d) * (1.0 - smoothstep(1.04, 1.15, eye_d));
		float cheek = 1.0 - smoothstep(0.75, 1.06,
				length((front - vec2(0.49, -0.096)) / vec2(0.106, 0.047)));
		color = mix(color, vec3(0.45, 0.167, 0.109), cheek * mix(0.62, 0.94, chips));
		color = mix(color, vein_color.rgb, rim * mix(0.15, 0.42, chips));
		vec3 obsidian = mix(vec3(0.052, 0.031, 0.021), vec3(0.009, 0.006, 0.005),
				smoothstep(-0.83, 0.48, eye_p.y));
		color = mix(color, obsidian, eye);
		float glint = 1.0 - smoothstep(0.82, 1.0,
				length((eye_p - vec2(-0.23 * side, 0.43)) / vec2(0.30, 0.24)));
		EMISSION = vec3(0.91, 0.77, 0.58) * eye * glint;
		relief = mix(relief, -0.009 * (1.0 - clamp(eye_d, 0.0, 1.0)), eye);
		surface_roughness = mix(surface_roughness, 0.39, eye);
	specular = mix(specular, 0.13, eye);
	}

	ALBEDO = color;
	ROUGHNESS = surface_roughness;
	SPECULAR = specular;
	NORMAL = surface_normal(NORMAL, VERTEX, relief * length(MODEL_MATRIX[0].xyz));
}
