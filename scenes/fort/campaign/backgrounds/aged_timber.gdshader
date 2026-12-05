shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D detail_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D timber : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 dark_wood : source_color = vec4(0.24,0.14,0.095,1.0);
uniform vec4 worn_wood : source_color = vec4(0.49,0.33,0.20,1.0);
varying vec3 world;
varying vec3 face;
varying float upright;
void vertex() {
	upright = step(max(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[2].xyz)),length(MODEL_MATRIX[1].xyz));
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	vec3 n = abs(normalize(face));
	vec2 uv = n.y > .65 ? world.xz : (n.x > n.z ? world.zy : world.xy);
	vec2 board = mix(uv.xy, uv.yx, upright);
	// Sample within a single scanned plank so a solid post has lengthwise grain.
	float across = 1.0-abs(fract(board.y*0.90)*2.0-1.0);
	vec2 grain_uv = vec2(board.x*.41, .025+.051*across);
	float grain = texture(timber,grain_uv).r;
	NORMAL = projected_normal(VERTEX, NORMAL, grain_uv, texture(detail_normal,grain_uv).rg, 0.52);
	float streak = texture(timber,vec2(board.x*.19+.26,.218+.034*across)).g;
	ALBEDO = mix(dark_wood.rgb,worn_wood.rgb,clamp(grain*1.5+streak*.20,0.0,1.0));
	ROUGHNESS = .69 + .22*grain;
}

#include "res://assets/materials/cel_light.gdshaderinc"
