shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

#include "res://assets/shaders/fire_contact.gdshaderinc"
uniform float rise_depth;

void vertex() {
	float age = min(INSTANCE_CUSTOM.y / POP_AGE, 1.0);
	vec3 center = MODEL_MATRIX[3].xyz;
	float surface = fire_surface(center.xz);
	center.y = surface - rise_depth * (1.0 - age * age);
	float size = mix(0.38, 1.0, fract(float(INSTANCE_ID) * 0.618));
	VERTEX.xy *= size * smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(0.93, 1.0, age));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(center, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = dot(p, p);
	if (r > 1.0) { discard; }
	float rim = smoothstep(0.48, 0.94, r);
	float glint = 1.0 - smoothstep(0.06, 0.32, length(p + vec2(0.32, 0.44)));
	ALBEDO = mix(vec3(0.025, 0.18, 0.25), vec3(0.74, 0.96, 1.0), rim) + vec3(glint * 2.3);
	ALPHA = 0.12 + 0.39 * rim + 0.35 * glint;
}
