shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 gel_color : source_color;
uniform vec4 rim_color : source_color;
uniform float roughness;
uniform float rim_strength;
uniform float rim_power;
uniform float scatter_strength;
uniform float cloud_scale;
uniform float cloud_strength;
uniform float sheen_strength;
uniform float sheen_sharpness;

uniform vec4 eye_color : source_color;
uniform vec4 catchlight_color : source_color;
uniform vec2 eye_center;
uniform vec2 eye_size;
uniform vec2 catchlight_center;
uniform float catchlight_radius;
uniform float eye_open = 1.0;

varying vec3 gel_point;

void vertex() {
	gel_point = VERTEX;
}

void fragment() {
	vec3 normal = normalize(NORMAL);
	float facing = clamp(dot(normal, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, rim_power) * rim_strength;
	vec3 gel = mix(gel_color.rgb, rim_color.rgb, rim);
	// Fixed mottling in the gel volume travels with the soft core.
	vec3 cloud_space = gel_point * cloud_scale;
	float warp = sin(dot(cloud_space, vec3(0.8, -0.5, 0.7)));
	float cloud = 0.5 + 0.5 * sin(dot(cloud_space, vec3(-0.3, 0.9, 0.6)) + 1.8 * warp);
	gel = mix(gel, rim_color.rgb, (cloud * cloud) * cloud_strength);
	float sheen = pow(max(dot(normal, normalize(VIEW + vec3(-0.33, 0.55, 0.0))), 0.0), sheen_sharpness);

	vec2 eye_point = vec2(abs(gel_point.x), gel_point.y) - eye_center;
	vec2 eye_shape = eye_point / (eye_size * vec2(1.0, eye_open));
	float eye_distance = length(eye_shape);
	float edge = max(fwidth(eye_distance), 0.001);
	float eye = (1.0 - smoothstep(1.0 - edge, 1.0 + edge, eye_distance))
		* smoothstep(0.0, 0.35, gel_point.z);

	// Give the eye a curved highlight and dim it as the lid closes.
	vec2 light_space = eye_shape * vec2(sign(gel_point.x), 1.0);
	float light_distance = distance(light_space, catchlight_center) / catchlight_radius;
	float light_edge = max(fwidth(light_distance), 0.001);
	float catchlight = (1.0 - smoothstep(1.0 - light_edge, 1.0 + light_edge, light_distance))
		* smoothstep(0.3, 0.7, eye_open);
	vec3 iris = mix(eye_color.rgb, gel_color.rgb, (1.0 - smoothstep(-1.0, -0.1, eye_shape.y)) * 0.14);
	vec3 eye_surface = mix(iris, catchlight_color.rgb, catchlight);

	ALBEDO = mix(gel, eye_surface, eye);
	vec3 gel_light = gel * scatter_strength * (0.65 + rim) + rim_color.rgb * sheen * sheen_strength;
	EMISSION = gel_light * (1.0 - eye) + catchlight_color.rgb * (catchlight * eye * 0.14);
	ROUGHNESS = roughness;
	SPECULAR = mix(0.65, 0.34, eye);
	CLEARCOAT = 0.32;
	CLEARCOAT_ROUGHNESS = roughness;
}
