shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 point;
varying vec3 face;
void vertex() {
	point = VERTEX;
	face = NORMAL;
}
void fragment() {
	vec2 board = vec2(point.x, point.z);
	if (abs(face.y) < 0.45) {
		board = vec2(abs(face.z) > abs(face.x) ? point.x : point.z, point.y);
	} else if (COLOR.g > 0.5) {
		board = board.yx;
	}
	vec2 uv = vec2(board.x * 0.58 + COLOR.r, board.y * 0.20 + COLOR.r * 0.46);
	float fibre = texture(grain, uv).r;
	vec3 honey = mix(vec3(0.15, 0.068, 0.034), vec3(0.38, 0.22, 0.105), COLOR.r * 0.52 + fibre * 0.76);
	float streak = smoothstep(0.19, 0.25, fibre);
	ALBEDO = mix(honey * (0.83 + 0.19 * streak), vec3(0.07, 0.082, 0.075), COLOR.b);
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(relief, uv).rg, 0.34 * (1.0 - COLOR.b));
	ROUGHNESS = mix(0.82, 0.52, COLOR.b);
}
#include "res://assets/materials/cel_light.gdshaderinc"
