shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Match make_harvest.palette(): roughness, object-space frequency, contrast,
// horizontal stretch. The pigment's alpha byte selects the Blender surface.
const vec4 SURFACES[12] = {
	vec4(0.510, 59.0, 0.350, 1.0), // leaf
	vec4(0.740,  9.0, 0.620, 4.0), // bark
	vec4(0.218, 52.0, 0.177, 1.0), // fruit
	vec4(0.345, 38.0, 0.240, 2.0), // grain
	vec4(0.406,  8.0, 0.680, 3.2), // cap
	vec4(0.610, 38.0, 0.220, 1.0), // gills
	vec4(0.600, 11.0, 0.630, 6.0), // stem
	vec4(0.760, 17.0, 0.680, 1.0), // soil
	vec4(0.340,  8.0, 0.180, 2.0), // wheat
	vec4(0.330,  4.8, 0.380, 1.0), // chia
	vec4(0.840, 21.0, 0.910, 1.3), // humus
	vec4(0.530, 36.0, 0.360, 1.0)  // mycelium
};
const float GLOW[12] = {0.057, 0.0, 0.19, 0.073, 0.0, 0.0, 0.0, 0.0, 0.035, 0.0, 0.0, 0.05};

uniform float pattern_scale = 1.0;
uniform vec4 catalog_color : source_color = vec4(1.0);
uniform vec4 reference_color : source_color = vec4(1.0);
uniform float extra_glow = 0.0;

varying vec3 pattern_position;
varying flat vec3 finish;

void vertex() {
	int surface = clamp(int(round(COLOR.a * 255.0)), 0, 11);
	vec4 settings = SURFACES[surface];
	pattern_position = VERTEX * pattern_scale * settings.y * vec3(settings.w, 1.0, settings.w);
	finish = vec3(settings.x, settings.z, GLOW[surface]);
}

vec4 lattice(vec3 cell) {
	vec4 q = dot(cell, vec3(1.0, 137.0, 241.0)) + vec4(0.0, 1.0, 137.0, 138.0);
	q = fract(q * 0.1031);
	q *= q + 33.33;
	return fract(q * (q + q)) - 0.5;
}

// Filter in object space so detail stays on rotating and detachable meshes.
float grain(vec3 p) {
	vec3 cell = floor(p);
	vec3 t = smoothstep(vec3(0.0), vec3(1.0), fract(p));
	vec4 h = mix(lattice(cell), lattice(cell + vec3(0.0, 0.0, 1.0)), t.z);
	vec2 row = mix(h.xz, h.yw, t.x);
	return mix(row.x, row.y, t.y);
}

void fragment() {
	vec3 p = pattern_position;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float noise = 0.0;
	float weight = 0.43;
	for (int i = 0; i < 4; i++) {
		if (footprint >= 1.45) {
			break;
		}
		noise += weight * grain(p) * (1.0 - smoothstep(0.42, 1.45, footprint));
		p *= 2.0;
		footprint *= 2.0;
		weight *= 0.66;
	}
	float pigment = 1.0 + finish.y * clamp(noise / 0.26, -1.0, 1.0);
	if (int(round(COLOR.a * 255.0)) == 9) {
		pigment = mix(0.38, 2.35, smoothstep(-0.08, 0.15, noise));
	}
	ALBEDO = COLOR.rgb * pigment * catalog_color.rgb / max(reference_color.rgb, vec3(0.001));
	EMISSION = ALBEDO * (finish.z + extra_glow);
	ROUGHNESS = finish.x;

	// Surface gradient bump without a tangent seam at the cap or a leaf tip.
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	float height = noise * finish.y * 0.48 * 0.012 / pattern_scale;
	vec3 slope = dFdx(height) * r1 + dFdy(height) * r2;
	NORMAL = normalize(n - sign(det) * slope / max(abs(det), 0.0000001));
}
