shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 ink : source_color = vec4(0.13, 0.16, 0.19, 1.0);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	// The game's orthographic views have linear device depth. Opposite taps
	// cancel the steady depth slope of pitched roofs, stairs and flat paving.
	vec2 pixel = vec2(clamp(VIEWPORT_SIZE.y / 800.0, 1.0, 2.0)) / VIEWPORT_SIZE;
	float center = texture(scene_depth, SCREEN_UV).r;
	float sides = texture(scene_depth, SCREEN_UV + vec2(pixel.x, 0.0)).r
		+ texture(scene_depth, SCREEN_UV - vec2(pixel.x, 0.0)).r;
	float ends = texture(scene_depth, SCREEN_UV + vec2(0.0, pixel.y)).r
		+ texture(scene_depth, SCREEN_UV - vec2(0.0, pixel.y)).r;
	float span = abs(INV_PROJECTION_MATRIX[2][2]);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	span *= 2.0;
#endif
	float fold = max(2.0 * center - sides, 2.0 * center - ends) * span;
	float footprint = 2.0 * abs(INV_PROJECTION_MATRIX[1][1]) * pixel.y;
	float crease = smoothstep(footprint * 0.85, footprint * 3.8, fold);
	float silhouette = smoothstep(0.12, 0.52, fold);
	ALBEDO = ink.rgb;
	ALPHA = (0.28 * crease + 0.35 * silhouette) * step(0.00001, center);
}
