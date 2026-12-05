shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D rock : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D strata : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;

varying vec3 point;
varying vec3 orientation;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	orientation = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 axes = abs(normalize(orientation));
	vec3 weights = axes * axes * axes * axes;
	weights /= max(0.001, weights.x + weights.y + weights.z);
	vec3 brush = texture(drybrush, point.zy * vec2(0.16, 0.23)).rgb * weights.x
		+ texture(drybrush, point.xz * vec2(0.15, 0.18)).rgb * weights.y
		+ texture(drybrush, point.xy * vec2(0.17, 0.22)).rgb * weights.z;
	vec2 plane = axes.y > max(axes.x, axes.z) ? point.xz : (axes.x > axes.z ? point.zy : point.xy);
	vec2 uv = plane * 0.30;
	float mineral = texture(rock, uv, 1.0).g;
	float ledge = smoothstep(0.28, 0.52, orientation.y + (brush.r - 0.47) * 0.45);
	float wash = smoothstep(0.31, 0.62, brush.r * 0.86 + mineral * 0.40);
	vec3 slate = mix(vec3(0.13, 0.17, 0.23), vec3(0.34, 0.38, 0.36), ledge * 0.47 + wash * 0.53);
	ALBEDO = COLOR.rgb * (slate + brush.g * vec3(0.038, 0.049, 0.045));
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(strata, uv, 1.25).rg, 0.28);
	ROUGHNESS = 0.91;
}

#include "res://assets/materials/cel_light.gdshaderinc"
