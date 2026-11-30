shader_type spatial;
render_mode depth_draw_always;
#include "res://assets/fort/stage/surfaces/shore_wave.gdshaderinc"

// Red and blue store independent, tileable flow fields. Green stores distance
// to the warped cell edges that form the open lace inside broken foam.
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D patterns : repeat_enable, filter_linear_mipmap;
uniform vec4 channel : source_color = vec4(0.105, 0.30, 0.39, 1.0);
uniform vec4 shoal : source_color = vec4(0.20, 0.61, 0.64, 1.0);
uniform vec4 reflected_sky : source_color = vec4(0.39, 0.73, 0.76, 1.0);
uniform vec4 wash : source_color = vec4(0.89, 0.96, 0.89, 1.0);
uniform float flow_speed : hint_range(0.0, 2.0) = 0.80;

// Metric coordinates relative to the water mesh. A negative last component
// selects a rounded boulder instead of a rectangular quay.
uniform int shore_count = 0;
uniform vec4 shores[64];
instance uniform vec2 mesh_span = vec2(1.0);
instance uniform float perimeter_wash : hint_range(0.0, 1.0) = 1.0;
instance uniform vec3 discharge = vec3(0.0); // impact centre (local XZ), lip half-width
instance uniform vec4 float_a = vec4(0.0);
instance uniform vec4 float_b = vec4(0.0);

varying vec2 local_metres;
varying vec2 world_xz;
varying flat vec2 half_span;
varying flat float top_face;
varying float box_height;

// Trace the orthographic reflection ray against opaque scene depth. Confidence
// fades at screen edges; the blue pigment stays continuous outside the frame.
vec4 reflected_scene(vec3 start, vec3 direction, mat4 projection, mat4 inverse_projection) {
	vec2 uv = vec2(0.0);
	float travel = .18;
	float step_length = .20;
	float previous = 0.0;
	for (int i=0; i<22; i++) {
		vec3 sample_point = start + direction*travel;
		vec4 projected = projection * vec4(sample_point,1.0);
		uv = projected.xy/projected.w*.5 + .5;
		if (min(uv.x,uv.y)<.002 || max(uv.x,uv.y)>.998) { break; }
		float depth = textureLod(scene_depth,uv,0.0).r;
		vec4 hit = inverse_projection*vec4(uv*2.0-1.0,depth,1.0);
		float gap = hit.z/hit.w - sample_point.z;
		if (gap >= 0.0 && previous < .1 && gap < step_length*1.8+.13) {
			float edge = min(min(uv.x,uv.y),min(1.0-uv.x,1.0-uv.y));
			return vec4(textureLod(scene_color,uv,1.1).rgb, smoothstep(.008,.065,edge));
		}
		previous = gap;
		step_length *= 1.11;
		travel += step_length;
	}
	return vec4(0.0);
}

float contour_distance(vec2 p, vec4 footprint) {
	vec2 h = abs(footprint.zw);
	vec2 offset = abs(p - footprint.xy);
	if (footprint.w < 0.0) {
		return (length(offset / h) - 1.0) * min(h.x, h.y);
	}
	float radius = footprint.z < 0.0 ? min(h.x,h.y)*.49 : 0.0;
	vec2 delta = offset - h + radius;
	return length(max(delta,vec2(0.0))) + min(max(delta.x,delta.y),0.0) - radius;
}

// Two cross-faded phases stretch the pigment in the local current. Each
// sample resets only when its contribution has faded to zero.
vec3 flowing_paint(vec2 uv, vec2 velocity, float cycle) {
	float phase = fract(cycle);
	vec2 drift = velocity * (phase-.5);
	vec3 first = texture(pigment,uv-drift).rgb;
	vec3 second = texture(pigment,uv-velocity*(fract(phase+.5)-.5)).rgb;
	return mix(second,first,1.-abs(2.*phase-1.));
}

void vertex() {
	vec2 scale_xz = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
	half_span = 0.5 * mesh_span * scale_xz;
	local_metres = VERTEX.xz * scale_xz;
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float amplitude = min(0.049, half_span.y*.013);
	VERTEX.y += shore_wave(world_xz,amplitude,TIME) / max(length(MODEL_MATRIX[1].xyz),.001);
	box_height = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	top_face = max(0.0, NORMAL.y);
}

void fragment() {
	float t = TIME * flow_speed;
	vec2 p = world_xz;
	vec2 advected = p - vec2(t * 0.72, t * 0.12);
	vec2 bend = texture(patterns, p * 0.077 + vec2(-t * 0.017, t * 0.008)).rb - 0.5;
	vec2 current = advected + bend * vec2(1.34, 0.95);
	vec2 sweep = texture(patterns, current * vec2(0.115, 0.205)).rb;
	vec2 edge_dist = half_span - abs(local_metres);
	float shore = mix(1000.0, min(edge_dist.x, edge_dist.y), perimeter_wash);
	vec4 nearest = vec4(0.);
	for (int i=0; i<shore_count; i++) {
		float d = contour_distance(local_metres,shores[i]);
		if (d < shore) { shore = d; nearest = shores[i]; }
	}
	if (float_a.z > 0.) {
		float d = contour_distance(local_metres,float_a);
		if (d < shore) { shore = d; nearest = float_a; }
	}
	if (float_b.z > 0.) {
		float d = contour_distance(local_metres,float_b);
		if (d < shore) { shore = d; nearest = float_b; }
	}
	// Bend brushstrokes along the nearest solid. The actual direction of
	// its bank, quay corner or boulder sets the local shear and lee eddy.
	vec2 shore_normal = edge_dist.x < edge_dist.y ? vec2(-sign(local_metres.x),0.) :
		vec2(0.,-sign(local_metres.y));
	if (nearest.z != 0.) {
		shore_normal = vec2(contour_distance(local_metres+vec2(.035,0.),nearest)-shore,
			contour_distance(local_metres+vec2(0.,.035),nearest)-shore);
		shore_normal /= max(length(shore_normal),.0001);
	}
	shore = max(shore, 0.0);

	float shallows = 1.0 - smoothstep(0.06, 1.55, shore);
	vec2 paint_uv = p*vec2(.146,.157) - vec2(t*.048,t*.009) + .083*bend;
	vec2 brush_flow = vec2(.23,.046) + .35*bend;
	vec2 bank_tangent = vec2(-shore_normal.y,shore_normal.x);
	float pulse = sin(t*1.05 + dot(p,vec2(.73,.81)) + 3.7*sweep.x);
	vec2 shear_flow = bank_tangent*(dot(brush_flow,bank_tangent)+.10*pulse);
	brush_flow = mix(brush_flow,shear_flow,shallows*.88);
	paint_uv += shallows*(shore_normal*(.051+.029*pulse) + bank_tangent*.033*(shore_normal.x*.16-shore_normal.y*.98));
	vec3 brush = flowing_paint(paint_uv,brush_flow,t*.22 + .29*sweep.y);
	float pigment_value = dot(brush,vec3(.21,.62,.17));
	float open_light = smoothstep(.021,.29,pigment_value);
	vec3 water = brush * mix(vec3(.86,1.04,1.08),vec3(1.02,1.06,.98),open_light);
	water = mix(water,shoal.rgb*.45,shallows*(.15+.18*sweep.x)*(1.-open_light));

	float wave = sin(current.y*4.5 + sweep.x*6.2 + current.x*.67);
	float crossing = sin(current.x*1.8-current.y*3.1+sweep.y*4.0+t*.29);
	vec3 normal_world = normalize(vec3(.054*crossing+.07*bend.x,1.,.069*wave+.09*bend.y));
	vec3 ray = reflect(-VIEW,mat3(VIEW_MATRIX)*normal_world);
	vec4 reflected = reflected_scene(VERTEX,ray,PROJECTION_MATRIX,INV_PROJECTION_MATRIX);
	float value = dot(reflected.rgb,vec3(.22,.64,.14));
	vec3 ink = mix(channel.rgb*.24,reflected.rgb*vec3(.37,.52,.64),smoothstep(.02,.47,value));
	water = mix(water,ink,reflected.a*(.57-.36*open_light)*top_face);

	float shear = texture(patterns,current*.24+bend*.17).b;
	vec2 foam_uv = vec2(.31*p.x-.08*p.y,.14*p.x+.41*p.y)
		+ .19*bend - vec2(.088*t,.030*t);
	vec3 residue = flowing_paint(foam_uv,brush_flow*.83,t*.31+.26*shear);
	float soft_brush = smoothstep(.033,.32,dot(residue,vec3(.22,.63,.15)));
	float eddy = smoothstep(.30,.76,shear + .09*crossing);
	float drift = .5+.5*sin(2.1*t+.99*p.x+.36*p.y+5.4*bend.y);
	float contact = 1.-smoothstep(.012,.055+.13*eddy+.067*drift,shore);
	float tail = 1.-smoothstep(.036,.22+.59*eddy,shore);
	float foam = tail*soft_brush*(.30+.65*eddy) + contact*(.10+.23*eddy);
	water = mix(water,reflected_sky.rgb*.47,tail*(.11+.13*soft_brush));
	if (discharge.z>0.) {
		vec2 delta = local_metres-discharge.xy;
		vec2 plunge = vec2(delta.x/discharge.z,(delta.y-.29)/.74);
		plunge.x += .22*sin(plunge.y*2.8-t*1.4) + .28*bend.x;
		float radius = length(plunge)+.18*crossing;
		float air = 1.-smoothstep(.06,1.57,radius);
		float drift_tail = 1.-smoothstep(.63,2.45,length(plunge*vec2(1.,.74)));
		vec3 churn = flowing_paint(plunge*.48+.21*bend-vec2(t*.048,t*.17),
			vec2(-.18*plunge.y,.22*plunge.x),t*.55);
		float fleeces = smoothstep(.023,.34,dot(churn,vec3(.22,.63,.15))+.085*air);
		water = mix(water,shoal.rgb*.62,drift_tail*(.24+.38*air));
		foam = max(foam, fleeces*(.43*drift_tail+.55*air) + .27*air*air);
	}
	foam = clamp(foam,0.,1.);
	water = mix(water,mix(reflected_sky.rgb*.84,wash.rgb*.72,foam),foam);
	vec3 side = mix(channel.rgb*.60, shoal.rgb*.72, smoothstep(-1.1,.8,box_height));
	ALBEDO = mix(side, water, top_face);
	NORMAL_MAP = vec3(.5+.037*(sweep.x-.5), .5+.04*wave, 1.0);
	ROUGHNESS = mix(.43,.80,foam);
	SPECULAR = .17;
	// Under a shallow edge the actual submerged silt or stone remains visible.
	// Use scene depth so this follows the mesh silhouette, including its small notches.
	float bottom_depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	vec4 bottom = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1.,bottom_depth,1.);
	float water_path = max(0.,VERTEX.z-bottom.z/bottom.w);
	float near_bank = 1.-smoothstep(.12,.50,shore);
	float translucent_edge = near_bank*(1.-smoothstep(.018,.21+.065*shear,water_path));
	ALPHA = 1.-top_face*translucent_edge*(.74-.39*foam);
}
