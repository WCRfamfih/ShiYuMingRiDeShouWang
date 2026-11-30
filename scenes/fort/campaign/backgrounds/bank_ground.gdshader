shader_type spatial;
#include "res://scenes/fort/campaign/backgrounds/shore_wetting.gdshaderinc"
#include "res://assets/materials/projected_normal.gdshaderinc"
uniform sampler2D soil : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_normal : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;
varying vec3 orientation;
void vertex() {
	orientation = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 p = world.xz;
	vec3 close_soil = texture(soil, p*.53).rgb;
	vec3 ground = texture(soil, vec2(-p.y,p.x)*.18+vec2(.33,.12)).rgb;
	float mineral = dot(close_soil,vec3(.24,.61,.15));
	float patches = smoothstep(.08,.33,ground.g + .043*sin(p.x*1.3+sin(p.y*.78)));
	vec3 loam = mix(close_soil*.65, ground*.64, .32);
	vec3 moss = mix(vec3(.055,.070,.037),vec3(.14,.17,.079),clamp(mineral*2.1,0.0,1.0));
	vec3 weights = abs(normalize(orientation));
	vec2 side_uv = weights.x > weights.z ? world.zy : world.xy;
	vec3 silt = texture(soil,side_uv*.73).rgb*vec3(.47,.52,.48);
	ALBEDO = mix(silt,mix(loam,moss,patches*.61),smoothstep(.12,.85,weights.y));
	vec2 soil_uv = weights.y > 0.5 ? p*.53 : side_uv*.73;
	NORMAL = projected_normal(VERTEX, NORMAL, soil_uv, texture(soil_normal, soil_uv).rg, 0.56);
	ROUGHNESS = mix(.81,.97,patches);
	wet_contact(world,1.25,smoothstep(.22,.67,mineral)*.31,ALBEDO,ROUGHNESS);
}
