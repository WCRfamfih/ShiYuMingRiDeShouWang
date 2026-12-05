shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D painting : source_color, repeat_disable, filter_linear_mipmap;

void fragment() {
	// Extend the paper beyond the painted field for wide menu viewports.
	float x = (UV.x - 0.5) * 2.0 + 0.5;
	float folded_x = 1.0 - abs(mod(x, 2.0) - 1.0);
	vec3 paper = texture(painting, vec2(folded_x, UV.y)).rgb;
	// A peach wash glazes the paper without erasing its cloud brushwork.
	ALBEDO = paper * vec3(1.0, 0.89, 0.78);
}
