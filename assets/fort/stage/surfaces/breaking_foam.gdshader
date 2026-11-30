shader_type spatial;
render_mode cull_disabled;
uniform sampler2D patterns : repeat_enable, filter_linear_mipmap;
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 pool;
varying float ridge;

void vertex() {
	float x = UV.x*2.0-1.0;
	float z = UV.y;
	float pulse = sin(x*5.8-TIME*3.1) + .44*sin(12.4*x+TIME*2.1);
	float leading = .36 + .115*pulse;
	float offset = (z-leading)/(.18+.04*sin(x*8.-TIME*3.1));
	ridge = exp(-offset*offset) * (.62+.24*pulse) * (1.-pow(abs(x),3.));
	VERTEX = vec3(x*(1.44+.038*pulse), .023+.31*ridge,
		z*1.11-.34+.072*sin(x*6.1+TIME*2.9));
	NORMAL = normalize(vec3(-.12*cos(x*5.8-TIME*3.1),1.,offset*ridge*1.66));
	pool = vec2(x,z);
}

void fragment() {
	vec2 swell = texture(patterns,pool*vec2(.41,.52)-vec2(.02,.16)*TIME).rb-.5;
	vec2 uv = pool*vec2(.42,.72)+.13*swell-vec2(.021,.21)*TIME;
	vec3 whorl = texture(pigment,uv).rgb;
	float wet = dot(whorl,vec3(.22,.63,.15));
	float veil = smoothstep(.012,.26,wet+.16*ridge);
	float border = (1.-smoothstep(.76,1.04,abs(pool.x)+.21*swell.x))
		* smoothstep(-.05,.22,pool.y+.12*swell.x)
		* (1.-smoothstep(.62,1.,pool.y+.21*swell.y));
	vec3 underside = mix(vec3(.055,.16,.22),vec3(.20,.39,.45),veil);
	vec3 foam = mix(underside,vec3(.62,.76,.77),smoothstep(.17,.94,ridge*.66+veil*.71));
	ALBEDO = foam;
	ALPHA = border*clamp(.14+.55*ridge+.68*veil,0.,.98);
	ROUGHNESS = .83;
	SPECULAR = .11;
}
