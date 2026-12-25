// Only the generated street blocks carry a paving marker and relative height.
varying flat vec2 paving_data;
// Unmarked scenery uses the natural surface. Zero disables pooling on paving.
instance uniform float street_paving : instance_index(7) = -1.0;
instance uniform vec4 street_wave_a : instance_index(8) = vec4(0.0);
instance uniform vec4 street_wave_b : instance_index(9) = vec4(0.0);
instance uniform vec4 street_wave_c : instance_index(10) = vec4(0.0);

// A damped wave packet. The two slopes bend a reflection in opposite directions.
vec2 street_wave(vec2 offset, float front, float width, float amplitude) {
	float r = length(offset);
	float u = (r - front) / width;
	return offset / max(r, 0.001) * (amplitude * u * exp(-u*u));
}

vec2 contact_wave(vec2 p, vec4 event_data) {
	if (event_data.w <= 0.0) { return vec2(0.0); }
	float t = event_data.z;
	float force = event_data.w * (1.0 - smoothstep(0.07, 0.82, t));
	return street_wave(p - event_data.xy, 0.14 + 1.22*t, 0.052 + t*0.022, force);
}
