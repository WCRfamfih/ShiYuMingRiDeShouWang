shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D timber : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 local;
void vertex() { local = VERTEX; }
void fragment() {
 vec2 uv = vec2(local.x + local.z, local.y) * vec2(1.2, 0.55);
 NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(detail_normal, uv).rg, 0.46);
 float grain = dot(texture(timber, uv).rgb, vec3(0.3,0.6,0.1));
 ALBEDO = mix(vec3(0.14, 0.027, 0.016), vec3(0.29, 0.055, 0.027), clamp(grain * 2.2, 0.0, 1.0));
 ROUGHNESS = 0.60 + 0.14 * grain;
}

#include "res://assets/materials/cel_light.gdshaderinc"
