shader_type spatial;
render_mode unshaded, cull_disabled;
varying float height;
varying float phase;

void vertex() {
	height = COLOR.g;
	phase = dot(MODEL_MATRIX[3].xz, vec2(2.7, 0.91)) + COLOR.r * 3.7;
	float wind = sin(TIME * 5.1 + phase + height * 4.0);
	VERTEX.x += height * height * (0.22 + 0.19 * wind);
	VERTEX.z += height * height * 0.15 * cos(TIME * 4.7 + phase);
	VERTEX.y += height * height * (0.14 + 0.13 * sin(TIME * 6.1 + phase));
}
void fragment() {
	float core = 1.0 - smoothstep(0.20, 0.76, height + 0.07 * sin(UV.x * 18.0 + TIME * 5.0 + phase));
	ALBEDO = mix(vec3(1.0, 0.14, 0.018), vec3(1.0, 0.78, 0.28), core);
	EMISSION = ALBEDO * (1.1 + 0.12 * sin(TIME * 5.7 + phase));
}
