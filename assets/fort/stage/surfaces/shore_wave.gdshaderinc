// Shared by the water mesh and the porous surfaces touched by it.
float shore_wave(vec2 xz, float amplitude, float time) {
	return amplitude * (sin(dot(xz, vec2(1.42, .87)) - time * 1.78)
		+ .44 * sin(dot(xz, vec2(-.93, 2.1)) - time * 1.29));
}
