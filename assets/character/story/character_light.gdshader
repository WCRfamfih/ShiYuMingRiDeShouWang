shader_type spatial;
render_mode cull_disabled, specular_disabled;

#include "character_billboard.gdshaderinc"

uniform sampler2D character_texture : source_color, filter_linear, repeat_disable;
uniform sampler2D material_mask : hint_default_black, filter_linear, repeat_disable;
uniform vec2 feet_uv = vec2(0.5, 0.9);
uniform float alpha_cutoff = 0.35;

const float FIGURE_HEIGHT_PIXELS = 275.0;
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

varying vec3 body_right_view;
varying vec3 body_up_view;
varying vec3 body_forward_view;
varying vec4 material_weights;

void vertex() {
	MODELVIEW_MATRIX = character_billboard(MODEL_MATRIX, VIEW_MATRIX, MAIN_CAM_INV_VIEW_MATRIX);
	vec3 camera_right = MAIN_CAM_INV_VIEW_MATRIX[0].xyz;
	vec3 world_up = vec3(0.0, 1.0, 0.0);

	// Keep the lighting surface upright. Camera pitch is only used to draw the art.
	vec3 right = normalize(vec3(camera_right.x, 0.0, camera_right.z));
	body_right_view = (VIEW_MATRIX * vec4(right, 0.0)).xyz;
	body_up_view = (VIEW_MATRIX * vec4(world_up, 0.0)).xyz;
	body_forward_view = (VIEW_MATRIX * vec4(cross(right, world_up), 0.0)).xyz;
}

vec3 palette(vec4 weights, vec3 cloth, vec3 skin, vec3 hair, vec3 lens) {
	return cloth * weights.x + skin * weights.y + hair * weights.z + lens * weights.w;
}

vec3 shadow_pigment(vec4 weights) {
	return palette(weights, vec3(0.76, 0.67, 0.71), vec3(0.84, 0.56, 0.55),
		vec3(0.69, 0.70, 0.76), vec3(0.46, 0.56, 0.64));
}

#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
// OpenGL delivers the 2D portrait in sRGB and expects sRGB ALBEDO and EMISSION.
// Do pigment multiplication in the same linear space as the Forward+ portrait.
vec3 decode_paint(vec3 color) {
	return mix(color / 12.92, pow((color + 0.055) / 1.055, vec3(2.4)),
		greaterThan(color, vec3(0.04045)));
}
vec3 encode_paint(vec3 color) {
	return mix(color * 12.92, 1.055 * pow(max(color, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
		greaterThan(color, vec3(0.0031308)));
}
#endif

void fragment() {
	float mirror = sign(dFdx(UV.x));
	vec4 paint = texture(character_texture, UV);
	if (paint.a * COLOR.a < alpha_cutoff) {
		discard;
	}

	// Skin, hair and transparent lens paint follow their original skeletal attachments.
	vec4 mask = texture(material_mask, UV);
	vec3 regions = clamp(mask.rgb / max(mask.a, 0.001), vec3(0.0), vec3(1.0));
	float region_sum = dot(regions, vec3(1.0));
	material_weights = vec4(max(0.0, 1.0 - region_sum), regions / max(1.0, region_sum));

	vec2 pixel_size = 1.0 / vec2(textureSize(character_texture, 0));
	vec2 from_feet = (UV - feet_uv) / (pixel_size * FIGURE_HEIGHT_PIXELS);
	float height = clamp(-from_feet.y, 0.0, 1.0);
	float form_width = mix(0.16, 0.32, smoothstep(0.3, 0.65, height));
	// Guide broad cel bands without carving relief into the hand-drawn shapes.
	float side = clamp(from_feet.x * mirror / form_width, -1.0, 1.0) * 0.43;
	float crown = mix(0.04, 0.44, smoothstep(0.50, 1.0, height));
	NORMAL = normalize(body_forward_view + body_right_view * side + body_up_view * crown);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ink = decode_paint(paint.rgb) * COLOR.rgb;
#else
	vec3 ink = paint.rgb * COLOR.rgb;
#endif
	ALBEDO = ink * shadow_pigment(material_weights);
	// Retain the local paint colour in graded shade. Broad light bands still
	// pick up the hue and occlusion of sun, sky and lanterns.
	EMISSION = ink * palette(material_weights, vec3(0.19, 0.17, 0.16),
		vec3(0.32, 0.26, 0.23), vec3(0.17, 0.16, 0.18), vec3(0.17, 0.19, 0.20));
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ALBEDO = encode_paint(ALBEDO);
	EMISSION = encode_paint(EMISSION);
#endif
	AO = dot(material_weights, vec4(0.92, 0.91, 0.90, 0.84));
	ROUGHNESS = 1.0;
}

void light() {
	float angle = dot(NORMAL, LIGHT);
	float half_tone = smoothstep(-0.18, 0.08, angle);
	float lit = smoothstep(0.30, 0.59, angle);
	vec3 middle = palette(material_weights, vec3(0.34, 0.31, 0.34), vec3(0.25, 0.20, 0.17),
		vec3(0.30, 0.34, 0.39), vec3(0.10, 0.13, 0.16));
	vec3 highlight = palette(material_weights, vec3(0.27, 0.22, 0.16), vec3(0.19, 0.15, 0.10),
		vec3(0.26, 0.22, 0.16), vec3(0.07, 0.09, 0.11));
	vec3 ramp = middle * (0.13 + 0.87 * half_tone) + highlight * lit;

	vec3 radiance = LIGHT_COLOR / PI;
	float luminance = dot(radiance, LUMA);
	vec3 scene_light = mix(vec3(luminance), radiance, 0.9) / (1.0 + luminance * 0.24);
	// The ambient pass uses the shadow pigment. Apply the direct palette to the original paint.
	DIFFUSE_LIGHT += scene_light * (ramp / shadow_pigment(material_weights)) * ATTENUATION;
}
