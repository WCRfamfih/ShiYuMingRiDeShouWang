// Reconstruct the frame of the sampled UVs, including reflections. Some baked
// meshes only carry positions, vertex colors and normals.
vec3 projected_normal(vec3 position, vec3 normal, vec2 uv, vec2 encoded_xy, float strength) {
	vec3 dx = dFdx(position);
	vec3 dy = dFdy(position);
	vec2 sx = dFdx(uv);
	vec2 sy = dFdy(uv);
	float handedness = sign(sx.x * sy.y - sx.y * sy.x);
	vec3 tangent = (dx * sy.y - dy * sx.y) * handedness;
	tangent -= normal * dot(normal, tangent);
	tangent *= inversesqrt(max(dot(tangent, tangent), 1e-20));
	vec3 bitangent = cross(normal, tangent);
	vec3 v_axis = (dy * sx.x - dx * sy.x) * handedness;
	// OpenGL normal maps encode +Y toward decreasing image row.
	bitangent *= -sign(dot(bitangent, v_axis));
	vec2 xy = encoded_xy * 2.0 - 1.0;
	float z = sqrt(max(1.0 - dot(xy, xy), 0.001));
	return normalize(normal * z + strength * (tangent * xy.x + bitangent * xy.y));
}
