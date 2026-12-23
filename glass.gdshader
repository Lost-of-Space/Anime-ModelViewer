shader_type canvas_item;
render_mode unshaded;
#include "res://acrylic.gdshaderinc"
uniform float radius = 16.;
void fragment(){
	vec2 p = (UV-.5)*extent;
	vec2 half_size = extent*.5-32.;
	float d = sdf(p,half_size,radius);
	float glow = reveal(SCREEN_UV/SCREEN_PIXEL_SIZE);
	vec3 base = mix(vec3(1.),acrylic(SCREEN_UV,SCREEN_PIXEL_SIZE,.35),.28);
	base += glow*.025;
	float outside = sdf(p-vec2(1.,5.),half_size,radius);
	float shadow = .14*(1.-smoothstep(-10.,19.,outside));
	float a = 1.-smoothstep(-1.,0.,d);
	COLOR = vec4(mix(vec3(.17,.18,.21),base,a),max(a,shadow)*COLOR.a);
}
