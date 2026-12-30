shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
uniform sampler2D paint : source_color, hint_default_white;
uniform float width=1.;
uniform bool evened=true;
void vertex(){
	// The evened normal keeps the line closed at hard edges.
	vec4 clip=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.);
	vec3 n=normalize(MODELVIEW_NORMAL_MATRIX*(evened?TANGENT:NORMAL));
	vec2 outwards=n.xy/max(.35,length(n.xy));
	// Thinner from afar, never thinner than a pixel needs.
	float pixels=width*clamp(VIEWPORT_SIZE.y/900.,.8,2.)*clamp(4.6/clip.w,.7,1.9);
	clip.xy+=outwards*pixels*2.*clip.w/VIEWPORT_SIZE;
	clip.z-=.00016*clip.w;
	POSITION=clip;
}
void fragment(){
	vec4 base=texture(paint,UV);
	if(base.a<.4) discard;
	// The line is a deep shade of the colour next to it.
	float luma=dot(base.rgb,vec3(.3,.55,.15));
	vec3 deep=max(mix(vec3(luma),base.rgb,1.9),vec3(0.));
	ALBEDO=mix(vec3(.10,.08,.16),deep*vec3(.56,.44,.58),.6);
}
