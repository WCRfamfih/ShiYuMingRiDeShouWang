mat4 character_billboard(mat4 model, mat4 view, mat4 camera_world) {
	vec3 camera_right = camera_world[0].xyz;
	vec3 camera_up = camera_world[1].xyz;
	vec3 camera_back = camera_world[2].xyz;
	vec3 scale = vec3(length(model[0].xyz), length(model[1].xyz), length(model[2].xyz));
	// Stand the card above its feet for depth testing. Compensate for the
	// orthographic pitch so its projection keeps the drawing's proportions.
	vec3 world_up = vec3(0.0, 1.0, 0.0);
	vec3 upright = world_up / max(dot(camera_up, world_up), 0.20);
	return view * mat4(
		vec4(camera_right * scale.x, 0.0),
		vec4(upright * scale.y, 0.0),
		vec4(camera_back * scale.z, 0.0), model[3]
	);
}
