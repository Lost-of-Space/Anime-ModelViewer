shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
uniform sampler2D paint : source_color, hint_default_white;
uniform float width=1.;
uniform vec3 ink : source_color = vec3(.16,.12,.25);
void vertex(){
	vec4 clip=PROJECTION_MATRIX*MODELVIEW_MATRIX*vec4(VERTEX,1.);
	vec3 n=normalize(MODELVIEW_NORMAL_MATRIX*NORMAL);
	vec2 outwards=n.xy/max(.28,length(n.xy));
	clip.xy+=outwards*width*2.*clip.w/VIEWPORT_SIZE;
	clip.z-=.00012*clip.w;
	POSITION=clip;
}
void fragment(){
	vec4 base=texture(paint,UV);
	if(base.a<.4) discard;
	ALBEDO=mix(ink,base.rgb,.24);
}
