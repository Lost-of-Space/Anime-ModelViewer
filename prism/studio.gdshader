shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
uniform float orbit;
#include "res://prism/studio.gdshaderinc"
void vertex(){POSITION=vec4(VERTEX.xy,-1.,1.);}
void fragment(){
	vec3 col=studio(SCREEN_UV,orbit);
	ALBEDO=OUTPUT_IS_SRGB?col:pow(col,vec3(2.2));
}
