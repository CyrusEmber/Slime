shader_type spatial;
render_mode depth_draw_never;

#include "res://assets/shaders/environment/water_bead.gdshaderinc"

uniform bool airborne_quad = false;
varying vec2 flight;

void vertex() {
	flight = vec2(0.0, 1.0);
	if (airborne_quad) {
		// Project velocity into the view plane. Head-on drops stay round.
		vec2 v = (mat3(VIEW_MATRIX) * ((COLOR.rgb - 0.5) * 16.0)).xy;
		float speed = length(v);
		flight = speed > 0.001 ? v / speed : vec2(0.0, 1.0);
		float stretch = 1.0 + min(1.35, speed * 0.29);
		vec2 xy = VERTEX.xy * INSTANCE_CUSTOM.x * vec2(inversesqrt(stretch), stretch);
		VERTEX.xy = vec2(flight.y, -flight.x) * xy.x + flight * xy.y;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1],
			INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	}
}

void fragment() {
	float coverage = 1.0;
	vec3 n = normalize(NORMAL);
	if (airborne_quad) {
		vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
		n = bead_normal(p, flight, coverage);
		coverage *= COLOR.a;
	}
	vec3 shine;
	vec4 bead = bead_surface(n, VIEW, shine);
	NORMAL = n;
	ALBEDO = bead.rgb;
	ROUGHNESS = 0.14;
	EMISSION = shine;
	ALPHA = coverage * bead.a;
}
