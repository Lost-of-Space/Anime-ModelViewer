shader_type canvas_item;
render_mode unshaded;
#include "res://acrylic.gdshaderinc"
uniform float heat;
uniform float push;
uniform float bend = 1.;
uniform vec2 flow;
uniform int kind;
void fragment(){
	vec2 p = (UV-.5)*extent;
	vec2 halfsize = extent*.5-22.;
	float r = kind==0 ? 17. : min(10.,halfsize.y);
	vec2 delta = pointer-SCREEN_UV/SCREEN_PIXEL_SIZE;
	float spot = exp(-dot(delta,delta)/(kind==0?15000.:3500.));
	float motion = min(1.,length(flow));
	float swell = (heat*1.6+spot*1.8-push*2.5)*(kind==0?.42:1.);
	vec2 q = p-flow*min(4.,length(p)*.035);
	float d = sdf(q,halfsize,r)-swell;
	vec2 normal = normalize(sign(q)*max(abs(q)-halfsize+r,vec2(0.))+.0001);
	float rim = smoothstep(-r,0.,d);
	float power = (9.+heat*8.+motion*12.+push*9.)*bend;
	vec2 uv = SCREEN_UV - (normal*rim*power + flow*5. + delta*spot*.08*heat)*SCREEN_PIXEL_SIZE;
	float lod = mix(kind==0?3.65:2.1,1.,rim)+motion*.6+heat*.35;
	vec3 back = textureLod(scene,uv,lod).rgb;
	float shine = pow(max(0.,dot(normal,normalize(delta+.01))),4.);
	float glint = pow(abs(dot(normal,vec2(.65,.76))),6.);
	vec3 col = mix(back,vec3(1.),kind==0?.48:.6);
	if(kind==2) col = mix(back,vec3(.095,.107,.134),.94);
	if(kind==3) col = mix(back,vec3(.78,.9,.95),.49);
	col += .042*(.5-UV.y)+spot*(.09+heat*.09)+heat*.024;
	col *= 1.-(.14+push*.08)*exp(-abs(d+4.)*.48);
	col += (.17+.38*glint+.55*spot+shine*.19)*exp(-abs(d+1.55)*.96);
	col += vec3(.07,.105,.13)*rim*spot;
	float sd = sdf(p-vec2(3.,6.)*(1.-push*.65)-flow*6.,halfsize,r);
	float shadow = (kind==0?.29:.17)*(1.-smoothstep(-8.,16.,sd));
	float a = 1.-smoothstep(-1.,0.,d);
	COLOR=vec4(mix(vec3(.11,.15,.2),col,a),max(a,shadow)*COLOR.a);
}
