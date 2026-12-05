shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float outline_pixels = 2.4;
uniform bool box_mesh = false;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// BoxMesh splits vertices at face boundaries. Use a shared corner direction
	// so the enlarged faces still meet and form a continuous silhouette.
	vec3 direction_local = box_mesh ? sign(VERTEX) : NORMAL;
	vec3 view_normal = normalize(MODELVIEW_NORMAL_MATRIX * direction_local);
	vec2 direction = view_normal.xy;
	clip.xy += (2.0 * outline_pixels / VIEWPORT_SIZE) * direction * clip.w;
	POSITION = clip;
}

void fragment() {
	float breath = 0.5 + 0.5 * sin(TIME * 3.4);
	ALBEDO = highlight_color.rgb;
	ALPHA = mix(0.73, 0.99, breath);
}
