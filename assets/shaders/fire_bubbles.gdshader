shader_type spatial;
// Only the thin reflective film writes depth. The opening transmits the scene.
render_mode unshaded, cull_disabled;

#include "res://assets/shaders/fire_contact.gdshaderinc"
uniform vec4 emitter;
uniform vec3 extent;
uniform bool detached;
varying float heat;

void vertex() {
	float age = INSTANCE_CUSTOM.y;
	vec3 center = MODEL_MATRIX[3].xyz;
	vec3 local = (center - emitter.xyz) / extent;
	float phase = float(INSTANCE_ID) * 2.4;
	vec2 radial = normalize(local.xz + vec2(0.0001));
	float shell = sqrt(max(0.0, 1.0 - local.y*local.y));
	local.xz = radial * max(length(local.xz), shell + 0.03);
	if (!detached) { center.xz = emitter.xz + local.xz * extent.xz; }
	center.xz += emitter.w * 0.09 * sin(vec2(phase, phase+1.6) + age*23.0) * smoothstep(0.0,0.35,age);
	float gap = slime_surface(center.xz) - center.y;
	float size = mix(0.34, 1.0, fract(float(INSTANCE_ID)*0.618));
	size *= smoothstep(0.0,0.07,age) * (1.0-smoothstep(0.86,1.0,age));
	VERTEX.xy *= size * (0.62 + 0.8*age) * smoothstep(0.0,0.045,gap);
	heat = detached ? 0.0 : exp(-0.48 * max(0.0,local.y));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(center,1.0));
}

void fragment() {
	vec2 p = UV*2.0-1.0;
	float r = dot(p,p);
	float glint = 1.0-smoothstep(0.06,0.32,length(p+vec2(0.32,0.44)));
	if (r > 1.0 || (r < 0.65 && glint < 0.24)) { discard; }
	ALBEDO = mix(vec3(0.38,0.78,0.94),vec3(1.5,0.64,0.13), heat*smoothstep(-0.2,0.8,p.y)) + glint*2.3;
}
