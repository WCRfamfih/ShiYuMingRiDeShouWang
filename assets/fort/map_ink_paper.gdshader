shader_type spatial;
render_mode specular_disabled;

uniform sampler2D ink_plate : filter_linear, repeat_disable;
uniform sampler2D paper : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D fibre_normal : hint_normal, repeat_enable;
instance uniform float history : hint_range(0.0, 1.0) = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 cell = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), f.x),
		mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float grain = noise(uv * vec2(235.0, 103.0));
	float fibres = noise(uv * vec2(80.0, 150.0));
	vec2 eddy = vec2(noise(uv * vec2(13.0, 9.0)), noise(uv * vec2(10.0, 8.0) + 3.4)) - 0.5;
	// Rain catches three parts of the sheet; a ragged wet front reaches each stroke in turn.
	vec2 sheet = uv * vec2(1.91, 1.0);
	float distance_to_drop = min(length(sheet - vec2(0.47, 0.18)),
		min(length(sheet - vec2(1.45, 0.46)) + 0.17, length(sheet - vec2(0.91, 0.90)) + 0.22));
	float front = smoothstep(0.16, 0.68, history) * 1.30 - distance_to_drop
		+ eddy.x * 0.16 + (fibres - 0.5) * 0.034;
	float wet = smoothstep(-0.015, 0.14, front) * smoothstep(0.16, 0.23, history);
	float spread = wet * smoothstep(0.20, 0.67, history);
	float dry = smoothstep(0.64, 0.88, history);

	vec2 drift = eddy * vec2(0.065, 0.095) + vec2(fibres - 0.5, grain - 0.5) * 0.009;
	vec2 source = uv - spread * (drift + vec2(0.005, 0.029));
	vec3 ink = texture(ink_plate, clamp(source, vec2(0.001), vec2(0.999))).rgb;
	float feather = texture(ink_plate, clamp(source - vec2(drift.x * 0.5, 0.062) * spread,
		vec2(0.001), vec2(0.999))).b;
	float soft = mix(ink.g, ink.b, spread * 0.70);
	// Water carries a little of the print downhill through narrow groups of fibres.
	float rivulet = smoothstep(0.44, 0.76, noise(vec2(uv.x * 57.0, uv.y * 4.0)));
	float trail = texture(ink_plate, clamp(source - vec2(0.0, 0.12 * rivulet * spread),
		vec2(0.001), vec2(0.999))).g;
	float density = soft * 4.3 + feather * 1.4 + trail * rivulet * 1.6;
	float wash = 1.0 - exp(-density * (0.76 + 0.37 * fibres + 0.36 * eddy.y));
	float core = mix(ink.r, ink.g * 0.21, smoothstep(0.02, 0.93, spread));
	float pigment = clamp(core + wash * spread, 0.0, 1.0);

	vec3 sheet_color = texture(paper, uv * vec2(1.5, 0.78)).rgb;
	float tide = (1.0 - smoothstep(0.012, 0.048, abs(front))) * wet;
	sheet_color *= 1.0 - wet * mix(0.19, 0.065, dry) - tide * 0.10;
	vec3 ink_color = mix(vec3(0.020, 0.022, 0.026), vec3(0.062, 0.054, 0.052), spread * dry);
	ALBEDO = mix(sheet_color, ink_color, pigment);
	NORMAL_MAP = texture(fibre_normal, uv * vec2(1.5, 0.78)).rgb;
	NORMAL_MAP_DEPTH = 0.23;
	ROUGHNESS = 0.91 - wet * (1.0 - dry) * 0.18;
}
