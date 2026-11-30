shader_type spatial;
uniform sampler2D timber : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 local;
void vertex() { local = VERTEX; }
void fragment() {
 float grain = dot(texture(timber, vec2(local.x + local.z, local.y) * vec2(1.2, 0.55)).rgb, vec3(0.3,0.6,0.1));
 ALBEDO = mix(vec3(0.14, 0.027, 0.016), vec3(0.29, 0.055, 0.027), clamp(grain * 2.2, 0.0, 1.0));
 ROUGHNESS = 0.60 + 0.14 * grain;
}
