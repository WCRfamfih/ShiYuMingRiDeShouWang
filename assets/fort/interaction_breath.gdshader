shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec4 highlight_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float breathing_strength = 0.28;

void fragment() {
	float breath = 0.5 + 0.5 * sin(TIME * 3.4);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = highlight_color.rgb;
	ALPHA = breathing_strength * mix(0.33, 1.0, breath) * mix(0.55, 1.0, rim);
}
