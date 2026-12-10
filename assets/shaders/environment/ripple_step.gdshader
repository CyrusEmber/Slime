shader_type canvas_item;

// One wave-equation step of the ripple height field.
// Values are stored biased: stored_r = h * 0.5 + 0.5, so [-1,1] fits RGBA8.
// next = (l + r + u + d) * 0.5 - prev, then scaled by damping.

uniform sampler2D current_tex : filter_linear, repeat_disable;
uniform sampler2D previous_tex : filter_linear, repeat_disable;
uniform vec2 texel = vec2(0.00390625);
uniform float damping = 0.985;
uniform int source_count = 0;
uniform vec4 sources[16];

float decode(float v) { return v * 2.0 - 1.0; }
float encode(float v) { return v * 0.5 + 0.5; }

void fragment() {
	vec2 uv = UV;
	float l = decode(texture(current_tex, uv - vec2(texel.x, 0.0)).r);
	float r = decode(texture(current_tex, uv + vec2(texel.x, 0.0)).r);
	float u = decode(texture(current_tex, uv - vec2(0.0, texel.y)).r);
	float d = decode(texture(current_tex, uv + vec2(0.0, texel.y)).r);
	float prev = decode(texture(previous_tex, uv).r);
	float next = (l + r + u + d) * 0.5 - prev;
	next *= damping;

	for (int i = 0; i < 16; i++) {
		if (i >= source_count) {
			break;
		}
		vec4 s = sources[i];
		vec2 delta = (uv - s.xy) / max(s.z, 1e-5);
		next += exp(-dot(delta, delta) * 4.0) * s.w;
	}

	// Edges absorb so ripples do not reflect off the field border.
	vec2 edge = min(uv, vec2(1.0) - uv);
	float margin = min(edge.x, edge.y);
	next *= smoothstep(0.0, 0.02, margin);

	float stored = encode(next);
	COLOR = vec4(stored, stored, stored, 1.0);
}
