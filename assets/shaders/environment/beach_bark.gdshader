shader_type spatial;
render_mode cull_disabled;

global uniform float world_wetness;
uniform float wind_response = 0.0;
uniform float wind_stiffness = 0.5;
#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float roughness_dry = 0.95;
uniform float roughness_wet = 0.62;
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

varying float world_height;
varying flat float condition;
varying float fire_progress;
varying flat float burn_back;

void vertex() {
	world_height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	condition = INSTANCE_CUSTOM.y;
	burn_back = max(0.0, INSTANCE_CUSTOM.w - 5.0);
	// Map the local trunk height to the three curved segments above the roots.
	float segment = clamp(0.5 + VERTEX.y * 1.8, 0.0, 3.0);
	fire_progress = smoothstep(0.0, 1.0, INSTANCE_CUSTOM.w - abs(segment + INSTANCE_CUSTOM.z));
	if (condition < 2.5) {
		VERTEX += wind_offset(MODEL_MATRIX, VERTEX, bark_weight(VERTEX.y),
				wind_response, wind_stiffness);
	}
}

void fragment() {
	if (below_mirror_plane(CAMERA_VISIBLE_LAYERS, world_height)) {
		discard;
	}
	vec3 fibre = texture(grain, UV).rgb;
	float tone = mix(1.0, fibre.b * 1.53, COLOR.a);
	ALBEDO = COLOR.rgb * tone * (1.0 - 0.26 * world_wetness);
	ROUGHNESS = mix(0.95, 0.62, world_wetness);
	AO = min(1.0, tone);
	NORMAL_MAP = vec3(fibre.rg, 1.0);
	NORMAL_MAP_DEPTH = COLOR.a * 0.88;
	if (condition > 1.5) {
		float ash = dot(ALBEDO, vec3(0.21, 0.72, 0.07));
		float amount = condition > 2.5 ? 1.0 : fire_progress;
		ALBEDO = mix(ALBEDO, mix(ALBEDO, vec3(ash), 0.88) * 0.15, amount);
		ROUGHNESS = mix(ROUGHNESS, 0.98, amount);
		if (condition < 2.5) {
			float cracks = 1.0 - smoothstep(0.34, 0.65, fibre.b);
			EMISSION = vec3(1.25, 0.12, 0.004) * cracks * amount * (1.0 - burn_back);
		}
	} else if (condition > 0.5) {
		ALBEDO *= 0.60;
		ROUGHNESS = 0.38;
		SPECULAR = 0.64;
	}
}
