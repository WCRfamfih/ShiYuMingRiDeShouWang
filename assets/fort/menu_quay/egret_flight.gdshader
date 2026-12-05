shader_type spatial;
render_mode cull_disabled;
instance uniform float phase = 0.0;
// A wide circuit carries the birds momentarily behind the roof and trees.
void vertex() {
	float t = TIME * .145 + phase;
	float beat = TIME * 4.4 + 7.1 * phase;
	float tip = smoothstep(.055,.83,abs(VERTEX.z));
	float flap = .36 * sin(beat) * (.54+.46*smoothstep(-.2,.65,sin(.41*TIME+phase)));
	VERTEX.y += tip*(flap-.054);
	float heading = atan(2.55*cos(t), -5.5*sin(t));
	mat2 turn = mat2(vec2(cos(heading), sin(heading)),vec2(-sin(heading),cos(heading)));
	VERTEX.xz = turn * VERTEX.xz + vec2(5.5*cos(t),2.55*sin(t));
	NORMAL.xz = turn * NORMAL.xz;
	VERTEX.y += .18*sin(t+.5)+.043*sin(beat);
}
void fragment() {
	ALBEDO = pow(COLOR.rgb,vec3(2.2));
	ROUGHNESS = .90;
}
