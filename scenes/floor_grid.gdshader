shader_type spatial;
render_mode specular_disabled;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 cell = abs(fract(world_xz + 0.5) - 0.5);
	vec2 aa = max(fwidth(world_xz), vec2(0.001));
	vec2 lines = 1.0 - smoothstep(aa * 0.35, aa * 1.2, cell);
	vec3 base = vec3(0.30, 0.34, 0.38);
	float alternate = mod(floor(world_xz.x) + floor(world_xz.y), 2.0);
	ALBEDO = base + alternate * 0.012 - max(lines.x, lines.y) * 0.032;
	ROUGHNESS = 1.0;
}
