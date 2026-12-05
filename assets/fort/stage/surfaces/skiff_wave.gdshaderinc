// Both the rendered boat and the water cutout use this rigid pose.
// Local X runs along the keel. dz points to starboard in the horizontal plane.
vec3 skiff_swell(vec2 center, vec2 dx, float hull_scale, float amplitude, float time) {
	vec2 dz = vec2(-dx.y, dx.x);
	float fore = shore_wave(center + dx * (1.15 * hull_scale), amplitude, time);
	float aft = shore_wave(center - dx * (1.15 * hull_scale), amplitude, time);
	float right = shore_wave(center + dz * (0.46 * hull_scale), amplitude, time);
	float left = shore_wave(center - dz * (0.46 * hull_scale), amplitude, time);
	return vec3((fore - aft) / (2.30 * hull_scale), (right - left) / (0.92 * hull_scale),
		0.12 * (fore + aft) + 0.38 * (left + right));
}

mat3 skiff_attitude(vec3 swell) {
	vec3 keel = normalize(vec3(1.0, swell.x, 0.0));
	vec3 up = normalize(vec3(-swell.x, 1.0, -swell.y));
	return mat3(keel, up, cross(keel, up));
}
