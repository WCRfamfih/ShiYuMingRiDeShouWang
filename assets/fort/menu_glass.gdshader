shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float strength = 1.0;
void fragment() {
	vec3 blurred = textureLod(scene_color, SCREEN_UV, 3.3).rgb;
	COLOR = vec4(mix(blurred, vec3(.17,.095,.10), .64), strength);
}
