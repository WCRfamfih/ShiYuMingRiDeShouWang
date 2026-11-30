shader_type spatial;

void fragment() {
	vec2 p = UV;
	float flow = sin(p.x * 56.0 + p.y * 31.0 + sin(p.y * 58.0) * 0.58 - TIME * 0.73);
	float ripples = sin((p.x - p.y) * 91.0 + TIME * 0.5);
	float shine = smoothstep(0.87, 1.0, flow) * (0.18 + max(ripples, 0.0) * 0.82);
	ALBEDO = mix(vec3(0.048, 0.114, 0.098), vec3(0.19, 0.31, 0.24), shine * 0.16);
	ROUGHNESS = 0.68;
	SPECULAR = 0.33;
}
