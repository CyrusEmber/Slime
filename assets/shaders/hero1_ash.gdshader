shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

uniform sampler3D fire_noise : repeat_enable, filter_linear;
uniform float mist_end = 0.0;
varying float blade_height;
varying flat vec4 ash;

void vertex() {
	ash = INSTANCE_CUSTOM;
	float t = ash.y;
	float roll = ash.x + t * (3.2 + ash.z * 3.0);
	vec2 size = mix(0.0032, 0.009, ash.z * ash.z) * vec2(0.45 + 0.35 * sin(roll), 1.0);
	if (ash.w < 0.0) {
		roll = atan(-MODELVIEW_MATRIX[1].x, MODELVIEW_MATRIX[1].y) + 0.21 * sin(roll);
		size = vec2(0.088, 0.175) * (0.85 + 0.32 * ash.z + 0.25 * t);
	}
	float c = cos(roll);
	float s = sin(roll);
	vec2 offset = mat2(vec2(c, s), vec2(-s, c)) * (VERTEX.xy * size);
	blade_height = -ash.w - 1.0 + dot(offset, normalize(MODELVIEW_MATRIX[1].xyz).xy);
	vec4 center = MODELVIEW_MATRIX[3];
	center.xy += offset * length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * center;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float chip = abs(p.x + 0.28 * p.y) + abs(p.y) * 0.61;
	float opacity = 1.0 - smoothstep(0.60, 1.0, chip);
	if (ash.w < 0.0) {
		vec3 uv = vec3(p * vec2(0.29, 0.37), ash.x) + vec3(ash.x, ash.y * 0.29, ash.y * 0.15);
		float warp = texture(fire_noise, uv).r;
		float field = texture(fire_noise, uv * 2.6 + warp * 0.60).r;
		float density = smoothstep(0.38, 0.74, field * 0.58 + warp * 0.42);
		opacity = 0.16 * density * max(0.0, 1.0 - dot(p, p));
		if (mist_end > 0.0) {
			opacity *= 1.0 - smoothstep(mist_end - 0.06, mist_end, blade_height);
		}
	}
	ALBEDO = COLOR.rgb;
	ALPHA = opacity * COLOR.a;
}
