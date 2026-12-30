shader_type spatial;
render_mode unshaded, cull_disabled, blend_mul, depth_draw_never, fog_disabled, shadows_disabled;
// Shadow of the lashes on the eye. The eye stays visible under it.
void fragment(){
	ALBEDO=vec3(.66,.56,.74);
}
