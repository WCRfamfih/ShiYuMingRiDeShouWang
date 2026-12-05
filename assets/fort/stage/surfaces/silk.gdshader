shader_type spatial;
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float illumination : hint_range(0.0, 1.0) = 0.0;

float stroke(float distance_to_line, float width) {
	float aa = clamp(fwidth(distance_to_line), 0.001, 0.07);
	return 1.0 - smoothstep(width, width + aa, abs(distance_to_line));
}
void fragment() {
	float latitude = abs(UV.y - 0.5);
	float panel = cos(UV.x * 50.26548);
	float rib = pow(0.5 + 0.5 * panel, 8.0);
	float core = exp(-pow((UV.y - 0.53) * 3.7, 2.0)) * (0.82 - 0.24 * rib);
	float band = max(stroke(latitude - 0.266, 0.005), stroke(latitude - 0.338, 0.008));
	float wave = abs(fract(UV.x * 32.0) - 0.5) * 0.09;
	band = max(band, stroke(latitude - 0.279 - wave, 0.004));
	float weave = sin(UV.y * 465.0) * (1.0 - smoothstep(0.002, 0.008, fwidth(UV.y)));
	vec3 silk = mix(vec3(0.22, 0.011, 0.022), vec3(0.60, 0.036, 0.016), core) * (1.0 + 0.04 * weave);
	ALBEDO = mix(silk, vec3(0.63, 0.32, 0.087), band * 0.85);
	EMISSION = illumination * mix(vec3(0.08, 0.003, 0.006) + vec3(1.18, 0.22, 0.025) * pow(core, 1.7), vec3(0.42, 0.135, 0.021), band);
	NORMAL_MAP = texture(detail_normal, UV * vec2(3.0, 2.0)).rgb;
	NORMAL_MAP_DEPTH = 0.31;
	ROUGHNESS = 0.85;
}

#include "res://assets/materials/cel_light.gdshaderinc"
