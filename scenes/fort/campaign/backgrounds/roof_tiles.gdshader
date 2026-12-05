shader_type spatial;
render_mode cull_disabled;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D grain_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 local;
varying vec3 world;
void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 uv = local.xz;
	float mineral = texture(grain_map, uv*1.2).r;
	vec2 course = floor(vec2(uv.x/0.19, abs(uv.y)/0.26));
	float fired = fract(sin(dot(course,vec2(12.57,64.19))) * 2397.5);
	float patina = texture(grain_map, world.xz*.28).g;
	float roll = cos(uv.x/0.19*6.283);
	vec3 clay = mix(vec3(.023,.031,.036), vec3(.093,.111,.104), fired*0.31 + mineral*.61 + .1);
	float lip = smoothstep(.02, .16, fract(abs(uv.y)/.26));
	// A broken glaze stroke follows the crown of each fired tile.
	float glaze = smoothstep(0.47, 0.77, roll + patina * 0.54) * lip;
	ALBEDO = clay * (0.71 + patina * 0.24) * (0.74 + 0.26 * lip)
		+ vec3(0.038, 0.056, 0.061) * glaze;
	ROUGHNESS = clamp(.76 + fired*.13 - patina*.24, .52, .94);
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(normal_map, uv*1.2).rg, 0.22);
}

#include "res://assets/materials/cel_light.gdshaderinc"
