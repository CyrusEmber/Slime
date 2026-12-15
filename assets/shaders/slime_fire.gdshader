shader_type spatial;

#define SLIME_WATER_RECEIVER
#define SLIME_FIRE
#include "res://assets/shaders/fire_field.gdshaderinc"

vec3 inner_fire(vec3 origin, vec3 ray) {
	vec3 dir = normalize(ray / fire_extent);
	float travel = clamp(-2.0 * dot(origin, dir), 0.0, 2.0);
	vec3 glow = vec3(0.0);
	float through = 1.0;
	float ds = travel / 22.0;
	// Curve the gas field into the gel. The outermost layer stays clear for reflections.
	for (int i = 0; i < 22; i++) {
		vec3 p = origin + dir * (float(i) + 0.5) * ds;
		float r = length(p);
		float skin = 1.0 - smoothstep(0.79, 0.97, r);
		float lift = 0.5 + 0.5 * p.y;
		float n = fire_flow(p * 0.89);
		vec2 curl = vec2(n, sin(3.6 * p.x + 2.4 * p.y - fire_time * 3.1) * 0.13);
		vec2 lane = p.xz * (0.60 + 0.18 * r) + curl * 0.57;
		float gas = fuel(vec3(lane.x, 0.19 + 0.38 * lift + 0.15 * n, lane.y), 17.0);
		float heat = gas + n * 1.38 - 0.17 * r;
		float front = exp(-abs(heat - 0.42) * 10.0);
		vec3 offset = p + vec3(0.22 * curl.y, 0.19, -0.13) + n * vec3(0.54, -0.61, 0.28);
		float hot = (1.0 - smoothstep(0.08, 0.78, length(offset))) * smoothstep(0.18, 0.97, heat);
		float density = skin * (0.08 + 0.26 * gas + 0.91 * front + 0.47 * hot);
		float temp = 0.05 + hot * 0.66 + 0.36 * gas + 0.53 * front + 0.36 * n;
		float a = 1.0 - exp(-density * ds * 2.1);
		glow += through * a * fire_radiance(temp * (0.57 + 0.55 * burn));
		through *= 1.0 - a;
	}
	return glow * (0.21 + 0.96 * burn);
}

#include "res://assets/shaders/slime_jelly.gdshaderinc"
