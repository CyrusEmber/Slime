shader_type spatial;
render_mode unshaded, fog_disabled;

#include "res://assets/shaders/ember/solar_cloud.gdshaderinc"

uniform float elapsed;
uniform float pulse;
uniform bool celestial;
uniform float cover;
uniform sampler2D crust : source_color, filter_linear_mipmap, repeat_disable;
varying vec3 local;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float ash(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i+vec3(1,0,0)), f.x),
			mix(hash(i+vec3(0,1,0)), hash(i+vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i+vec3(0,0,1)), hash(i+vec3(1,0,1)), f.x),
			mix(hash(i+vec3(0,1,1)), hash(i+vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	local = NORMAL;
	VERTEX *= 1.0 + 0.005 * (ash(local * 7.0 - vec3(0, elapsed * 0.19, 0)) - 0.5);
}

void fragment() {
	if (celestial && (mat3(INV_VIEW_MATRIX) * VIEW).y > 0.0) { discard; }
	vec3 p = normalize(local) * 3.8 - vec3(0, elapsed * 0.12, 0);
	// Advect the finer ash across the crust without a UV seam at the poles.
	vec3 drift = vec3(ash(p), ash(p.yzx + 5.0), ash(p.zxy - 3.0)) - 0.5;
	vec3 eddy = p + drift * 0.71;
	vec3 n = normalize(local);
	float a = elapsed * 0.032;
	n.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * n.xz;
	vec3 w = pow(abs(n), vec3(6.0));
	w /= dot(w, vec3(1.0));
	vec3 uv = 0.5 + n * 0.48 + drift * 0.036;
	vec3 coal = texture(crust, uv.yz).rgb * w.x + texture(crust, uv.xz).rgb * w.y
		+ texture(crust, uv.xy).rgb * w.z;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(edge, 4.0);
	float heat = ash(eddy * 1.7);
	vec3 fire = vec3(1.0, 0.29, 0.045);
	vec3 crust_light = vec3(0.008,0.004,0.006) + coal * (0.018 + pulse * 0.8)
		+ vec3(0.88,0.088,0.022) * coal.r * coal.r * (0.14 + heat * 0.30)
		+ fire * (pow(coal.r, 5.0) * 0.46 + pulse * 0.25);
	vec3 limb = fire * rim * (0.42 + heat * 1.75)
		+ vec3(1.0,0.86,0.59) * pow(edge, 11.0) * (8.0 + heat * 14.0);
	ALBEDO = mix(crust_light + limb * (1.0 + pulse), vec3(0.032,0.025,0.03), cover * 0.64);
	if (celestial) {
		float veil = solar_cloud(CAMERA_POSITION_WORLD, mat3(INV_VIEW_MATRIX) * (-VIEW));
		ALBEDO = mix(ALBEDO, vec3(0.048,0.036,0.032), veil * (0.17 + cover * 0.26));
	}
}
