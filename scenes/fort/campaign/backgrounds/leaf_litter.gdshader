shader_type spatial;
render_mode cull_disabled;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 leaf_position;
varying vec3 leaf_normal;
uniform float roughness : hint_range(0.0, 1.0) = 0.67;
varying float canopy_height;
void vertex() {
	canopy_height = VERTEX.y;
	leaf_position = VERTEX;
	leaf_normal = NORMAL;
}
void fragment() {
	// Preserve the painted value groups on each spray while the physical lights
	// pick out curved leaf ridges and the more translucent tips.
	float crown = smoothstep(0.8, 3.0, canopy_height);
	ALBEDO = COLOR.rgb * mix(vec3(0.60, 0.74, 0.72), vec3(0.91, 0.94, 0.82), crown);
	vec3 axis = abs(leaf_normal);
	vec2 uv = axis.y > max(axis.x, axis.z) ? leaf_position.xz : (axis.x > axis.z ? leaf_position.zy : leaf_position.xy);
	uv *= 2.4;
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(detail_normal, uv).rg, 0.25);
	BACKLIGHT = COLOR.rgb * vec3(0.24, 0.34, 0.12);
	ROUGHNESS = roughness;
	SPECULAR = 0.23;
}
