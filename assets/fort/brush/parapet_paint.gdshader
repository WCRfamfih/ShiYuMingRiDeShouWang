shader_type spatial;
uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;
varying vec3 point;
varying vec3 face;
void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}
void fragment() {
	vec3 axis = abs(face);
	vec2 plane = axis.y > max(axis.x, axis.z) ? point.xz : (axis.x > axis.z ? point.zy : point.xy);
	vec3 brush = texture(drybrush, plane * vec2(0.45, 0.70)).rgb;
	float wash = smoothstep(0.34, 0.67, brush.r + 0.10 * brush.b);
	vec3 plaster = mix(vec3(0.47, 0.48, 0.43), vec3(0.73, 0.71, 0.60), 0.18 + wash * 0.66);
	vec3 cut = mix(vec3(0.19, 0.23, 0.24), vec3(0.35, 0.38, 0.35), COLOR.r * 0.54 + brush.r * 0.48);
	cut += vec3(0.055, 0.049, 0.034) * (COLOR.b + brush.g);
	ALBEDO = mix(cut, plaster, COLOR.g);
	ROUGHNESS = mix(0.81, 0.93, COLOR.g);
}
#include "res://assets/materials/cel_light.gdshaderinc"
