shader_type canvas_item;
render_mode unshaded;

// Store the printed strokes and two diffusion radii once, including the
// actual route letter drawn for this instance.
uniform sampler2D print_buffer : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	COLOR = vec4(textureLod(print_buffer, SCREEN_UV, 0.0).r,
		textureLod(print_buffer, SCREEN_UV, 3.2).r,
		textureLod(print_buffer, SCREEN_UV, 5.0).r, 1.0);
}
