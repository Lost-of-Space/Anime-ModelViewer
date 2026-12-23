shader_type canvas_item;
render_mode unshaded;
#include "res://acrylic.gdshaderinc"
uniform bool primary;
uniform bool selected;
uniform float hover;
void fragment(){
	vec2 half_size = extent*.5-8.;
	vec2 p = (UV-.5)*extent;
	float d = sdf(p,half_size,8.);
	vec3 base = mix(vec3(.95,.97,1.),vec3(.81,.86,.94),UV.y);
	if(selected) base = mix(vec3(.30,.75,.74),vec3(.62,1.,.95),UV.y);
	if(primary) base = mix(vec3(.09,.1,.16),vec3(.23,.19,.32),UV.y);
	base += hover*vec3(.05,.12,.11);
	float border = exp(-abs(d+1.5));
	vec3 glow = mix(vec3(.82,.66,1.),vec3(.41,1.,.95),UV.x);
	base += border*mix(glow,vec3(1.),.62)*(.4+.4*UV.y);
	float shadow = (selected || primary ? .42 : .18)*exp(-max(sdf(p-vec2(1.,3.),half_size,8.),0.)*.35);
	float a = 1.-smoothstep(-1.,0.,d);
	vec3 shade = primary ? vec3(.49,.25,.89) : (selected ? vec3(.05,.84,.77) : vec3(.2,.25,.43));
	COLOR = vec4(mix(shade,base,a),max(a*(primary || selected ? 1. : .68+hover*.25),shadow)*COLOR.a);
}
