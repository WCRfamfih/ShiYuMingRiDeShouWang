shader_type spatial;
#include "res://scenes/fort/campaign/backgrounds/shore_wetting.gdshaderinc"
#include "res://assets/materials/projected_normal.gdshaderinc"

uniform sampler2D soil : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D sward : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

// Trail origin/direction and bend amplitude, phase, frequency, half-width in metres.
// Keep the centreline in mesh space so the path follows a moved or rotated bank.
instance uniform vec4 trail_frame = vec4(0.0, 0.0, 1.0, 0.0);
instance uniform vec4 trail_shape = vec4(0.0);
varying vec3 world;
varying vec3 orientation;
varying vec2 bank_metres;

void vertex() {
	orientation = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	bank_metres = VERTEX.xz * vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	vec2 p = world.xz;
	vec2 field = texture(shore_grain, p*.045).rb;
	vec2 patch = texture(shore_grain, p*.19+field*.23).rb;
	vec2 uv = p*.29 + field*.32;
	vec3 grass = texture(sward, uv).rgb;
	vec3 cross_grain = texture(sward, mat2(vec2(.64,.77),vec2(-.77,.64))*uv*.72).rgb;
	grass = mix(grass, cross_grain, .10+.15*field.x);
	float meadow = smoothstep(.32,.67,.60*field.y+.40*patch.x);
	grass *= mix(vec3(.41,.68,.82), vec3(.85,.97,.80),meadow);
	vec2 soil_uv = p*.53;
	float cover = 1.0;
	if (trail_shape.w > 0.0) {
		vec2 offset = bank_metres - trail_frame.xy;
		float along = dot(offset,trail_frame.zw);
		float across = dot(offset,vec2(-trail_frame.w,trail_frame.z));
		float phase = along*trail_shape.z + trail_shape.y;
		float bend = trail_shape.x*(sin(phase)+.34*sin(phase*2.37+.8));
		vec2 shoulders = texture(shore_grain,p*.78+field*.61).rb;
		float edge = abs(across-bend)-trail_shape.w + (field.y-.5)*.37 + (patch.y-.5)*.67
			+ (shoulders.x-.5)*.56 + (grass.g-.19)*.89;
		cover = smoothstep(-.08,.16,edge);
	}
	vec3 weights = abs(normalize(orientation));
	vec2 side_uv = weights.x > weights.z ? world.zy : world.xy;
	float upward = smoothstep(.35,.86,orientation.y);
	soil_uv = mix(side_uv*.73,soil_uv,upward);
	vec3 grit = texture(soil,soil_uv).rgb;
	float value = dot(grit,vec3(.24,.61,.15));
	vec3 track = mix(vec3(.19,.132,.083),vec3(.36,.286,.19),smoothstep(.045,.37,value));
	track *= mix(.83,1.08,patch.x);
	track *= mix(vec3(1.0),vec3(.77,.79,.71),smoothstep(.12,.70,cover));
	// Exposed earth and wet silt remain visible on steep faces and in the splash zone.
	if (water_footprint.z > 0.0) {
		vec2 delta = world.xz-water_footprint.xy;
		vec2 axes = water_datum.xy;
		vec2 water_pos = abs(vec2(dot(delta,axes),dot(delta,vec2(-axes.y,axes.x)))) - water_footprint.zw;
		float wet = (1.0-smoothstep(0.0,.24,max(water_pos.x,water_pos.y))) *
			(1.0-smoothstep(.035,.20,world.y-water_datum.z+(patch.x-.5)*.13));
		cover *= 1.0-wet;
	}
	ALBEDO = mix(grit*vec3(.48,.53,.46),mix(track,grass,cover),upward);
	NORMAL = projected_normal(VERTEX,NORMAL,soil_uv,texture(soil_normal,soil_uv).rg,mix(.57,.16,upward*cover));
	ROUGHNESS = mix(.85,.97,cover*upward);
	SPECULAR = .17;
	wet_contact(world,1.25,smoothstep(.22,.67,value)*.31,ALBEDO,ROUGHNESS);
}
#include "res://assets/materials/cel_light.gdshaderinc"
