shader_type canvas_item;
render_mode unshaded;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float pulp(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x),
		mix(hash(i + vec2(0,1)), hash(i + 1.), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float grain = pulp(uv * vec2(460.,730.));
	float fiber = pulp(uv * vec2(145.,800.));
	float tooth = pulp(uv * vec2(9.,180.));
	float edge = .985 - .43 * pow(abs(uv.y - .47), 1.85) + .005*(tooth-.5) + .002*(grain-.5);
	float distance_to_edge = edge - uv.x;
	// The sheet stays still while a little pigment diffuses along its fibres.
	vec2 flow = vec2(sin(TIME*.14), cos(TIME*.10)) * .028;
	vec2 warp = vec2(pulp(uv*4.), pulp(uv*4.+7.));
	float wash = pulp(uv*vec2(3.,5.) + warp*.85 + flow);
	float pigment = .62*wash + .25*pulp(uv*vec2(8.,16.)+warp) + .13*fiber;
	vec3 paper = mix(vec3(.48,.115,.108),vec3(.76,.235,.195),pigment);
	paper += .032*(grain-.5) + .017*(fiber-.5);
	// Two ink-wash ridgelines along the foot of the sheet.
	float ridge = .91 + .038*sin(uv.x*4.8+.7) + .033*pulp(vec2(uv.x*10.,1.)) + .006*tooth;
	float near_ridge = .96 + .031*sin(uv.x*6.-1.) + .012*pulp(vec2(uv.x*16.,3.));
	float ink = .095*smoothstep(ridge-.009,ridge+.009,uv.y) + .115*smoothstep(near_ridge-.005,near_ridge+.01,uv.y);
	paper = mix(paper,vec3(.23,.045,.055),ink*(.7+.45*wash));
	paper -= .035*exp(-abs(distance_to_edge)*75.);
	float sheet = smoothstep(-.0015,.0015,distance_to_edge);
	float shadow = .15*exp(-max(-distance_to_edge,0.)*110.);
	COLOR = vec4(mix(vec3(.18,.15,.12),paper,sheet),max(shadow,sheet));
}
