shader_type spatial;

// Only the opt-in kingdom instances receive this material. Keep the shared
// snow, wetness and joinery response, and replace just the local fixture term.
#define KINGDOM_VISIBILITY
uniform sampler2DArray lamp_depth : filter_nearest, repeat_disable;
uniform vec4 lamp_position[32];
uniform vec4 lamp_radiance[32];
uniform int lamp_count = 0;

float lamp_visible(int layer, vec3 ray, vec3 normal) {
	vec3 oct = ray / dot(abs(ray), vec3(1.0));
	vec2 uv = oct.xy;
	if (oct.z < 0.0) {
		uv = (1.0 - abs(uv.yx)) * mix(vec2(-1.0), vec2(1.0), step(vec2(0.0), uv));
	}
	ivec2 size = textureSize(lamp_depth, 0).xy;
	vec2 p = (uv * 0.5 + 0.5) * vec2(size) - 0.5;
	ivec2 start = ivec2(round(p));
	// Compare against the receiver plane at each direction, so a wider
	// percentage-closer filter doesn't turn grazing stone faces into stripes.
	float plane = dot(ray, normal);
	float lit = 0.0;
	float total = 0.0;
	for (int y = -2; y <= 2; y++) {
		for (int x = -2; x <= 2; x++) {
			ivec2 cell = clamp(start + ivec2(x,y), ivec2(0), size-1);
			vec2 q = (vec2(cell)+0.5) * (2.0/vec2(size))-1.0;
			vec3 direction = vec3(q,1.0-abs(q.x)-abs(q.y));
			if (direction.z < 0.0) { direction.xy = (1.0-abs(q.yx))*sign(q); }
			float incidence = dot(normalize(direction), normal);
			if (incidence >= -0.001) { continue; }
			float blocker = texelFetch(lamp_depth, ivec3(cell, layer), 0).r;
			vec2 delta = vec2(cell) - p;
			float weight = max(0.0, 1.0-dot(delta,delta)/6.25);
			lit += weight * step(plane/incidence - 0.012, blocker);
			total += weight;
		}
	}
	return total > 0.0 ? mix(0.22, 1.0, lit/total) : 1.0;
}

vec3 fixture_light(vec3 p, vec3 n, vec3 eye, vec3 albedo, float roughness) {
	vec3 result = vec3(0.0);
	for (int i = 0; i < lamp_count; i++) {
		vec3 d = lamp_position[i].xyz - p;
		float r = lamp_position[i].w;
		float d2 = dot(d,d);
		if (d2 >= r*r || dot(n,d) <= 0.0 || lamp_radiance[i].w <= 0.0) { continue; }
		vec3 l = d * inversesqrt(max(d2,0.0001));
		float fade = 1.0 - smoothstep(14.0,22.0,distance(eye,lamp_position[i].xyz));
		float range2 = d2 / (r*r);
		float attenuation = (1.0-range2*range2);
		attenuation *= attenuation / max(0.04,d2);
		float visibility = lamp_visible(i,-d,n);
		vec3 h = normalize(l + normalize(eye-p));
		float shine = pow(max(0.0,dot(n,h)),mix(64.0,4.0,roughness));
		vec3 material = albedo + vec3(0.042 * shine * (1.0-roughness));
		result += material * lamp_radiance[i].rgb * (max(0.0,dot(n,l)) * attenuation * visibility * fade);
	}
	return result;
}

#include "res://assets/shaders/environment/weather_solid.gdshaderinc"
