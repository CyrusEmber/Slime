shader_type spatial;
render_mode cull_disabled;

#include "res://assets/shaders/environment/weather_surface.gdshaderinc"
#include "res://assets/shaders/environment/rain_film.gdshaderinc"
#include "res://assets/shaders/environment/plant_surface.gdshaderinc"
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float rain_sheen = 0.0;
uniform float roughness_dry = 0.95;
uniform float roughness_wet = 0.62;
#ifdef SHORE_MIRROR_CLIP
#include "res://assets/shaders/environment/water_clip.gdshaderinc"
#endif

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

// TIMBER tags 4..8. Keep the grooves periodic across the cylindrical seam.
float trunk_paint(vec2 uv, float species, float metres, float grain_value) {
	bool oak = species < 4.5;
	bool pine = species > 4.5 && species < 5.5;
	bool shore = species > 5.5 && species < 6.5;
	bool willow = species > 6.5 && species < 7.5;
	float h = -uv.y * metres / 1.65;
	float angle = uv.x * TAU;
	float grooves = oak ? 13.0 : (pine ? 18.0 : (shore ? 15.0 : (willow ? 23.0 : 31.0)));
	float bend = 0.21 * sin(angle * 5.0 + h * 3.3) + 0.32 * (grain_value - 0.5);
	float phase = uv.x * grooves + bend + (willow ? 1.35 * h : 0.0);
	float fade = 1.0 - smoothstep(0.13, 0.49, fwidth(phase));
	float edge = abs(fract(phase + 0.5) - 0.5);
	float split = 1.0 - smoothstep(0.02, 0.13, edge);
	float brush = 0.5 + 0.5 * sin(phase * TAU);
	float depth = smoothstep(-0.8, 0.6, sin(angle * 11.0 + h * 6.0) + grain_value - 0.5);
	float paint = 0.94 + 0.22 * brush - split * (0.17 + 0.28 * depth);
	if (oak || pine) {
		// Stagger the cross cuts so they never form rings around the stem.
		float strip = mod(floor(phase), grooves);
		float stagger = fract(strip * 0.618);
		float row = h * (oak ? 3.2 + 0.96 * stagger : 2.8) + stagger + bend * 0.35;
		if (oak) { row += 0.17 * (grain_value - 0.5) + 0.13 * sin(h * 4.0 + angle * 3.0); }
		float chip = abs(fract(row + 0.5) - 0.5);
		float broken = smoothstep(0.25, 0.82, depth) * smoothstep(0.02, 0.18, edge);
		paint -= (oak ? 0.22 : 0.28) * broken * (1.0 - smoothstep(0.012, 0.086, chip));
	} else if (shore) {
		paint += 0.17 * depth;
	}
	return mix(1.0, paint, fade);
}

void vertex() {
	oak_local = VERTEX;
	condition = INSTANCE_CUSTOM.y;
	burn_back = max(0.0, INSTANCE_CUSTOM.w - 5.0);
	// Map the local trunk height to the three curved segments above the roots.
	float segment = clamp(0.5 + VERTEX.y * 1.8, 0.0, 3.0);
	fire_progress = smoothstep(0.0, 1.0, INSTANCE_CUSTOM.w - abs(segment + INSTANCE_CUSTOM.z));
	if (weather_submerged < 0.5 && condition < 2.5) {
		VERTEX += trunk_recoil(MODEL_MATRIX, VERTEX);
		VERTEX += wind_offset(MODEL_MATRIX, VERTEX, bark_weight(VERTEX.y),
				wind_response, wind_stiffness);
	}
}

void fragment() {
	vec3 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef SHORE_MIRROR_CLIP
	if (outside_shore_mirror(CAMERA_VISIBLE_LAYERS, p.y)) {
		discard;
	}
#endif
	vec3 fibre = texture(grain, UV).rgb;
	float tone = mix(1.0, fibre.b * 1.53, COLOR.a);
	if (UV2.x > 3.5) {
		tone *= trunk_paint(UV, UV2.x, UV2.y, fibre.b);
	} else if (UV2.x > 2.5) {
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
