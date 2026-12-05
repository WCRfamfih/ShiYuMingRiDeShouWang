render_mode unshaded, cull_disabled;

#include "res://assets/fort/stage/surfaces/shore_wave.gdshaderinc"

uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D patterns : repeat_enable, filter_linear_mipmap;
uniform vec4 pigment_tint : source_color = vec4(1.0);
uniform vec4 channel : source_color = vec4(0.105, 0.30, 0.39, 1.0);
uniform vec4 shoal : source_color = vec4(0.20, 0.61, 0.64, 1.0);
uniform vec4 reflected_sky : source_color = vec4(0.39, 0.73, 0.76, 1.0);
uniform vec4 wash : source_color = vec4(0.89, 0.96, 0.89, 1.0);
uniform float flow_speed = 0.80;
uniform vec3 sun_glitter = vec3(0.0);
uniform int boat_count = 0;
uniform vec4 boat_frames[2];
uniform vec2 boat_levels[2];
varying vec2 water_position;

void vertex() {
	water_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	VERTEX.y += shore_wave(water_position, 0.025, TIME) / max(length(MODEL_MATRIX[1].xyz), 0.001);
}

void fragment() {
	// Leave the inside of the two moored hulls dry. Their centres and headings
	// are supplied by the same shoreline script that animates the boats.
	for (int i = 0; i < boat_count; i++) {
		vec2 axis = boat_frames[i].zw;
		vec2 delta = water_position - boat_frames[i].xy;
		vec2 hull = vec2(dot(delta, axis), dot(delta, vec2(-axis.y, axis.x)));
		hull /= max(boat_levels[i].y, 0.001) * vec2(2.34, 0.48);
		if (dot(hull, hull) < 1.0) { discard; }
	}
	float t = TIME * flow_speed;
	vec2 uv = water_position * vec2(0.14, 0.16);
	vec2 bend = texture(patterns, uv * 0.53 + t * vec2(-0.014, 0.008)).rb - 0.5;
	float phase = fract(t * 0.17);
	vec2 drift = vec2(0.20, 0.035) + 0.22 * bend;
	uv += bend * 0.10;
	vec3 first = texture(pigment, uv - drift * phase).rgb;
	vec3 second = texture(pigment, uv - drift * (fract(phase + 0.5) - 0.5)).rgb;
	vec3 brush = mix(first, second, abs(2.0 * phase - 1.0));
	float lightness = dot(brush, vec3(0.21, 0.62, 0.17));
	vec3 water = mix(channel.rgb, shoal.rgb, smoothstep(0.03, 0.28, lightness));
	water = pigment_tint.rgb * mix(brush, water, 0.45);
	float glint = smoothstep(0.25, 0.55, lightness);
	ALBEDO = mix(water, reflected_sky.rgb, glint * 0.28) + wash.rgb * glint * sun_glitter.y * 0.08;
}
