shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
#include "res://scenes/fort/campaign/backgrounds/shore_wetting.gdshaderinc"

uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;
uniform sampler2D granite : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 light_stone : source_color = vec4(0.62, 0.61, 0.55, 1.0);
uniform vec4 dark_stone : source_color = vec4(0.31, 0.335, 0.325, 1.0);
uniform vec4 joint_color : source_color = vec4(0.30, 0.30, 0.27, 1.0);

instance uniform float site_age = 0.0;
varying vec3 point;
varying vec3 face;
varying vec3 world;

void vertex() {
	point = VERTEX;
	face = NORMAL;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 axis = abs(face);
	vec2 plane = axis.y > max(axis.x, axis.z) ? point.xz : (axis.x > axis.z ? point.zy : point.xy);
	vec2 uv = plane * vec2(0.72, 0.98) + vec2(COLOR.b, COLOR.r);
	float grain = dot(texture(granite, uv).rgb, vec3(0.26, 0.60, 0.14));
	vec3 marks = texture(drybrush, uv * vec2(0.56, 0.87)).rgb;
	float tone = 0.2 + COLOR.r * 0.54 + (marks.r - 0.46) * 0.36 + (marks.b - 0.44) * 0.13 + grain * 0.20;
	vec3 stone = mix(dark_stone.rgb, light_stone.rgb, tone);
	stone *= mix(vec3(0.90, 0.98, 1.06), vec3(1.06, 1.0, 0.91), COLOR.b);
	stone += marks.g * vec3(0.025, 0.023, 0.017);
	ALBEDO = mix(joint_color.rgb * (0.78 + grain * 0.64), stone, COLOR.g);
	if (site_age > 0.0) {
		vec2 course = vec2(world.x + world.z, world.y);
		float run = texture(drybrush, course * vec2(0.19, 0.064)).r;
		float deposit = smoothstep(0.42, 0.67, run + 0.20 * (marks.r - 0.5));
		float joint = mix(1.0, 0.33, COLOR.g);
		ALBEDO = mix(ALBEDO, vec3(0.080, 0.099, 0.075), deposit * joint * 0.78);
		float lime = smoothstep(0.68, 0.84, COLOR.b) * (1.0 - deposit);
		ALBEDO = mix(ALBEDO, vec3(0.356, 0.347, 0.302), 0.39 * lime * COLOR.g);
	}
	AO = mix(0.66, 1.0, COLOR.g);
	ROUGHNESS = mix(0.97, clamp(0.91 - grain * 0.20, 0.73, 0.93), COLOR.g);
	NORMAL = projected_normal(VERTEX, NORMAL, uv, texture(relief, uv, 1.5).rg, mix(0.28, 0.97, COLOR.g));
	wet_contact(world, 0.84, 1.0 - COLOR.g, ALBEDO, ROUGHNESS);
}

#include "res://assets/materials/cel_light.gdshaderinc"
