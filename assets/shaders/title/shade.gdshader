shader_type canvas_item;
void fragment() {
	vec2 xy = UV - vec2(.61,.45);
	float edge = pow(dot(xy,xy),1.5);
	float shade = (1.-smoothstep(.21,.46,UV.x))*.74;
	COLOR = vec4(.009,.039,.092,clamp(edge*.67+shade,.0,.89));
}
