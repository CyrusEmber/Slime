shader_type spatial;
render_mode unshaded, fog_disabled;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

// Distances in millimetres. Keep the asymmetric embers readable at orbit distance.
vec3 ember(vec2 point, vec2 center, float phase, float intensity, float pixel) {
	float pulse = sin(TIME * 2.2 + phase) * 0.12 + sin(TIME * 4.7 + phase * 3.0) * 0.06;
	vec2 delta = point - center - vec2(0.0, 1.7 * pulse);
	float d = length(delta * vec2(1.15, 0.89));
	// A small core survives at gameplay distance without lighting the whole recess.
	float spot = exp(-d * d / (0.52 + 0.27 * pixel * pixel)) * min(1.0, 2.2 / pixel);
	float glow = exp(-d * 0.76) + 0.016 * exp(-d * d / 31.0);
	return (vec3(3.6, 1.38, 0.07) * spot + vec3(0.46, 0.083, 0.003) * glow)
			* intensity * (1.0 + pulse);
}

void fragment() {
	vec2 point = local_pos.xy * 1000.0;
	float pixel = max(0.1, length(fwidth(point)) * 0.707);
	vec3 fire = ember(point, vec2(13.4, 1056.5), 0.0, 1.0, pixel);
	fire += ember(point, vec2(-17.9, 1016.2), 1.9, 0.82, pixel);
	fire += ember(point, vec2(18.45, 1015.4), 4.3, 0.78, pixel);
	fire += ember(point, vec2(2.35, 997.3), 2.8, 0.62, pixel);
	ALBEDO = fire * smoothstep(0.018, 0.044, local_pos.z);
}
