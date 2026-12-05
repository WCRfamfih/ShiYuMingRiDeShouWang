shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec4 finish_color : source_color = vec4(0.8, 0.8, 0.8, 1.0);
uniform float surface_roughness : hint_range(0.0, 1.0) = 0.8;
uniform float variation : hint_range(0.0, 0.25) = 0.04;
uniform vec3 grain_scale = vec3(32.0);

uniform float normal_strength : hint_range(0.0, 1.0) = 0.34;
varying vec3 surface_position;
varying vec3 local_position;
varying vec3 local_normal;

float cell_hash(vec3 cell) {
	return fract(sin(dot(cell, vec3(47.1, 91.7, 13.3))) * 43758.5453);
}

float grain(vec3 point) {
	vec3 cell = floor(point);
	vec3 frac = fract(point);
	frac = frac * frac * (3.0 - 2.0 * frac);
	float front = mix(
		mix(cell_hash(cell), cell_hash(cell + vec3(1.0, 0.0, 0.0)), frac.x),
		mix(cell_hash(cell + vec3(0.0, 1.0, 0.0)), cell_hash(cell + vec3(1.0, 1.0, 0.0)), frac.x),
		frac.y
	);
	float back = mix(
		mix(cell_hash(cell + vec3(0.0, 0.0, 1.0)), cell_hash(cell + vec3(1.0, 0.0, 1.0)), frac.x),
		mix(cell_hash(cell + vec3(0.0, 1.0, 1.0)), cell_hash(cell + vec3(1.0, 1.0, 1.0)), frac.x),
		frac.y
	);
	return mix(front, back, frac.z);
}

void vertex() {
	local_position = VERTEX;
	local_normal = NORMAL;
	surface_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 axis = abs(local_normal);
	vec2 uv = axis.y > max(axis.x, axis.z) ? local_position.zx : (axis.x > axis.z ? local_position.zy : local_position.xy);
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(detail_normal, uv).rg, normal_strength);
	float fleck = grain(surface_position * grain_scale) - 0.5;
	float cloud = grain(surface_position * 2.9) - 0.5;
	ALBEDO = finish_color.rgb * (1.0 + variation * (fleck + 0.8 * cloud));
	ROUGHNESS = clamp(surface_roughness + fleck * 0.13, 0.0, 1.0);
}

#include "res://assets/materials/cel_light.gdshaderinc"
