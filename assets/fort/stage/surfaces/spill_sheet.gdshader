shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D patterns : repeat_enable, filter_linear_mipmap;
uniform float width = 2.35;
uniform float drop = 1.22;
varying vec2 sheet_uv;

void vertex() {
	float across = UV.x * 2.0 - 1.0;
	float fall = UV.y;
	float t = TIME;
	float rib = sin(across*20.1 + sin(across*7.3) + fall*5.0-t*4.1);
	float surge = sin(t*1.63 + across*4.1);
	float split = sin(across*8.7+1.4) + .38*sin(across*15.1-.3);
	float flare = 1.0+.08*fall+.024*rib*fall;
	VERTEX = vec3(across*width*.5*flare,
		drop*(1.-fall*fall) + .038*rib*fall + .022*surge,
		-.63 + 1.66*fall - .27*fall*fall + .061*surge*fall + .105*fall*split);
	NORMAL = normalize(vec3(-.125*rib,1.37-.54*fall,2.*drop*fall));
	sheet_uv = vec2(across, fall);
}

void fragment() {
	vec2 uv = sheet_uv;
	float t = TIME;
	// Accelerate and stretch descending water after it clears the lip.
	float course = uv.y - .29*uv.y*uv.y;
	vec2 turbulence = texture(patterns,vec2(uv.x*.24,course*.54-t*.14)).rb-.5;
	vec2 path = vec2(uv.x*.395+.08*course+.085*turbulence.x,
		course*.91-t*.35+.075*turbulence.y);
	float cycle = fract(t*.51+.31*uv.x);
	vec2 pull = vec2(.038*turbulence.x,.19+.075*turbulence.y);
	vec3 paint = mix(texture(pigment,path-pull*(fract(cycle+.5)-.5)).rgb,
		texture(pigment,path-pull*(cycle-.5)).rgb,1.-abs(2.*cycle-1.));
	float value = dot(paint,vec3(.21,.64,.15));
	float fold = smoothstep(-.29,.33,turbulence.x+.13*sin(uv.x*11.+2.4*uv.y-t*1.8));
	float thin = smoothstep(.56,.99,uv.y);
	float edge = 1.-smoothstep(.81,1.04,abs(uv.x)+turbulence.x*.23+.049*sin(course*13.-t*3.2));
	float lip = (1.-smoothstep(.012,.077,abs(uv.y-.20+.054*turbulence.y)))
		* smoothstep(.10,.43,value);
	float aeration = thin*smoothstep(.041,.31,value+.10*turbulence.y);
	vec3 body = paint * mix(vec3(.66,.78,.83),vec3(1.04,1.09,1.04),fold);
	body *= .38+.62*smoothstep(.025,.37,uv.y);
	ALBEDO = mix(body,vec3(.48,.62,.66),lip*(.06+.20*fold)+aeration*.46);
	ALPHA = edge * mix(.98,.76+.18*fold,thin) * (.88+.12*smoothstep(.016,.16,value));
	ROUGHNESS = .49;
	SPECULAR = .12;
}
