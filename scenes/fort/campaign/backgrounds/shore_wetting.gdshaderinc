#include "res://assets/fort/stage/surfaces/shore_wave.gdshaderinc"

// Centre and half-size of the water footprint in metres. Zero extents opt out.
instance uniform vec4 water_footprint = vec4(0.0);
// Horizontal X axis, water elevation, wave amplitude.
instance uniform vec4 water_datum = vec4(0.0);
uniform sampler2D shore_grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D shore_pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

void wet_contact(vec3 world, float porosity, float crevice, inout vec3 color, inout float roughness) {
	if (water_footprint.z <= 0.0) {
		return;
	}
	vec2 x_axis = water_datum.xy;
	vec2 delta = world.xz - water_footprint.xy;
	vec2 local = vec2(dot(delta,x_axis), dot(delta,vec2(-x_axis.y,x_axis.x)));
	vec2 border = abs(local) - water_footprint.zw;
	float footprint = 1.0-smoothstep(.055,.21,max(border.x,border.y));
	float height = world.y-water_datum.z;
	if (footprint <= 0.0 || height > .40) {
		return;
	}

	// Fixed variations anchor rivulets to the object. Only the wash advances.
	vec2 grain_uv = world.xz + vec2(.27,-.34)*height;
	float bed = texture(shore_grain,grain_uv*.18).b;
	float grit = texture(shore_grain,grain_uv*1.25).r;
	float surge = texture(shore_grain,world.xz*.22 - TIME*vec2(.045,.016)).r;
	float pockets = texture(shore_grain,grain_uv*.64+vec2(.37,.82)).b;
	float clump = smoothstep(.32,.65,.31*bed+.56*pockets+.13*grit);
	float wave = shore_wave(world.xz,water_datum.w,TIME);
	float reach = wave - .013 + clump*(.088+.098*surge)*porosity + crevice*.034;
	float damp_top = max(.014,reach)+.023+.040*clump+.025*grit;
	float damp = footprint*(1.0-smoothstep(damp_top-.043,damp_top+.024,height));
	color *= mix(vec3(1.0),vec3(.48,.60,.62),damp);
	roughness = mix(roughness,roughness*.57,damp);

	float film = footprint*(1.0-smoothstep(reach-.044,reach+.016,height));
	vec3 pigment = texture(shore_pigment,world.xz*vec2(.146,.157)-TIME*vec2(.0384,.0072)).rgb;
	vec3 shallow = mix(pigment,vec3(.053,.19,.195),.35);
	color = mix(color,shallow, film*(.40+.31*clump));
	float torn = smoothstep(.40,.73,grit*.54+surge*.46);
	float fringe = (1.0-smoothstep(.0,.022,abs(height-reach+.019)))*torn*clump*footprint;
	color = mix(color,vec3(.31,.48,.47),fringe*.54);
}
