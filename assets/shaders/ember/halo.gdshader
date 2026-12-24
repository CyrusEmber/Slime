shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, fog_disabled;

#include "res://assets/shaders/ember/solar_cloud.gdshaderinc"

uniform float elapsed;
uniform float pulse;
uniform bool celestial;
uniform float cover;
uniform sampler2D patina : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 local;
varying vec3 to_ember;

void vertex() {
	local = VERTEX;
	float arc = step(0.0, VERTEX.y - 0.56 * VERTEX.x);
	float phase = arc * 3.0 + elapsed * 0.19;
	VERTEX += vec3(sin(phase), cos(phase), sin(phase * 0.7)) * 0.009;
	to_ember = -(mat3(MODELVIEW_MATRIX) * VERTEX);
}

void fragment() {
	if (celestial && (mat3(INV_VIEW_MATRIX) * VIEW).y > 0.0) { discard; }
	vec2 uv = local.xy * 0.92 + local.z * vec2(0.42, 0.35);
	float oxide = texture(patina, uv).r;
	float grain = texture(patina, uv * 2.7).r;
	float r = length(local.xy);
	float lip = smoothstep(0.016, 0.047, abs(r - 1.236));
	float gilding = smoothstep(0.18, 0.82, lip * 0.77 + oxide * 1.6 + grain * 0.8);
	vec3 gold = mix(vec3(0.082,0.048,0.029), vec3(0.43,0.215,0.066), gilding);
	ALBEDO = gold;
	METALLIC = 0.68 + gilding * 0.29;
	ROUGHNESS = mix(0.70, 0.39, gilding) + 0.09 * grain;
	vec3 light_dir = normalize(to_ember);
	float facing = max(0.0, dot(NORMAL, light_dir));
	float glint = smoothstep(0.68, 0.99, dot(reflect(-VIEW, NORMAL), light_dir));
	float heat = facing * facing * (0.18 + 0.45 * gilding) + glint * (0.18 + 0.59 * gilding);
	EMISSION = (vec3(1.0,0.48,0.126) * heat + gold * 0.17) * (1.0 + pulse) * (1.0 - 0.74 * cover);
	if (celestial) {
		float veil = solar_cloud(CAMERA_POSITION_WORLD, mat3(INV_VIEW_MATRIX) * (-VIEW));
		EMISSION = mix(EMISSION, vec3(0.14,0.11,0.09), veil * (0.28 + cover * 0.42));
	}
}
