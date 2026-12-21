shader_type spatial;
render_mode cull_disabled;

instance uniform float reconstruction : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tint : source_color;
uniform float metal;
uniform float rough;
uniform float coal;
uniform bool baked = false;
uniform bool silver = false;
uniform float emission_scale = 0.0;
uniform sampler2D pigment : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap_anisotropic, repeat_disable;
instance uniform float blade_heat : hint_range(0.0, 1.0) = 0.0;
varying vec3 blade;

float grain(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float field(vec2 p) {
	vec2 k = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(grain(k), grain(k + vec2(1, 0)), f.x),
			mix(grain(k + vec2(0, 1)), grain(k + vec2(1)), f.x), f.y);
}

void vertex() {
	blade = VERTEX;
}

void fragment() {
	// The oblique break runs from -175.4 to -200.6 mm. Fade its slope out at the point.
	float start = 0.188 + blade.x * 0.42;
	float length_left = 0.808 - start;
	float along = clamp((-blade.y - start) / length_left, 0.0, 1.0);
	vec2 uv = blade.xy;
	float grit = field(uv * 590.0);
	float fuel = coal;
	vec3 color = tint.rgb;
	METALLIC = metal;
	ROUGHNESS = rough;
	if (baked) {
		vec4 paint = texture(pigment, UV);
		vec4 surface = texture(relief, UV);
		color = paint.rgb * paint.rgb;
		fuel = paint.a * (emission_scale > 0.0 ? emission_scale : 1.6);
		METALLIC = surface.b;
		ROUGHNESS = surface.g;
		vec2 slope = surface.ra * 2.0 - 1.0;
		float depth = sqrt(max(0.0, 1.0 - dot(slope, slope)));
		vec3 local_normal = vec3(slope, UV.x < 0.5 ? depth : -depth);
		NORMAL = normalize(mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX * local_normal);
	}
	float heat = blade_heat * fuel * (emission_scale > 0.0 ? 1.0 : 3.6 + 5.0 * grit);
	if (!silver && reconstruction < 1.0) {
		// Stationary noise keeps a paused or reversed front locked to the steel.
		float warp = 0.037 * (field(uv * 75.0) - 0.5)
				+ 0.016 * (field(uv * 205.0) - 0.5) + 0.007 * (grit - 0.5);
		float distance_to_edge = (reconstruction - along) * length_left
				+ warp * smoothstep(0.0, 0.04, min(along, 1.0 - along));
		if (distance_to_edge < 0.0 || reconstruction <= 0.0) {
			discard;
		}
		float rim = 1.0 - smoothstep(0.0, 0.008, distance_to_edge);
		float glow = 1.0 - smoothstep(0.0, 0.112, distance_to_edge);
		heat += (rim * (1.1 + 4.0 * grit) + glow * fuel * 11.0)
				* (1.0 - smoothstep(0.965, 1.0, reconstruction));
	}
	ALBEDO = color * (0.58 + 0.67 * grit);
	float vein = smoothstep(0.0, 0.12, fuel);
	ALBEDO *= mix(1.0, mix(0.27, 1.0, blade_heat), vein);
	SPECULAR = mix(0.38, mix(0.06, 0.33, blade_heat), vein);
	EMISSION = vec3(1.0, 0.014 + 0.006 * heat, 0.002) * heat;
	if (silver) {
		ALBEDO = color;
		SPECULAR = 0.5;
		EMISSION = vec3(1.0, 0.025, 0.002) * fuel * blade_heat * 5.5;
	}
	// Newer atlases store calibrated emission, including the enamel.
	if (emission_scale > 0.0) {
		EMISSION = vec3(1.0, 0.001, 0.0002) * heat;
	}
}
