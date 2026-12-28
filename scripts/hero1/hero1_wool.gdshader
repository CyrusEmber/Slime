shader_type spatial;
render_mode cull_disabled;

#define HOOD_WRAP
varying vec2 hood_wrap;
#include "res://scripts/hero1/hero1_cloth_motion.gdshaderinc"

// Linear data: RG encodes yarn slopes and B holds dye variation.
uniform sampler2D linen : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool hood;

float thread(float mm, float width) {
	float pixel = max(fwidth(mm), 0.001);
	return (1.0 - smoothstep(width, width + pixel * 0.65, abs(mm))) * min(1.0, width * 2.0 / pixel);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// One 144 mm weave repeat. The cylindrical upper wrap closes on whole tiles.
	// The unwrapped lower cape uses bind-space metres, independent of wind.
	vec2 uv = upper ? UV * vec2(5.0, 0.31 / 0.144) : cloth_rest * vec2(1.0, -1.0) / 0.144;
	bool rear = upper && hood_wrap.y > 0.25;
	if (rear) {
		uv.x = hood_wrap.x * 5.0;
	}
	// The two charts differ by whole repeats. Ignore that jump for mip and bump gradients.
	vec2 du = dFdx(uv);
	vec2 dv = dFdy(uv);
	if (upper) {
		du.x -= 5.0 * round(du.x / 5.0);
		dv.x -= 5.0 * round(dv.x / 5.0);
	}
	vec3 flax = textureGrad(linen, uv, du, dv).rgb;
	float pigment = clamp(1.0 + (flax.b - 0.52) * 1.75, 0.24, 1.85);
	vec3 dye = vec3(0.053, 0.0049, 0.0038) * pigment;
	float lining = upper ? mix(0.008, 1.0, smoothstep(0.12, 0.96, COLOR.g)) : 1.0;
	float cavity = upper ? clamp(COLOR.r, 0.0, 1.0) : 1.0;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	if (hood) {
		float hem = UV2.x;
		float light = clamp(1.0 + UV2.y * 0.17, 0.16, 1.53);
		float opening = 1.0 - smoothstep(1.120, 1.129, 1.19 - UV.y * 0.31);
		lining *= mix(1.0, mix(0.075, 1.0, smoothstep(0.5, 6.0, hem)), opening) * light;
		// Only the rolled opening carries stitches.
		float turn = hem - 6.5;
		float ridge = exp(-turn * turn * 0.34);
		float stitch = abs(hem - 4.8);
		float pitch = UV.y * 106.0;
		float dash = smoothstep(-0.45, 0.2, cos(TAU * pitch));
		dash = mix(dash, 0.5, smoothstep(0.25, 0.6, fwidth(pitch)));
		dye += vec3(0.018, 0.005, 0.002) * thread(stitch, 0.26) * dash * 0.35 * opening;
		dye *= 1.0 + opening * (0.46 * ridge - 0.44 * thread(hem - 9.2, 0.78));
	} else if (upper) {
		// Occlusion follows the two return folds in the original cloth coordinates.
		float valley = min(abs(UV2.x - 931.0), abs(UV2.x - 954.0));
		float shade = mix(0.14, 1.0, smoothstep(0.0, 8.0, valley));
		lining *= (0.65 + 0.48 * up) * mix(1.0, shade, UV2.y);
		// Continue the coif shadow past its lower edge onto the innermost tuck.
		// Interpolating raw U across the back cut would also paint the throat shadow there.
		float throat = 1.0 - smoothstep(0.015, 0.085, hood_wrap.y);
		lining *= 1.0 - 0.997 * throat * smoothstep(951.0, 971.0, UV2.x);
	}
	float height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	vec2 surface = snow_sample(wearer_weather.xyw, height, up, upper ? UV : cloth_rest, snow_slope, snow_retention);
	float frost = surface.y;
	if (upper) {
		frost *= smoothstep(0.1, 0.55, COLOR.g) * smoothstep(0.40, 0.96, snow_grain(UV * vec2(29.0, 11.0)))
				* (hood ? 0.38 : 0.55);
	}
	// Surface gradient in view space. The main cape has no imported tangent frame.
	vec3 axis_x = cross(dFdy(VERTEX), NORMAL);
	vec3 axis_y = cross(NORMAL, dFdx(VERTEX));
	vec2 slope = (flax.rg - 0.5) * 1.1;
	float det = dot(dFdx(VERTEX), axis_x);
	vec3 bump = axis_x * dot(slope, du) + axis_y * dot(slope, dv);
	NORMAL = normalize(NORMAL + bump * (0.144 * sign(det) / max(abs(det), 1e-12)) * (1.0 - frost));
	ALBEDO = snowy_color(dye * lining * mix(0.14, 1.0, cavity) * (1.0 - surface.x * wet_darkening), frost);
	// Retain the rig's soft sky fill inside the folds without a fuzzy rim.
	EMISSION = ALBEDO * vec3(0.74, 0.74, 0.42) * (1.0 + 0.72 * up) * (1.0 - frost);
	AO = sqrt(cavity);
	SPECULAR = 0.14 * min(lining, 1.0);
	float rough = 0.91 - 0.12 * flax.b;
	ROUGHNESS = mix(mix(rough, min(rough, roughness_wet), surface.x), 0.89, frost);
	damp_fabric(surface, ALBEDO, ROUGHNESS, SPECULAR);
}
