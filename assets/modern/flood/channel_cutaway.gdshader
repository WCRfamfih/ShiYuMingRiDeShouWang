shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled;

void fragment() {
	float depth = smoothstep(0.015, 0.94, UV.y);
	float surface_glint = (1.0 - smoothstep(0.025, 0.12, UV.y))
		* (0.7 + 0.3 * sin(UV.x * 70.0 + TIME * 1.1));
	ALBEDO = mix(vec3(0.30, 0.56, 0.52), vec3(0.055, 0.185, 0.202), depth) + 0.13 * surface_glint;
	ALPHA = mix(0.82, 0.93, depth);
}
