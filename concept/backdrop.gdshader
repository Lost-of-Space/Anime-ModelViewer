shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
uniform float orbit;
void vertex(){POSITION=vec4(VERTEX.xy,-1.,1.);}
void fragment(){
	vec2 p = SCREEN_UV;
	vec2 v = p - vec2(.425,.45);
	vec3 c = mix(vec3(.76,.79,.82),vec3(.994),exp(-dot(v,v)*6.));
	float u = p.x + .04*sin(orbit) + .065*sin(p.y*5.+orbit*.25);
	float w = u-.19*p.y;
	float fold = fract(w*5.);
	c += (smoothstep(.2,1.,fold)*.114-.06)*smoothstep(.13,.46,abs(v.x));
	c = mix(c,vec3(.94,.94,.945),smoothstep(.72,1.,p.y)*.72);
	ALBEDO=OUTPUT_IS_SRGB?c:pow(c,vec3(2.2));
}
