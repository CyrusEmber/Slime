shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;

uniform vec3 tint;
uniform vec2 phase;
uniform bool blade = false;
uniform bool corona = false;
varying float distance_to_guard;

void vertex() {
	distance_to_guard = -VERTEX.y / 0.808;
	if (corona) {
		vec4 center = MODELVIEW_MATRIX[3];
		center.xy += VERTEX.xy * length(MODEL_MATRIX[0].xyz);
		POSITION = PROJECTION_MATRIX * center;
	} else {
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	float gain = phase.x;
	if (blade) {
		float retreat = distance_to_guard + 1.18 * phase.y;
		gain *= 1.0 - smoothstep(1.0, 1.18, retreat);
		gain *= 0.92 + 0.08 * sin(distance_to_guard * 71.0);
	}
	if (corona) {
		float radius = length(UV * 2.0 - 1.0);
		gain *= pow(max(0.0, 1.0 - radius), 3.5);
	}
	ALBEDO = tint;
	ALPHA = gain;
}
