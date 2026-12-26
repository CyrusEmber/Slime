// Three diffuse plateaus with soft transitions. Forward+ applies albedo
// after the lighting pass. Keep cloud shading in the fragment stage.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float wrapped = (facing + 0.18) / 1.18;
	float tone = 0.25 * smoothstep(-0.09, 0.09, wrapped)
			+ 0.34 * smoothstep(0.24, 0.43, wrapped)
			+ 0.41 * smoothstep(0.58, 0.77, wrapped);
	float transmitted = max(-facing, 0.0) * BACKLIGHT.r;
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (tone + transmitted) / PI;
}
