shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D grain_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 point;
void vertex() {
	point = VERTEX;
}
void fragment() {
	vec2 uv = vec2((point.x+point.z)*3.4, point.y*.48);
	float groove = texture(grain_map,uv).r;
	float lichen = smoothstep(.15,.4, texture(grain_map,point.xy*.72).g);
	vec3 bark = mix(vec3(.052,.038,.026),vec3(.17,.125,.081),clamp(groove*1.7,0.0,1.0));
	ALBEDO = mix(bark,vec3(.16,.163,.103),lichen*.27);
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(relief, uv).rg, 0.47);
	ROUGHNESS = .89;
}

#include "res://assets/materials/cel_light.gdshaderinc"
