shader_type spatial;
varying vec2 water_position;
void vertex() {
	water_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}
void fragment() {
	vec2 water = water_position;
	float swell = sin(water.y * 3.5 + sin(water.x * 0.65) + TIME * 0.38);
	float ripple = sin(water.y * 11.0 + 1.8 * sin(water.x * 1.25 - TIME * 0.35) + swell + TIME * 0.6);
	float crest = smoothstep(0.78, 1.0, ripple) * smoothstep(-0.3, 0.8, swell);
	ALBEDO = mix(vec3(0.046, 0.092, 0.095), vec3(0.105, 0.17, 0.165), crest);
	NORMAL_MAP = vec3(0.5 + 0.022 * swell, 0.5 + 0.09 * ripple, 1.0);
	ROUGHNESS = 0.34;
}
