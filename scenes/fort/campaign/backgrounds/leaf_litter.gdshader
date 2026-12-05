shader_type spatial;
render_mode cull_disabled;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 leaf_position;
varying vec3 leaf_normal;
uniform float roughness : hint_range(0.0, 1.0) = 0.67;
varying float canopy_height;
varying vec3 spray_normal;
void vertex() {
	canopy_height = VERTEX.y;
	leaf_position = VERTEX;
	leaf_normal = NORMAL;
	// Shape the lighting over the whole crown. The leaf ridges and serrated
	// silhouette still read separately close to the camera.
	vec3 crown_axis = vec3(VERTEX.x * 0.68, (VERTEX.y - 2.06) * 1.15 + 0.32, VERTEX.z * 0.82);
	crown_axis.xz += 0.21 * sin(VERTEX.zx * 3.25 + VERTEX.y * 2.1);
	spray_normal = normalize((VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * normalize(crown_axis), 0.0)).xyz);
	vec3 anchor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float breeze = sin(TIME * 1.6 + dot(anchor.xz, vec2(0.83, 0.54)));
	float height = max(canopy_height, 0.0);
	VERTEX.xz += vec2(0.017, 0.011) * min(height, 3.0) * breeze;
}
void fragment() {
	// Preserve the painted value groups on each spray while the physical lights
	// pick out curved leaf ridges and the more translucent tips.
	float crown = smoothstep(0.8, 3.0, canopy_height);
	// Group the little leaves into stable sprays with blue-green undersides
	// and a smaller area of yellow-green tips.
	float cluster = sin(leaf_position.x * 4.2 + leaf_position.y * 3.4)
		* cos(leaf_position.z * 3.7 - leaf_position.y * 2.1);
	float exposed = smoothstep(0.46, 0.62, crown * 0.72 + cluster * 0.24 + leaf_normal.y * 0.14);
	ALBEDO = COLOR.rgb * mix(vec3(0.40, 0.68, 0.70), vec3(1.25, 1.12, 0.68), exposed);
	vec3 axis = abs(leaf_normal);
	vec2 uv = axis.y > max(axis.x, axis.z) ? leaf_position.xz : (axis.x > axis.z ? leaf_position.zy : leaf_position.xy);
	uv *= 2.4;
	vec3 grouped = normalize(mix(NORMAL, spray_normal, 0.69 * smoothstep(1.0, 1.5, canopy_height)));
	NORMAL = projected_normal(VERTEX, grouped, uv, texture(detail_normal, uv).rg, 0.17);
	ROUGHNESS = roughness;
	SPECULAR = 0.23;
}

#define THIN_FOLIAGE
#include "res://assets/materials/cel_light.gdshaderinc"
