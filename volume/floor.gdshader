shader_type spatial;
render_mode blend_mul, cull_back, ambient_light_disabled, depth_draw_never, fog_disabled;
varying float density;
void fragment(){
	density=1.-smoothstep(.06,.39,length(UV-.5));
	ALBEDO=vec3(1.);
	SPECULAR=0.;
	ALPHA=1.;
}
void light(){
	DIFFUSE_LIGHT+=vec3(1.)-vec3(.34,.32,.25)*density*(1.-ATTENUATION);
}
