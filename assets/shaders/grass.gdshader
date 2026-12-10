shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, diffuse_burley;

uniform vec3  base_color    : source_color = vec3(0.30, 0.47, 0.13);
uniform vec3  tip_color     : source_color = vec3(0.62, 0.83, 0.28);
uniform float root_shadow   = 0.55;
uniform float sss_amount    = 0.38;
uniform float wind_strength = 0.06;
uniform sampler2D noise_tex : repeat_enable;
uniform float alpha_feather = 0.12;

varying vec3 tint;
varying vec3 wpos_v;

void vertex() {
	tint   = COLOR.rgb;
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos_v = wpos;
	float w = sin(TIME * 1.6 + wpos.x * 0.8 + wpos.z * 0.6) * wind_strength * UV.y;
	w += sin(TIME * 0.59 + wpos.x * 0.31 + wpos.z * 0.24) * wind_strength * 0.45 * UV.y;
	VERTEX.x += w;
	VERTEX.z += w * 0.35;
}

void fragment() {
	// blade silhouette: wide at the root, needle at the tip
	float half_w = abs(UV.x - 0.5) * 2.0;
	float taper  = mix(1.0, 0.14, pow(UV.y, 1.35));
	float edge   = half_w / taper;
	float a      = 1.0 - smoothstep(1.0 - alpha_feather, 1.0, edge);
	if (a < 0.5) { discard; }

	vec3 col = mix(base_color, tip_color, smoothstep(0.0, 1.0, UV.y));
	col *= tint;

	// contact shadow at the root, so the meadow grounds itself
	col *= mix(root_shadow, 1.0, smoothstep(0.0, 0.55, UV.y));

	// world-space mottling kills the "one flat green" read
	float n = texture(noise_tex, wpos_v.xz * 0.35).r;
	col *= 0.90 + 0.20 * n;

	// warm rim on the sunward tip
	col = mix(col, col * vec3(1.12, 1.06, 0.82), smoothstep(0.72, 1.0, UV.y) * 0.55);

	ALBEDO    = col;
	ALPHA     = a;
	ROUGHNESS = 0.88;
	SPECULAR  = 0.0;
	BACKLIGHT = tip_color * sss_amount * max(dot(NORMAL, -normalize(VIEW)), 0.0);
}
