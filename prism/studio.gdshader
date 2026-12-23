shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
uniform float orbit;
void vertex(){POSITION=vec4(VERTEX.xy,-1.,1.);}
void fragment(){
	vec2 p=SCREEN_UV;
	float x=p.x+.06*sin(orbit)+p.y*.12;
	vec3 col=mix(vec3(.96,.9,.85),vec3(.61,.69,.77),smoothstep(.13,1.1,x));
	col+=vec3(.115,.13,.14)*exp(-dot(p-vec2(.41,.4),p-vec2(.41,.4))*10.);
	float k=x-.11*sin(p.y*3.);
	col-=vec3(.17,.14,.1)*smoothstep(.81,.86,k);
	col+=.16*exp(-pow(abs(k-.884)*58.,2.));
	col+=.07*exp(-pow(abs(x-.17)*32.,2.));
	col=mix(col,vec3(.92,.905,.91),smoothstep(.72,1.08,p.y)*.75);
	ALBEDO=OUTPUT_IS_SRGB?col:pow(col,vec3(2.2));
}
