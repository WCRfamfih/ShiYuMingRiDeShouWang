shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float radius = 0.9;
uniform float strength = 0.65;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

// The Dora Mobile pass is only attached to orthographic cameras. Their view
// coordinates depend linearly on UV and reversed depth, including at depth edges.
vec3 displacement(vec2 uv, vec2 offset, float center_depth, vec3 view_scale) {
	float depth = textureLod(scene_depth, uv + offset, 0.0).r;
	return vec3(offset, depth - center_depth) * view_scale;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float depth = textureLod(scene_depth, uv, 0.0).r;
	if (depth <= 0.0) { discard; }
	vec3 view_scale = vec3(2.0 * INV_PROJECTION_MATRIX[0][0], 2.0 * INV_PROJECTION_MATRIX[1][1], INV_PROJECTION_MATRIX[2][2]);
	vec2 pixel = 1.0 / VIEWPORT_SIZE;
	vec3 right = displacement(uv, vec2(pixel.x, 0.0), depth, view_scale);
	vec3 left = -displacement(uv, vec2(-pixel.x, 0.0), depth, view_scale);
	vec3 up = displacement(uv, vec2(0.0, pixel.y), depth, view_scale);
	vec3 down = -displacement(uv, vec2(0.0, -pixel.y), depth, view_scale);
	vec3 normal = normalize(cross(abs(right.z) < abs(left.z) ? right : left,
		abs(up.z) < abs(down.z) ? up : down));
	normal *= sign(normal.z);

	vec2 projected_radius = radius / view_scale.xy;
	float occlusion = 0.0;
	for (int i = 0; i < 12; i++) {
		float angle = float(i) * 2.39996323;
		vec2 offset = vec2(cos(angle), sin(angle)) * sqrt((float(i) + 0.5) / 12.0);
		vec3 delta = displacement(uv, offset * projected_radius, depth, view_scale);
		float distance_to_sample = length(delta);
		float elevation = max(dot(normal, delta) / max(distance_to_sample, 0.0001) - 0.10, 0.0);
		occlusion += elevation * (1.0 - smoothstep(radius * 0.1, radius, distance_to_sample));
	}
	ALBEDO = vec3(0.0);
	ALPHA = clamp(strength * occlusion / 12.0, 0.0, 0.45);
}
