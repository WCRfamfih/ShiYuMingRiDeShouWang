shader_type spatial;
render_mode cull_disabled, world_vertex_coords;
varying vec3 sward_normal;
void vertex() {
	vec3 world = VERTEX;
	float gust = sin(dot(world.xz,vec2(.64,.38)) + TIME*1.51);
	float ripple = sin(world.x*2.3 - world.z + TIME*2.4);
	vec2 wind = vec2(.038,.025)*(gust+.26*ripple)*UV.y*UV.y;
	VERTEX.xz += wind;
	sward_normal = normalize((VIEW_MATRIX * vec4(normalize(NORMAL + vec3(0.0,.95,0.0)),0.0)).xyz);
}
void fragment() {
	ALBEDO = pow(max(COLOR.rgb,vec3(0.0)),vec3(2.2));
	NORMAL = normalize(sward_normal);
	ROUGHNESS = .91;
	SPECULAR = .16;
}
#include "res://assets/materials/cel_light.gdshaderinc"
