shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D granite : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 pos;
varying vec3 orientation;
varying float tint;
varying float block_tone;
void vertex() {
	block_tone = mix(0.67, 1.0, COLOR.r);
	pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	orientation = MODEL_NORMAL_MATRIX * NORMAL;
	tint = fract(sin(dot(MODEL_MATRIX[3].xyz, vec3(12.8, 53.3, 18.4))) * 9368.31);
}
void fragment() {
	vec3 weights = abs(normalize(orientation));
	vec2 uv = weights.z > max(weights.y, weights.x) ? pos.xy : (weights.y > weights.x ? pos.xz : pos.zy);
	uv = uv * 0.76 + tint * 0.17;
	float mineral = dot(texture(granite, uv).rgb, vec3(0.23, 0.62, 0.15));
	ALBEDO = mix(vec3(0.15, 0.16, 0.155), vec3(0.47, 0.45, 0.39), clamp(mineral * 1.6, 0.0, 1.0)) * mix(0.83, 1.13, tint);
	ALBEDO *= block_tone;
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(relief, uv).rg, 0.30);
	ROUGHNESS = 0.90;
}

#include "res://assets/materials/cel_light.gdshaderinc"
