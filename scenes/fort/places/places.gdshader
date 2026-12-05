shader_type spatial;
render_mode cull_disabled;
#include "res://assets/fort/stage/surfaces/shore_wave.gdshaderinc"
#include "res://assets/fort/stage/surfaces/skiff_wave.gdshaderinc"
uniform sampler2D brush : repeat_enable, filter_linear_mipmap;
uniform sampler2D surface_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float relief = 0.0;
uniform vec2 grain_scale = vec2(1.0);
instance uniform float lamp_glow = 0.0;
instance uniform bool duty_cloth = false;
instance uniform float site_age = 0.0;
instance uniform bool afloat = false;
instance uniform float boat_wave_amplitude = 0.049;
uniform bool dyed_fabric = false;
uniform bool garden_leaves = false;
uniform bool lantern_silk = false;
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
	if (afloat) {
		float hull_scale = length(MODEL_MATRIX[0].xyz);
		vec3 swell = skiff_swell(MODEL_MATRIX[3].xz, MODEL_MATRIX[0].xz / hull_scale,
			hull_scale, boat_wave_amplitude, TIME);
		mat3 attitude = skiff_attitude(swell);
		VERTEX = attitude * VERTEX;
		VERTEX.y += swell.z / hull_scale;
		NORMAL = attitude * NORMAL;
		TANGENT = attitude * TANGENT;
		BINORMAL = attitude * BINORMAL;
	}
	if (duty_cloth) {
		float loose = clamp((2.72 - local_pos.y) / 1.60, 0.0, 1.0);
		float phase = TIME * 1.66 + MODEL_MATRIX[3].x * 0.8 + local_pos.x * 3.1;
		VERTEX.z += loose * (0.089 * sin(phase + loose) + 0.024 * sin(phase * 1.73));
	}
	if (garden_leaves) {
		float wind = sin(TIME * 1.9 + MODEL_MATRIX[3].x + VERTEX.z * 2.4 + VERTEX.x * 1.8);
		VERTEX.xz += vec2(0.028, 0.019) * UV.x * wind;
	}
	if (dyed_fabric) {
		float phase = MODEL_MATRIX[3].x * 1.47 + VERTEX.x * 1.68;
		VERTEX.z += UV.y * UV.y * (0.045 * sin(TIME * 1.57 + phase) + 0.018 * sin(TIME * 2.23 + phase * 1.61));
	}
}

void fragment() {
	vec2 grain_uv = vec2(local_pos.x * 0.41 + local_pos.z * 0.34, local_pos.y * 0.55 + local_pos.z * 0.21);
	float stroke = texture(brush, grain_uv).r;
	vec3 painted = COLOR.rgb * (0.89 + 0.19 * stroke);
	if (dyed_fabric) {
		// A small woven selvedge reads as a sewn hem even on plain household linen.
		float edge = max(fwidth(UV.y), 0.002);
		float hem = min(abs(UV.y - 0.90), abs(UV.y - 0.927));
		float line = 1.0 - smoothstep(0.005, 0.005 + edge, hem);
		painted = mix(painted, vec3(0.73, 0.75, 0.66), line * 0.52);
	}
	if (site_age > 0.0) {
		float wear = smoothstep(0.28, 0.75, stroke) * 0.52;
		float grey = dot(painted, vec3(0.27, 0.60, 0.13));
		painted = mix(painted, vec3(grey * 1.03, grey * 1.04, grey), 0.46);
		painted = mix(painted, vec3(0.64, 0.63, 0.55), wear * (0.40 + 0.60 * smoothstep(0.35, 1.9, local_pos.y)));
	}
	ALBEDO = OUTPUT_IS_SRGB ? painted : pow(max(painted, vec3(0.0)), vec3(2.2));
	if (relief > 0.0) {
		NORMAL_MAP = texture(surface_normal, UV * grain_scale).rgb;
		NORMAL_MAP_DEPTH = relief;
	}
	ROUGHNESS = dyed_fabric ? 0.97 : 0.81;
	if (lantern_silk) {
		EMISSION = lamp_glow * ALBEDO * vec3(0.48, 0.28, 0.12);
	}
}
#include "res://assets/materials/cel_light.gdshaderinc"
