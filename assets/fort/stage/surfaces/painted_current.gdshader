shader_type spatial;
render_mode depth_draw_always;
#ifndef DORA_WATER
#define DORA_WATER 0
#endif
#define WATER_SCREEN_REFLECTIONS (CURRENT_RENDERER == RENDERER_FORWARD_PLUS || DORA_WATER)
#include "res://assets/fort/stage/surfaces/shore_wave.gdshaderinc"
#include "res://assets/fort/stage/surfaces/skiff_wave.gdshaderinc"

// Red and blue store independent, tileable flow fields. Green stores distance
// to the warped cell edges that form the open lace inside broken foam.
#if WATER_SCREEN_REFLECTIONS
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
#endif
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D patterns : repeat_enable, filter_linear_mipmap;
uniform vec4 channel : source_color = vec4(0.105, 0.30, 0.39, 1.0);
uniform vec4 shoal : source_color = vec4(0.20, 0.61, 0.64, 1.0);
uniform vec4 reflected_sky : source_color = vec4(0.39, 0.73, 0.76, 1.0);
uniform vec4 wash : source_color = vec4(0.89, 0.96, 0.89, 1.0);
uniform vec4 pigment_tint : source_color = vec4(1.0);
// Horizon direction (XZ) and glint strength (Y), authored for low sunlight.
uniform vec3 sun_glitter = vec3(0.0);
uniform float flow_speed : hint_range(0.0, 2.0) = 0.80;

// Metric coordinates relative to the water mesh. A negative last component
// selects a rounded boulder instead of a rectangular quay.
uniform int shore_count = 0;
uniform vec4 shores[64];
// Each box bounds up to eight static shore influences, including their wash.
uniform int shore_group_count = 0;
uniform vec4 shore_bounds[8];
instance uniform vec2 mesh_span = vec2(1.0);
// For continuous seabed meshes, the opaque depth buffer resolves the actual
// shallows between rocks. Explicit contours still steer flow around structures.
instance uniform float seabed_wash : hint_range(0.0, 1.0) = 0.0;
instance uniform float perimeter_wash : hint_range(0.0, 1.0) = 1.0;
instance uniform vec3 discharge = vec3(0.0); // impact centre (local XZ), lip half-width
instance uniform vec4 float_a = vec4(0.0);
instance uniform vec4 float_b = vec4(0.0);

// On each independent water mesh, at most two moored hulls occupy its surface.
uniform int boat_count = 0;
uniform vec4 boat_frames[2]; // world XZ center, direction of the keel
uniform vec2 boat_levels[2]; // world Y at rest, uniform hull scale
varying flat vec3 boat_swell[2];
varying float surface_world_y;
varying vec2 local_metres;
varying vec2 world_xz;
varying flat vec2 half_span;
varying flat float top_face;
varying float box_height;

// The hosted GL renderer supplies display-space colors. Mix paint and scene
// reflections in linear light, then return to the renderer's output space.
vec3 water_linear(vec3 rgb) {
#if DORA_WATER && CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mix(pow((rgb + 0.055) / 1.055, vec3(2.4)), rgb / 12.92,
		lessThanEqual(rgb, vec3(0.04045)));
#else
	return rgb;
#endif
}

vec3 water_display(vec3 rgb) {
#if DORA_WATER && CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return mix(1.055 * pow(max(rgb, vec3(0.0)), vec3(1.0 / 2.4)) - 0.055,
		rgb * 12.92, lessThanEqual(rgb, vec3(0.0031308)));
#else
	return rgb;
#endif
}

// Trace the orthographic reflection ray against opaque scene depth. Confidence
// fades at screen edges; the blue pigment stays continuous outside the frame.
#if WATER_SCREEN_REFLECTIONS
vec4 reflected_scene(vec3 start, vec3 direction, mat4 projection, mat4 inverse_projection) {
	vec2 uv = vec2(0.0);
	vec4 clip_start = projection * vec4(start, 1.0);
	vec4 clip_direction = projection * vec4(direction, 0.0);
	float travel = .18;
	float step_length = .20;
	float previous = 0.0;
	for (int i=0; i<22; i++) {
		vec4 projected = clip_start + clip_direction * travel;
		uv = projected.xy/projected.w*.5 + .5;
		if (min(uv.x,uv.y)<.002 || max(uv.x,uv.y)>.998) { break; }
		float depth = textureLod(scene_depth,uv,0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		depth = depth * 2.0 - 1.0;
#endif
		vec2 hit_zw = inverse_projection[2].zw * depth + inverse_projection[3].zw;
		float gap = hit_zw.x / hit_zw.y - (start.z + direction.z * travel);
		if (gap >= 0.0 && previous < .1 && gap < step_length*1.8+.13) {
			float edge = min(min(uv.x,uv.y),min(1.0-uv.x,1.0-uv.y));
			return vec4(water_linear(textureLod(scene_color,uv,1.1).rgb), smoothstep(.008,.065,edge));
		}
		previous = gap;
		step_length *= 1.11;
		travel += step_length;
	}
	return vec4(0.0);
}
#endif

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
	vec3 first = water_linear(texture(pigment,uv-drift).rgb);
	vec3 second = water_linear(texture(pigment,uv-velocity*(fract(phase+.5)-.5)).rgb);
	return mix(second,first,1.-abs(2.*phase-1.));
}

void vertex() {
	vec2 scale_xz = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));
	half_span = 0.5 * mesh_span * scale_xz;
	local_metres = VERTEX.xz * scale_xz;
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float amplitude = min(0.049, half_span.y*.013);
	VERTEX.y += shore_wave(world_xz,amplitude,TIME) / max(length(MODEL_MATRIX[1].xyz),.001);
	surface_world_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	for (int i = 0; i < boat_count; i++) {
		boat_swell[i] = skiff_swell(boat_frames[i].xy, boat_frames[i].zw, boat_levels[i].y, amplitude, TIME);
	}
	box_height = VERTEX.y * length(MODEL_MATRIX[1].xyz);
	top_face = max(0.0, NORMAL.y);
}

// Match the clinker planking, rising stems and keel of both skiff models.
bool inside_boat(vec2 point, float water_y, vec4 frame, vec2 level, vec3 swell) {
	vec2 delta = point - frame.xy;
	if (dot(delta, delta) > 7.5 * level.y * level.y) { return false; }
	vec3 relative = vec3(dot(delta, frame.zw), water_y - level.x - swell.z,
		dot(delta, vec2(-frame.w, frame.z)));
	vec3 hull = transpose(skiff_attitude(swell)) * relative / level.y;
	float length_fraction = abs(hull.x) / 2.56;
	if (length_fraction >= 1.0) { return false; }
	float y = hull.y - 0.40 * length_fraction * length_fraction * length_fraction;
	if (y <= -0.20 || y >= 0.40) { return false; }
	float beam = 0.055 + 0.61 * pow(1.0 - pow(length_fraction, 2.1), 0.75);
	float width = y < -0.15 ? 0.255 * (y + 0.20) / 0.05 :
		(y < 0.01 ? mix(0.255, 0.40, (y + 0.15) / 0.16) : 0.40 + 0.60 * (y - 0.01) / 0.39);
	return abs(hull.z) < beam * width;
}

void fragment() {
	for (int i = 0; i < boat_count; i++) {
		if (inside_boat(world_xz, surface_world_y, boat_frames[i], boat_levels[i], boat_swell[i])) { discard; }
	}
	float t = TIME * flow_speed;
	vec2 p = world_xz;
	vec2 advected = p - vec2(t * 0.72, t * 0.12);
	vec2 bend = texture(patterns, p * 0.077 + vec2(-t * 0.017, t * 0.008)).rb - 0.5;
	vec2 current = advected + bend * vec2(1.34, 0.95);
	vec2 sweep = texture(patterns, current * vec2(0.115, 0.205)).rb;
	vec2 edge_dist = half_span - abs(local_metres);
	float shore = mix(1000.0, min(edge_dist.x, edge_dist.y), perimeter_wash);
	vec4 nearest = vec4(0.);
	// Beyond 1.55 m the shore no longer changes paint, foam or opacity.
	// Keep the exact nearest contour in the open-sea seabed treatment as its
	// direction also drives the wash over submerged headlands.
#if DORA_WATER && CURRENT_RENDERER == RENDERER_MOBILE
	// The embedded D3D12 driver rejects the lit pipeline when both indexed
	// shore arrays are accessed. Test each footprint directly on this backend.
	for (int i = 0; i < shore_count; i++) {
		vec4 footprint = shores[i];
		float d = contour_distance(local_metres, footprint);
		if (d < shore) { shore = d; nearest = footprint; }
	}
#else
	for (int first = 0; first < shore_count; first += 8) {
		if (shore_group_count > 0 && seabed_wash == 0.0) {
			vec4 bounds = shore_bounds[first / 8];
			if (any(lessThan(local_metres, bounds.xy)) || any(greaterThan(local_metres, bounds.zw))) {
				continue;
			}
		}
		for (int i = first; i < min(first + 8, shore_count); i++) {
			float d = contour_distance(local_metres, shores[i]);
			if (d < shore) { shore = d; nearest = shores[i]; }
		}
	}
#endif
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

#if WATER_SCREEN_REFLECTIONS
	float bottom_depth = textureLod(scene_depth,SCREEN_UV,0.0).r;
	float bottom_ndc = bottom_depth;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	bottom_ndc = bottom_depth * 2.0 - 1.0;
#endif
	vec4 bottom = INV_PROJECTION_MATRIX * vec4(SCREEN_UV*2.-1.,bottom_ndc,1.);
	float water_path = max(0.,VERTEX.z-bottom.z/bottom.w);
	// In the coastal set only, waves also break where the submerged hillside rises
	// into the displaced surface. Skip the empty far plane.
	if (seabed_wash > 0.0 && bottom_depth > 0.00001) {
		float water_column = water_path * abs((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y);
		shore = min(shore, water_column * 2.8 / seabed_wash);
	}
#endif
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
	vec3 water = water_linear(pigment_tint.rgb) * brush * mix(vec3(.86,1.04,1.08),vec3(1.02,1.06,.98),open_light);
	// Three moving washes retain some of the painted source within each band.
	float body = smoothstep(0.048, 0.077, pigment_value);
	float reflected_band = smoothstep(0.155, 0.205, pigment_value);
	vec3 washes = mix(water_linear(channel.rgb) * 0.68, water_linear(shoal.rgb) * 0.60, body);
	washes = mix(washes, water_linear(reflected_sky.rgb) * 0.88, reflected_band);
	water = mix(water, water_linear(pigment_tint.rgb) * washes, 0.48);
	water = mix(water,water_linear(shoal.rgb)*.45,shallows*(.15+.18*sweep.x)*(1.-open_light));

	float wave = sin(current.y*4.5 + sweep.x*6.2 + current.x*.67);
	float crossing = sin(current.x*1.8-current.y*3.1+sweep.y*4.0+t*.29);
	vec3 normal_world = normalize(vec3(.054*crossing+.07*bend.x,1.,.069*wave+.09*bend.y));
	vec3 ray = reflect(-VIEW,mat3(VIEW_MATRIX)*normal_world);
	vec4 reflected = vec4(0.0);
#if WATER_SCREEN_REFLECTIONS
	reflected = reflected_scene(VERTEX,ray,PROJECTION_MATRIX,INV_PROJECTION_MATRIX);
#endif
	float value = dot(reflected.rgb,vec3(.22,.64,.14));
	vec3 ink = mix(water_linear(channel.rgb)*.24,reflected.rgb*vec3(.37,.52,.64),smoothstep(.02,.47,value));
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
	water = mix(water,water_linear(reflected_sky.rgb)*.47,tail*(.11+.13*soft_brush));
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
		water = mix(water,water_linear(shoal.rgb)*.62,drift_tail*(.24+.38*air));
		foam = max(foam, fleeces*(.43*drift_tail+.55*air) + .27*air*air);
	}
	// Break the wash into a translucent base, a calligraphic crest and
	// ivory flecks. Keep the original moving pigment and the bank contact.
	foam = clamp(foam,0.,1.);
	float crest = smoothstep(0.32, 0.43, foam);
	float fleck = smoothstep(0.58, 0.70, foam);
	foam = foam * 0.38 + crest * 0.38 + fleck * 0.24;
	water = mix(water,mix(water_linear(reflected_sky.rgb)*.84,water_linear(wash.rgb)*.72,foam),foam);
	if (sun_glitter.y > 0.0) {
		vec2 horizon = normalize(sun_glitter.xz);
		vec2 reflected_xz = (mat3(INV_VIEW_MATRIX) * ray).xz;
		float alignment = dot(horizon, normalize(reflected_xz));
		float path = smoothstep(.974, .999, alignment);
		vec2 crosswind = vec2(-horizon.y, horizon.x);
		vec2 facets = vec2(dot(p,crosswind)*.31, dot(p,horizon)*1.34);
		float slope = texture(patterns,facets + bend*.38 + vec2(-.028,.047)*t).r;
		float strokes = smoothstep(.46,.58,slope) * (1.0-smoothstep(.61,.72,slope))
			* smoothstep(.47,.72,shear+.14*wave);
		water += sun_glitter.y * path * (.047 + .95*strokes) * vec3(1.0,.52,.19)
			* (1.0 - reflected.a*.65) * (1.0 - foam);
	}
	vec3 side = mix(water_linear(channel.rgb)*.60, water_linear(shoal.rgb)*.72, smoothstep(-1.1,.8,box_height));
	ALBEDO = water_display(mix(side, water, top_face));
	NORMAL_MAP = vec3(.5+.037*(sweep.x-.5), .5+.04*wave, 1.0);
	ROUGHNESS = mix(.43,.80,foam);
	SPECULAR = .17;
	// Under a shallow edge the actual submerged silt or stone remains visible.
	// Use scene depth so this follows the mesh silhouette, including its small notches.
#if WATER_SCREEN_REFLECTIONS
	float near_bank = 1.-smoothstep(.12,.50,shore);
	float translucent_edge = near_bank*(1.-smoothstep(.018,.21+.065*shear,water_path));
	ALPHA = 1.-top_face*translucent_edge*(.74-.39*foam);
#endif
}
