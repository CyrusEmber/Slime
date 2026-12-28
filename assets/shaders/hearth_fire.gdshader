shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled, fog_disabled;

#define SLIME_FIRE
#include "res://assets/shaders/fire_field.gdshaderinc"
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying vec3 local;
varying flat vec3 eye;

void vertex() {
	local = VERTEX;
	eye = inverse(MODELVIEW_MATRIX)[3].xyz;
}

void fragment() {
	// March the same 48-frame gas field as the fire form, above the coals.
	vec3 dir = normalize(local - eye);
	vec3 box = vec3(0.5);
	vec3 entry = (-sign(dir) * box - eye) / (dir + vec3(0.000001));
	float start = max(0.0, max(entry.x, max(entry.y, entry.z)));
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(opaque_depth, SCREEN_UV).r, 1.0);
	float end = length(local - eye) * min(1.0, scene.z / (scene.w * VERTEX.z));
	if (end <= start) { discard; }
	float step_size = (end - start) / 34.0;
	vec3 glow = vec3(0.0);
	float alpha = 0.0;
	for (int i = 0; i < 34; i++) {
		vec3 p = eye + dir * (start + (float(i) + 0.5) * step_size);
		float h = (p.y + 0.5) / max(0.08, burn);
		if (h > 1.0) { continue; }
		float n = fire_flow(vec3(p.x, h, p.z) * 3.5);
		vec2 lane = p.xz * vec2(4.75, 4.25) / (0.6 + 0.4 * burn);
		lane += vec2(n, -n * 0.7) * (0.28 + h);
		float gas = fuel(vec3(lane.x, h + n * 0.045, lane.y), 17.0);
		float front = exp(-abs(gas - 0.52) * 7.0);
		float density = smoothstep(0.06, 0.38, gas) * (0.24 + gas + front);
		float temp = 0.14 + 0.58 * gas + 0.27 * front + 0.16 * n;
		float a = (1.0 - alpha) * (1.0 - exp(-density * step_size * 4.8));
		glow += a * fire_radiance(temp);
		alpha += a;
		if (alpha > 0.99) { break; }
	}
	if (alpha < 0.003) { discard; }
	ALBEDO = glow / alpha;
	ALPHA = alpha;
}
