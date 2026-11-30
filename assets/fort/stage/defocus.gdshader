shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene_capture : hint_screen_texture, filter_linear_mipmap;
uniform float blur : hint_range(0.0, 6.0) = 0.0;

void fragment() {
	COLOR = vec4(textureLod(scene_capture, SCREEN_UV, blur).rgb, 1.0);
}
