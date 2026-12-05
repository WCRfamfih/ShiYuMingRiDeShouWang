shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_inverted, depth_draw_never, fog_disabled;

#include "character_billboard.gdshaderinc"

uniform sampler2D character_texture : filter_linear, repeat_disable;
uniform float alpha_cutoff = 0.35;

void vertex() {
	MODELVIEW_MATRIX = character_billboard(MODEL_MATRIX, VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX);
	// Exclude the character's own depth, including on nearly coplanar pixels.
	MODELVIEW_MATRIX[3].z += 0.006;
}

void fragment() {
	vec2 pixel = fwidth(UV);
	float body = texture(character_texture, UV).a * COLOR.a;
	if (body < alpha_cutoff) {
		discard;
	}
	float inner = 1.0;
	float outer = 1.0;
	for (int i = 0; i < 8; i++) {
		float angle = float(i) * TAU / 8.0;
		vec2 step_uv = pixel * vec2(cos(angle), sin(angle));
		inner = min(inner, texture(character_texture, UV + step_uv * 1.45).a);
		outer = min(outer, texture(character_texture, UV + step_uv * 2.85).a);
	}
	float rim = 1.0 - smoothstep(0.22, 0.72, inner);
	float border = 1.0 - smoothstep(0.22, 0.72, outer);
	if (border < 0.01) {
		discard;
	}
	// Two neutral values keep the contour legible on both stone and dark wood.
	ALBEDO = mix(vec3(0.09), vec3(0.54), rim);
	ALPHA = body * border * mix(0.65, 0.95, rim);
}
