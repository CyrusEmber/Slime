shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, skip_vertex_transform, fog_disabled;

const float ARC = 4.8;
const float SPAN = 84.0;
varying float visible_span;
varying float offset_mm;

// Bend a single ribbon around the hood. Its width faces the eye even in profile.
void vertex() {
	float angle = (UV.x - 0.5) * ARC;
	vec2 radius = vec2(0.116, 0.111);
	vec2 radial = vec2(sin(angle), cos(angle));
	vec2 tangent = radius * vec2(radial.y, -radial.x);
	vec3 center = (MODELVIEW_MATRIX * vec4(radius * radial, 0.0, 1.0)).xyz;
	vec3 axis = (MODELVIEW_MATRIX * vec4(tangent, 0.0, 0.0)).xyz;
	vec2 along = axis.xy + center.xy * (axis.z / max(0.001, -center.z));
	vec2 across = normalize(vec2(-along.y, along.x) + vec2(1e-7));
	// A wide ribbon folds back over itself where the projected arc turns edge-on.
	float scale = length(MODEL_MATRIX[0].xyz);
	float projected = length(along) / (scale * length(tangent));
	visible_span = mix(4.0, SPAN, smoothstep(0.14, 0.72, projected));
	// Interpolate physical distance, not UV, across unequal-width triangles.
	offset_mm = (UV.y - 0.5) * visible_span;
	VERTEX = center + vec3(across * offset_mm * 0.001 * scale, 0.0);
}

// Integrated coverage keeps the narrow strokes bright at playing distance.
float stroke(float d, float r, float pixel) {
	return clamp((r - abs(d)) / pixel + 0.5, 0.0, min(1.0, 2.0 * r / pixel));
}

void fragment() {
	float a = abs(UV.x - 0.5) * ARC;
	float d = offset_mm;
	float pixel = max(fwidth(d), 0.08);
	bool upper = a < 1.36;
	float start = upper ? 0.12 : 1.45;
	float end = upper ? 1.28 : (UV.x > 0.5 ? 2.13 : 2.02);
	float t = clamp((a - start) / (end - start), 0.0, 1.0);
	float lobe = max(0.0, 4.0 * t * (1.0 - t));
	float taper = lobe * smoothstep(0.0, 0.46, lobe);
	float energy = upper ? 1.0 : (UV.x > 0.5 ? 0.85 : 0.56);
	float core = stroke(d, 0.82 * taper, pixel);
	float thread = stroke(d + 4.6, 0.22 * lobe * lobe, pixel);
	// The soft light extends past each tip, even in the gaps between strokes.
	float spill = exp(-4.6 * (a - 0.70) * (a - 0.70));
	spill += 0.61 * exp(-17.0 * (a - 1.74) * (a - 1.74));
	float aura = 1.08 * exp(-abs(d) / 2.1) * taper * energy;
	aura += spill * (0.18 * exp(-d * d / 93.0) + 0.037 * exp(-d * d / 530.0));
	vec3 gold = vec3(1.0, 0.54, 0.15);
	vec3 light = vec3(5.4, 3.8, 1.75) * core + gold * (0.84 * thread);
	ALBEDO = energy * light + gold * aura;
	ALPHA = 1.0 - smoothstep(0.28, 0.5, abs(d) / visible_span);
}
