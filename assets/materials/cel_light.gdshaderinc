// Direct illumination for painted, nonmetal surfaces. Leave the ambient term,
// fog, normal map and contact occlusion to the scene's normal lighting pass.
void light() {
	float facing = dot(NORMAL, LIGHT);
	float turn = smoothstep(0.12, 0.24, facing);
	float sun = smoothstep(0.58, 0.72, facing);
	vec3 pigment = mix(vec3(0.12, 0.16, 0.23), vec3(0.62, 0.59, 0.56), turn);
	pigment = mix(pigment, vec3(1.13, 1.07, 0.96), sun);
	// Preserve the sun's penumbra and local lantern falloff in each era.
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION / PI) * pigment * smoothstep(-0.16, 0.13, facing);
#ifdef THIN_FOLIAGE
	float back = smoothstep(0.02, 0.67, -facing) * smoothstep(0.10, 0.80, dot(-LIGHT, VIEW));
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION / PI) * vec3(0.23, 0.29, 0.10) * back;
#endif
	float glint = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	float gloss = 1.0 - ROUGHNESS;
	SPECULAR_LIGHT += LIGHT_COLOR * (ATTENUATION / PI) * gloss * gloss
		* smoothstep(0.91, 0.965, glint) * max(facing, 0.0) * 0.45;
}
