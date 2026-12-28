shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://assets/shaders/dragon_pose.gdshaderinc"

instance uniform float phase = 0.0;
instance uniform float strength = 1.0;
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;

void vertex() {
	VERTEX = pose_at(VERTEX_ID, phase);
}

void fragment() {
	float age = UV.y;
	float t = phase - age/3.0;
	float pulse = max(0.0,sin(t*18.84956-1.35)) *
		clamp(5.0*(0.52+cos(t*6.283185-2.1)),0.0,1.0);
	vec2 p = vec2(UV.x*1.45,age*0.85-phase*3.0);
	float coarse = texture(noise_map,p).r;
	float detail = texture(noise_map,p*vec2(4.0,2.0)+vec2(coarse*0.18,0.0)).r;
	float field = 0.65*coarse+0.35*detail;
	float fire = smoothstep(0.23,0.68,field-age/(0.055+pulse*0.62));
	float smoke = smoothstep(0.26,0.69,field-age*0.23);
	float edge = smoothstep(0.0,0.075,min(UV.x,1.0-UV.x));
	float spark = smoothstep(0.84,0.96,texture(noise_map,p*vec2(42.0,13.0)).r);
	vec3 flame = mix(vec3(1.6,0.055,0.002),vec3(6.0,1.95,0.055),fire*fire);
	ALBEDO = mix(vec3(0.045,0.041,0.048),flame,max(fire,spark));
	ALPHA = strength * edge * (1.0-age) * max(max(fire,spark),smoke*(0.43+0.56*pulse));
}
