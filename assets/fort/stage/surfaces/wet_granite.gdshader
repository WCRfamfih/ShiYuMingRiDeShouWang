shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 p;
varying vec3 face;
void vertex() {
	p = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment() {
	vec3 n = abs(normalize(face));
	vec2 uv = n.y > max(n.x,n.z) ? p.xz : (n.x > n.z ? p.zy : p.xy);
	float fleck = dot(texture(stone,uv*.91).rgb,vec3(.24,.62,.14));
	float moss = smoothstep(.12,.39,texture(stone,uv*.31+vec2(.24,.58)).g) * n.y;
	vec3 rock = mix(vec3(.022,.034,.038),vec3(.109,.139,.133),clamp(fleck*1.85,0.,1.));
	ALBEDO = mix(rock,vec3(.095,.116,.066),moss*.54);
	ROUGHNESS = mix(.43,.82,moss);
	NORMAL = projected_normal(VERTEX, NORMAL, uv*.91, texture(grain_normal, uv*.91).rg, 0.48);
}

#include "res://assets/materials/cel_light.gdshaderinc"
