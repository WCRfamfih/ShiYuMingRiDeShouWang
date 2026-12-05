shader_type spatial;
#include "res://assets/materials/projected_normal.gdshaderinc"
#include "res://scenes/fort/campaign/backgrounds/shore_wetting.gdshaderinc"

// All distances are in metres so adjoining courses meet across scaled meshes.
uniform sampler2D drybrush : repeat_enable, filter_linear_mipmap;
uniform sampler2D granite : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec4 stone_light : source_color = vec4(0.53, 0.52, 0.47, 1.0);
uniform vec4 stone_dark : source_color = vec4(0.29, 0.32, 0.30, 1.0);
uniform vec2 block_size = vec2(0.84, 0.36);
uniform float plaster : hint_range(0.0, 1.0) = 0.0;
varying vec3 world;
varying vec3 face;
varying float wall_height;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	wall_height = world.y - MODEL_MATRIX[3].y;
}

void fragment() {
	vec3 axis = abs(normalize(face));
	vec2 plane = axis.y > 0.65 ? world.xz : (axis.x > axis.z ? world.zy : world.xy);
	vec2 mineral_uv = plane * 0.69;
	float grain = dot(texture(granite, mineral_uv).rgb, vec3(0.24, 0.61, 0.15));
	vec3 strokes = texture(drybrush, plane * vec2(0.36, 0.52)).rgb;
	float weather = strokes.r;
	vec2 grid = plane / block_size;
	grid.x += mod(floor(grid.y), 2.0) * 0.5;
	vec2 cell = floor(grid);
	float tint = fract(sin(dot(cell, vec2(39.23, 17.47))) * 4237.53);
	vec2 edge = (0.5 - abs(fract(grid) - 0.5)) * block_size;
	float distance_to_joint = min(edge.x, edge.y) + (grain - 0.3) * 0.011;
	float aa = clamp(fwidth(distance_to_joint), 0.002, 0.018);
	float face_mask = smoothstep(0.008-aa, 0.015+aa, distance_to_joint);
	float bevel = face_mask * (1.0-smoothstep(0.012, 0.033+aa, distance_to_joint));
	float tone = clamp(0.14 + 0.42*tint + grain*0.2 + 0.54*weather, 0.0, 1.0);
	vec3 block = mix(stone_dark.rgb, stone_light.rgb, tone);
	vec3 mortar = stone_dark.rgb * vec3(0.65, 0.68, 0.64);
	vec3 coursed = mix(mortar, block, face_mask) * (1.0 + 0.13*bevel);
	float damp = (1.0-smoothstep(-0.95, -0.33, wall_height + weather*0.4)) * (1.0-axis.y);
	vec3 lime = mix(stone_dark.rgb, stone_light.rgb, clamp(0.51 + (weather - 0.46)*.34 + strokes.g*.07 + grain*.13 - damp*.37, 0.0, 1.0));
	lime *= mix(vec3(0.93, 0.96, 0.99), vec3(1.035, 1.00, 0.95), smoothstep(0.28, 0.68, weather));
	ALBEDO = mix(coursed, lime, plaster);
	AO = mix(0.76 + 0.24*face_mask, 1.0, plaster);
	ROUGHNESS = clamp(0.91 - grain*0.18 - damp*.12, 0.55, 1.0);
	NORMAL = projected_normal(VERTEX, NORMAL, mineral_uv, texture(relief, mineral_uv).rg, mix(0.42, 0.21, plaster));
	wet_contact(world,0.84,(1.0-face_mask)*(1.0-plaster),ALBEDO,ROUGHNESS);
}

#include "res://assets/materials/cel_light.gdshaderinc"
