shader_type spatial;
render_mode cull_disabled;

uniform vec4 flame_color : source_color;
uniform float energy;
uniform float phase;
uniform float flicker;
uniform bool guard = false;
uniform sampler3D fire_noise : repeat_enable, filter_linear;
varying vec3 local_mm;

void vertex() {
	local_mm = VERTEX * 1000.0;
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	// Distance above the inclined face of the fractured sun, in mm.
	float relief = local_mm.z - 0.169 * local_mm.y;
	if (guard) { relief = abs(local_mm.z) * 0.80; }
	vec3 flow = local_mm * vec3(0.070, 0.026, 0.044);
	flow.y -= phase * 0.42;
	float ripple = texture(fire_noise, flow).r - 0.5;
	// Leave a bank of hot embers behind the moving, brighter tips.
	float heat = smoothstep(2.55, 4.45, relief + min(1.0, 5.0 * flicker) * ripple);
	vec3 fire = mix(vec3(0.10, 0.012, 0.0), vec3(0.84, 0.34, 0.05), heat);
	fire = mix(fire, vec3(1.52, 2.3, 2.5), smoothstep(0.62, 1.0, heat));
	ALBEDO = vec3(0.105, 0.008, 0.001);
	ROUGHNESS = 0.48;
	EMISSION = flame_color.rgb * fire * energy;
}
