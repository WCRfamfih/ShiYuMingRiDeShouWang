shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"

uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;
uniform sampler2D granite : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 stone_dark : source_color = vec4(0.32, 0.35, 0.34, 1.0);
uniform vec4 stone_light : source_color = vec4(0.65, 0.64, 0.57, 1.0);
uniform vec4 mortar : source_color = vec4(0.23, 0.24, 0.21, 1.0);
uniform float normal_strength : hint_range(0.0, 2.0) = 1.22;

instance uniform float site_age = 0.0;
varying vec2 paving_xz;
varying float height_in_course;
varying float face_up;

void vertex() {
	paving_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	height_in_course = VERTEX.y;
	face_up = NORMAL.y;
}

void fragment() {
	vec3 strokes = texture(drybrush, UV * vec2(0.71, 1.03)).rgb;
	float mineral = texture(granite, UV, 1.6).g;
	float weather = strokes.r;
	float tone = 0.25 + 0.46 * COLOR.r + (strokes.r - 0.46) * 0.34 + (mineral - 0.2) * 0.23;
	vec3 stone = mix(stone_dark.rgb, stone_light.rgb, tone);
	stone *= mix(vec3(0.89, 0.97, 1.05), vec3(1.07, 1.0, 0.88), COLOR.b);
	stone += vec3(0.027, 0.024, 0.017) * strokes.g;
	// Dirt collects below the exposed bevel. The top and the vertical cut
	// keep their own lighting as the sun changes between timelines.
	float worn_edge = smoothstep(0.002, 0.018, height_in_course + (weather - 0.18) * 0.012);
	float dressed_end = 1.0 - smoothstep(0.25, 0.65, face_up);
	float cavity = mix(mix(0.48, 1.0, worn_edge), 0.72, dressed_end);
	ALBEDO = mix(mortar.rgb * (0.82 + mineral * 0.52), stone * cavity, COLOR.g);
	if (site_age > 0.0) {
		float patch = texture(drybrush, paving_xz * 0.073).r;
		float seam = 1.0 - COLOR.g * mix(0.28, 1.0, worn_edge);
		float damp = smoothstep(0.37, 0.62, patch + 0.21 * (weather - 0.45));
		ALBEDO = mix(ALBEDO, vec3(0.086, 0.109, 0.070), damp * (0.18 + 0.67 * seam));
		float infill = smoothstep(0.79, 0.88, COLOR.r) * smoothstep(0.45, 0.62, patch);
		ALBEDO = mix(ALBEDO, vec3(0.37, 0.376, 0.338), infill * COLOR.g * 0.48);
	}
	NORMAL = projected_normal(VERTEX, NORMAL, UV, texture(relief, UV, 1.8).rg, mix(0.23, normal_strength * 0.68, COLOR.g));
	ROUGHNESS = mix(0.96, clamp(0.91 - mineral * 0.24 + COLOR.b * 0.045, 0.69, 0.95), COLOR.g);
	AO = mix(0.58, mix(0.67, 1.0, worn_edge), COLOR.g);
}

#include "res://assets/materials/cel_light.gdshaderinc"
