shader_type canvas_item;
uniform float spread : hint_range(0,1.3) = 0.0;
void fragment(){
	float edge=UV.x*.76+UV.y*.16+.055*sin(UV.y*31.+sin(UV.x*17.))+.03*sin(UV.y*109.);
	COLOR=vec4(mix(vec3(.99,.946,.85), vec3(1.,.74,.56), smoothstep(.18,.55,COLOR.r-COLOR.g)),COLOR.a*smoothstep(edge,edge+.11,spread));
}
