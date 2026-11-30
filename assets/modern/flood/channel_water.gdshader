shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 deep_tint : source_color = vec4(0.04, 0.20, 0.22, 1.0);
uniform vec4 edge_tint : source_color = vec4(0.28, 0.54, 0.51, 1.0);
uniform vec2 pool_size = vec2(5.2, 6.7);

varying vec2 basin_position;

void vertex() {
	basin_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 p = basin_position;
	float crest = sin(dot(p, vec2(3.2, 8.6)) + TIME * 0.92)
		+ 0.54 * sin(dot(p, vec2(-5.1, 11.3)) - TIME * 0.71)
		+ 0.24 * sin(dot(p, vec2(11.4, 7.1)) + TIME * 1.21);
	float shine = smoothstep(1.23, 1.66, crest);
	vec2 distance_to_edge = min(UV, 1.0 - UV) * pool_size;
	float shore = 1.0 - smoothstep(0.035, 0.22, min(distance_to_edge.x, distance_to_edge.y));
	float ripple = 0.5 + 0.5 * sin(dot(p, vec2(1.35, -0.93)) + 0.46 * crest + TIME * 0.29);
	ALBEDO = mix(deep_tint.rgb, edge_tint.rgb, 0.16 + 0.15 * ripple + 0.24 * shore + 0.11 * shine);
	NORMAL_MAP = vec3(
		0.5 + 0.07 * cos(p.x * 5.6 + p.y * 3.9 + TIME * 1.1),
		0.5 + 0.10 * cos(p.y * 6.1 - p.x * 2.1 - TIME * 0.82),
		1.0
	);
	ROUGHNESS = mix(0.44, 0.20, shine);
	SPECULAR = 0.48;
	ALPHA = 0.89 + 0.08 * shore;
}
