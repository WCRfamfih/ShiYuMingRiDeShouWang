shader_type spatial;
uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;
varying vec3 point;

void vertex() {
	point = VERTEX;
}

void fragment() {
	vec3 strokes = texture(drybrush, point.xz * vec2(0.95, 1.75)).rgb;
	float cap = sin(UV.x * PI);
	float glaze = smoothstep(0.72, 0.91, cap + 0.25 * (strokes.r - 0.5));
	float edge = smoothstep(0.82, 0.98, UV.y) * (0.4 + 0.6 * strokes.b);
	vec3 fired = mix(vec3(0.054, 0.070, 0.081), vec3(0.135, 0.155, 0.148), COLOR.r);
	ALBEDO = (fired * (0.82 + 0.36 * strokes.r) + glaze * vec3(0.027, 0.040, 0.052)
		+ edge * vec3(0.047, 0.048, 0.043)) * mix(0.57, 1.0, COLOR.g);
	ROUGHNESS = mix(0.91, 0.65, glaze);
}

#include "res://assets/materials/cel_light.gdshaderinc"
