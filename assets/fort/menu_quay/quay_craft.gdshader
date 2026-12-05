shader_type spatial;
render_mode cull_disabled;
#include "res://assets/materials/projected_normal.gdshaderinc"

uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 grain_scale = vec2(1.0);
uniform float grain_contrast = 0.25;
uniform float bump = 0.38;
uniform float roughness = 0.81;
#include "res://assets/fort/stage/surfaces/shore_wave.gdshaderinc"
#include "res://assets/fort/stage/surfaces/skiff_wave.gdshaderinc"
uniform bool tied_to_skiff = false;
uniform bool loose_net = false;

void vertex() {
	if (tied_to_skiff) {
		float scale_x = length(MODEL_MATRIX[0].xyz);
		vec3 swell = skiff_swell(MODEL_MATRIX[3].xz, MODEL_MATRIX[0].xz / scale_x, scale_x, .049, TIME);
		vec3 drifting = skiff_attitude(swell) * VERTEX + vec3(0., swell.z / scale_x, 0.);
		VERTEX = mix(VERTEX, drifting, COLOR.a);
	}
	if (loose_net) {
		// The headrope stays tied to the pole. Only the belly and leadline stir.
		float loose = smoothstep(0.05, 0.77, 1.46 + VERTEX.x * 0.052 - VERTEX.y);
		VERTEX.z += loose * (0.022 * sin(TIME * 1.14 + VERTEX.x * 3.1) + 0.012 * sin(TIME * 1.68 - VERTEX.x * 1.9));
	}
}
void fragment() {
	vec2 uv = UV * grain_scale;
	float stroke = texture(grain, uv).r;
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2)) * (1.0 + (stroke - 0.42) * grain_contrast);
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(relief, uv).rg, bump);
	ROUGHNESS = roughness;
}
#include "res://assets/materials/cel_light.gdshaderinc"
