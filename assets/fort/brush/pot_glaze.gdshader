shader_type spatial;
uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;
varying vec3 point;
void vertex() {
	point = VERTEX;
}
void fragment() {
	vec2 uv = vec2(atan(point.z, point.x) / TAU, point.y * 2.8);
	vec3 marks = texture(drybrush, uv).rgb;
	float slip = smoothstep(0.36, 0.62, marks.r);
	vec3 ochre = mix(vec3(0.24, 0.082, 0.044), vec3(0.45, 0.20, 0.10), slip * 0.56);
	float band = 1.0 - smoothstep(0.0015, 0.004 + fwidth(point.y), abs(point.y - 0.282 + marks.r * 0.003));
	ochre = mix(ochre, vec3(0.58, 0.39, 0.21), band * 0.76);
	vec3 rim = mix(vec3(0.055, 0.10, 0.10), vec3(0.16, 0.21, 0.18), marks.r);
	ALBEDO = mix(mix(ochre, rim, COLOR.r), vec3(0.073, 0.057, 0.033) * (0.7 + marks.b), COLOR.g);
	ROUGHNESS = mix(0.83, 0.42, COLOR.r);
}
#include "res://assets/materials/cel_light.gdshaderinc"
