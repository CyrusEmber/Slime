shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float rain_sheen = 0.0;
uniform float roughness_dry = 0.95;
uniform float roughness_wet = 0.62;
#include "res://assets/shaders/environment/water_clip.gdshaderinc"

varying flat float condition;
varying float fire_progress;
varying flat float burn_back;
varying vec3 oak_local;

// A periodic coordinate around each bent section keeps the short cracks
// joined across the bark seam. The grain texture supplies smaller fibres.
vec3 oak_grain(vec2 uv, float metres, vec3 fibre) {
	float a = 6.2831853 * uv.x;
	float h = uv.y * metres / 1.65;
	float spread = mix(12.0, 38.0, step(3.3, metres));
	float bend = 0.53 * sin(7.0 * a + h * 5.3) + 0.29 * sin(9.0 * h + 13.0 * a);
	float wobble = 0.11 * sin(36.0 * h + 11.0 * a) + 0.24 * (fibre.b - 0.55);
	float phase = uv.x * spread + bend + wobble;
	float band = sin(phase * 6.2831853);
	float split = abs(fract(phase + 0.5) - 0.5);
	float depth = smoothstep(-0.75, 0.39, sin(h * 11.3 + 21.0 * a) + 0.55 * sin(h * 24.1 + 35.0 * a));
	float mask = (1.0 - smoothstep(0.01, 0.103, split)) * depth;
	float chip = 0.5 + 0.5 * sin(a * 93.0 + 4.0 * bend + h * 7.9 + fibre.b * 2.3);
	float strength = 1.0 - smoothstep(0.17, 0.48, fwidth(phase));
	float relief = 0.89 + 0.21 * chip + 0.14 * band - 0.61 * mask;
	return vec3(fibre.r + strength * band * 0.25 * depth, fibre.g,
			mix(1.0, relief * (0.67 + 0.58 * fibre.b), strength));
}

void vertex() {
	oak_local = VERTEX;
	condition = INSTANCE_CUSTOM.y;
	burn_back = max(0.0, INSTANCE_CUSTOM.w - 5.0);
	// Map the local trunk height to the three curved segments above the roots.
	float segment = clamp(0.5 + VERTEX.y * 1.8, 0.0, 3.0);
	fire_progress = smoothstep(0.0, 1.0, INSTANCE_CUSTOM.w - abs(segment + INSTANCE_CUSTOM.z));
	if (weather_submerged < 0.5 && condition < 2.5) {
		VERTEX += wind_offset(MODEL_MATRIX, VERTEX, bark_weight(VERTEX.y),
				wind_response, wind_stiffness);
	}
}

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, p.y)) {
		discard;
	}
	vec3 fibre = texture(grain, UV).rgb;
	float tone = mix(1.0, fibre.b * 1.53, COLOR.a);
	if (UV2.x > 2.5) {
		vec2 tuft = oak_local.xy + oak_local.z * vec2(0.71, -0.73);
		float nap = texture(grain, tuft * 1.19).b;
		float fleck = texture(grain, tuft.yx * 1.42 + nap * 0.04).b;
		float variation = texture(grain, tuft * 0.22).b;
		tone = 0.44 + 0.91 * smoothstep(0.41, 0.84, 0.33 * (fleck + nap + variation));
		fibre.rg = vec2(nap, fleck);
	} else if (UV2.x > 1.5) {
		fibre = oak_grain(UV, UV2.y, fibre);
		tone = fibre.b;
	}
	vec2 surface = surface_history(p, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, p.xz);
	ALBEDO = COLOR.rgb * tone * (1.0 - wet_darkening * surface.x);
	ROUGHNESS = mix(roughness_dry, roughness_wet, surface.x);
	ALBEDO = snowy_color(ALBEDO, surface.y) * cloud_transmission(p);
	ROUGHNESS = mix(ROUGHNESS, 0.89, surface.y);
	AO = min(1.0, tone);
	NORMAL_MAP = vec3(fibre.rg, 1.0);
	NORMAL_MAP_DEPTH = COLOR.a * 0.88;
	if (condition <= 0.5) {
		rain_film(p, p, 1.0, surface, 1.0, 0.0, mat3(VIEW_MATRIX), NORMAL, ALBEDO, ROUGHNESS, SPECULAR);
	}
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
		ROUGHNESS = mix(0.38, 0.25, rain_sheen * weather_exposure(p));
		SPECULAR = 0.64;
	}
}
