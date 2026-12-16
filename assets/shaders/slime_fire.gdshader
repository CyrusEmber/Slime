shader_type spatial;
// Write lit emission and the deformed mesh into the common receiver buffer.

#define SLIME_WATER_RECEIVER
#define SLIME_FIRE
#include "res://assets/shaders/fire_field.gdshaderinc"

uniform mat3 fire_to_body = mat3(1.0);

vec4 inner_fire(vec3 surface, vec3 ray) {
	vec3 origin = fire_to_body * surface;
	vec3 dir = normalize(fire_to_body * (ray / fire_extent));
	float travel = clamp(-2.0 * dot(origin, dir), 0.0, 2.0);
	vec3 glow = vec3(0.0);
	float through = 1.0;
	float ds = travel / 22.0;
	// Curve the gas field into the gel. The outermost layer stays clear for reflections.
	for (int i = 0; i < 22; i++) {
		vec3 p = origin + dir * (float(i) + 0.5) * ds;
		float r = length(p);
		float skin = 1.0 - smoothstep(0.79, 0.97, r);
		// Map the baked emitter to the belly and stretch the rising column with intensity.
		float height = (p.y + 0.79) / (1.01 + 1.04 * burn);
		float n = fire_flow(p * 0.89);
		vec2 lane = p.xz * vec2(1.65, 1.34) + n * vec2(0.26, -0.19);
		float gas = fuel(vec3(lane.x, height + 0.035 * n, lane.y), 17.0);
		// Keep gaps clear so the reaction fronts remain visible through the gel.
		float front = exp(-abs(gas - 0.52) * 7.0);
		float density = skin * smoothstep(0.025, 0.3, gas) * (0.36 + gas + front);
		float temp = 0.24 + 0.58 * gas + 0.27 * front + 0.16 * n;
		float a = 1.0 - exp(-density * ds * 2.1);
		glow += through * a * fire_radiance(temp * (0.82 + 0.16 * burn));
		through *= 1.0 - a;
	}
	glow *= 0.24 + 0.72 * burn;
	float solar = smoothstep(0.0, 0.10, burn);
	if (solar > 0.0) {
		// The hottest part sits inside the gel. Short glancing rays only see amber.
		vec3 center = origin + dir * travel * 0.5;
		center.y += 0.055;
		// Carry the whole field around the core while local eddies bend individual branches.
		float turn = 0.88 * length(center) - 0.38 * fire_time;
		vec2 rotation = vec2(cos(turn), sin(turn));
		center.xy = mat2(rotation, vec2(-rotation.y, rotation.x)) * center.xy;
		vec3 uv = center * vec3(0.34, 0.25, 0.34);
		uv.y -= fire_time * 0.046;
		vec3 eddy = vec3(
			textureLod(fire_noise, uv, 0.0).r,
			textureLod(fire_noise, uv.yzx + 0.37, 0.0).r,
			textureLod(fire_noise, uv.zxy + 0.71, 0.0).r
		) - 0.5;
		float radius = length(center + 0.42 * eddy);
		uv += eddy * 0.25;
		float fold = textureLod(fire_noise, uv * 1.43, 0.0).r - 0.5;
		uv += vec3(fold, -fold, fold) * 0.12;
		float cells = textureLod(fire_noise, uv * 2.4, 0.0).r;
		float grain = textureLod(fire_noise, uv * 6.0, 0.0).r;
		float seam = exp(-abs(cells + 0.32 * grain - 0.66) * 13.0);
		float heat = clamp(0.82 - 0.50 * radius + 0.48 * fold + 0.09 * seam + 0.12 * (grain - 0.5), 0.28, 0.91);
		float core = solar * (1.0 - smoothstep(0.69, 0.96, radius + 0.14 * fold));
		glow = mix(glow, fire_radiance(heat * (0.81 + 0.19 * burn)) * (1.16 * burn) + glow * 0.16, core);
		through *= 1.0 - core;
	}
	return vec4(glow, through);
}

#include "res://assets/shaders/slime_jelly.gdshaderinc"
