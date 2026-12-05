shader_type spatial;
render_mode cull_disabled;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D weave : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D brush : repeat_enable, filter_linear_mipmap_anisotropic;
void vertex() {
	float loose = smoothstep(0.31, 0.98, UV.y);
	VERTEX.z += loose * (0.019 * sin(1.14 * TIME + VERTEX.x * 3.1) + 0.011 * sin(1.68 * TIME - VERTEX.x * 1.9));
}
void fragment() {
	vec2 field = vec2(UV.x * 5.0, UV.y * 6.0);
	field.x += mod(floor(field.y), 2.0) * 0.5;
	vec2 cell = fract(field) - 0.5;
	float radius = length(cell);
	float stroke = texture(brush,UV*vec2(3.7,4.1)).r;
	float petal = 0.141 + 0.057*cos(6.0*atan(cell.y,cell.x+0.00001));
	float dye = 1.-smoothstep(petal-.018,petal+.025,radius+(stroke-.5)*.06);
	dye *= smoothstep(.047,.075,radius)*step(.37,UV.y)*step(UV.y,.867);
	float selvedge = min(abs(UV.y-.905),abs(UV.y-.942));
	dye = max(dye,1.-smoothstep(.005,.012,selvedge));
	ALBEDO = mix(vec3(.019,.063,.096)*(0.76+.55*stroke),vec3(.55,.61,.55),.88*dye);
	NORMAL = projected_normal(VERTEX, NORMAL, UV, texture(weave,UV*vec2(3.5,4.5)).rg,.28);
	ROUGHNESS = .94;
}
#include "res://assets/materials/cel_light.gdshaderinc"
