shader_type spatial;
uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;
varying vec3 point;
void vertex() {
	point = VERTEX;
}
void fragment() {
	vec3 brush = texture(drybrush, vec2(point.x + 0.45 * point.z, point.y + 0.52 * point.z)).rgb;
	vec3 ash = mix(vec3(0.16, 0.19, 0.22), vec3(0.32, 0.33, 0.30), 0.64 * COLOR.r + 0.34 * brush.r);
	ALBEDO = mix(ash, vec3(0.057, 0.052, 0.049) * (0.76 + brush.r), COLOR.g);
	float clinker = smoothstep(0.44, 0.64, brush.b + brush.g * 0.36);
	EMISSION = COLOR.b * vec3(0.90, 0.12, 0.018) * (0.13 + clinker * 0.78);
	ROUGHNESS = mix(0.92, 0.66, COLOR.g);
}
#include "res://assets/materials/cel_light.gdshaderinc"
