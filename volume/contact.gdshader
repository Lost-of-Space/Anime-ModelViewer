shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform float lift=0.;
void fragment(){
	vec2 p=UV-.5;
	float ao=exp(-dot(p,p)*17.);
	ALBEDO=vec3(.11,.08,.23);
	ALPHA=.34*ao*exp(-lift*12.);
}
