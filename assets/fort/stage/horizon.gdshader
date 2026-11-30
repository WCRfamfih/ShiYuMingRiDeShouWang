shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec2 sun_position = vec2(0.22, 0.446);
uniform sampler2D cloud_map : repeat_enable, filter_linear_mipmap;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(135.4, 271.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 base = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(base), hash(base + vec2(1.0, 0.0)), f.x),
		mix(hash(base + vec2(0.0, 1.0)), hash(base + 1.0), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float horizon = 0.553;
	float up = clamp((horizon - uv.y) / horizon, 0.0, 1.0);
	vec3 dusk = mix(vec3(0.82, 0.31, 0.13), vec3(0.053, 0.090, 0.173), pow(up, 0.75));
	vec3 dark = mix(vec3(0.071, 0.108, 0.180), vec3(0.009, 0.018, 0.044), pow(up, 0.68));
	vec3 sky = mix(dusk, dark, night);
	float sun_range = length((uv - sun_position) * vec2(2.86, 1.0));
	float disc = 1.0 - smoothstep(0.033, 0.034, sun_range);
	float glow = exp(-sun_range * 10.3);
	sky += (disc * vec3(2.05, 1.19, 0.60) + glow * vec3(0.71, 0.28, 0.09)) * (1.0 - night);

	float drift = TIME * 0.0014;
	vec2 at = vec2(uv.x * 2.1 + drift, uv.y * 6.6 + noise(uv * 4.0) * 0.48);
	float cloud_base = texture(cloud_map, at).r * 0.68 +
		texture(cloud_map, at * 1.91 + vec2(0.37, 0.63)).r * 0.32;
	float cloud = smoothstep(0.39, 0.70, cloud_base) *
		(smoothstep(0.095, 0.22, uv.y) * (1.0 - smoothstep(0.501, 0.548, uv.y)));
	vec3 cloud_tint = mix(vec3(0.22, 0.12, 0.138) + glow * vec3(0.37, 0.15, 0.09),
		vec3(0.026, 0.036, 0.064), night);
	sky = mix(sky, cloud_tint, cloud * 0.48);
	float ridge = horizon - 0.025 * noise(vec2(uv.x * 36.0, 4.0)) - 0.006 * noise(vec2(uv.x * 92.0, 7.2));
	sky = mix(sky, mix(vec3(0.29, 0.221, 0.239), vec3(0.033, 0.060, 0.093), night),
		smoothstep(ridge, ridge + 0.002, uv.y) * 0.74);

	float water_depth = max(uv.y - horizon, 0.0);
	vec3 sea = mix(vec3(0.24, 0.238, 0.248), vec3(0.065, 0.119, 0.158), smoothstep(0.0, 0.21, water_depth));
	float wave = sin(uv.y * 582.0 - TIME * 0.82 + noise(vec2(uv.x * 38.0, uv.y * 4.0)) * 3.1);
	float reflection = exp(-abs(uv.x - sun_position.x) * (29.0 - water_depth * 31.0));
	sea += vec3(0.56, 0.24, 0.09) * reflection * smoothstep(0.31, 0.99, wave) * exp(-water_depth * 5.8);
	sea = mix(sea, vec3(0.022, 0.046, 0.076) + wave * 0.005, night);
	ALBEDO = mix(sky, sea, smoothstep(horizon, horizon + 0.004, uv.y));
}
