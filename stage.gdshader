shader_type spatial;
render_mode unshaded, cull_disabled;
void fragment(){
	vec2 p = UV-.5;
	float r = length(p);
	float a = atan(p.x,p.y);
	float w = max(fwidth(r),.0006);
	float ring = 1.-smoothstep(.0005,w+.0005,abs(r-.382));
	float tick = abs(fract(a*15.27887+.5)-.5);
	float marks = (1.-smoothstep(.035,.035+min(.48,w*40.),tick))*smoothstep(.345,.35,r)*(1.-smoothstep(.373,.38,r));
	float accent = (1.-smoothstep(.003,.003+w,abs(r-.382)))*(1.-smoothstep(.17,.18,abs(a)));
	if (ring+.9*marks+accent < .38) discard;
	ALBEDO = mix(vec3(.62,.65,.72),vec3(.18,.19,.21),accent);
}
