shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D patterns : repeat_enable, filter_linear_mipmap;
// Width, drop to the receiving river, horizontal throw and shutter clearance, in metres.
instance uniform vec4 jet = vec4(0.8, 1.0, 0.65, 0.25);

varying vec2 course;
varying float fall;
void vertex() {
	float x = UV.x * 2.0 - 1.0;
	float apron = clamp(UV.y / 0.20, 0.0, 1.0);
	fall = clamp((UV.y - 0.20) / 0.80, 0.0, 1.0);
	float rib = sin(x * 19.0 + sin(x * 6.1) - TIME * 3.9 + 7.0 * fall);
	float widen = 1.0 + fall * (0.13 + 0.07 * rib);
	float h = jet.w * mix(0.77, 0.52, apron);
	float y = h * (1.0 - fall) - (jet.y + 0.026) * fall * fall;
	float z = mix(-0.13, 0.625, apron) + jet.z * fall;
	VERTEX = vec3(x * jet.x * 0.5 * widen, y + 0.013 * rib * apron * (0.2 + fall),
		z + 0.047 * fall * rib);
	NORMAL = normalize(vec3(-0.11 * rib, jet.z, 2.0 * jet.y * fall));
	course = vec2(x, 0.74 * apron + fall * (jet.z + jet.y * fall));
}
void fragment() {
	float x = course.x;
	vec2 uv = vec2(x * 0.61, -course.y * 0.58);
	float time = TIME * 0.95;
	vec2 drift = texture(patterns, vec2(x * 0.37, uv.y * 0.55 + time * 0.34)).rb - 0.5;
	vec2 streaks = uv + drift * vec2(0.10, 0.16) + vec2(0.0, time * 0.91);
	vec3 paint = texture(pigment, streaks).rgb;
	float lace = texture(patterns, streaks * vec2(1.73, 0.74)).g;
	float fringe = abs(x) + 0.14 * drift.x * (0.3 + fall);
	float spray = smoothstep(0.34, 0.77, lace + 0.26 * fall + 0.16 * fringe);
	vec3 water = mix(vec3(0.035, 0.155, 0.18), paint, 0.78);
	ALBEDO = mix(water, vec3(0.65, 0.81, 0.79), spray * (0.18 + 0.65 * fall));
	ALPHA = (1.0 - smoothstep(0.85, 1.0, fringe)) * (0.87 + 0.12 * spray);
	ROUGHNESS = 0.42 + 0.26 * spray;
	SPECULAR = 0.21;
}
