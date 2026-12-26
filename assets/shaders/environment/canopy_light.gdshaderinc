// Soft three-step diffuse for foliage. Forward+ applies albedo once.
void light() {
	float visibility = LIGHT_IS_DIRECTIONAL ? step(0.5, ATTENUATION) : ATTENUATION;
	float f = dot(NORMAL, LIGHT) + visibility - 1.0;
	float band = 0.255 / 6.0;
	float tone = smoothstep(0.0, band, f);
	tone += smoothstep(1.0 / 3.0 - band, 1.0 / 3.0 + band, f);
	tone += smoothstep(2.0 / 3.0 - band, 2.0 / 3.0 + band, f);
	DIFFUSE_LIGHT = max(DIFFUSE_LIGHT, LIGHT_COLOR * tone / (3.0 * PI));
}
