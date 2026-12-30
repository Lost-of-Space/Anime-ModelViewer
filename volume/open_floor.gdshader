shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
#include "res://prism/studio.gdshaderinc"
uniform float orbit;
uniform vec2 center;       // where the character stands, world
uniform vec2 origin;       // where the pattern begins, world
const float TILE=.8;
const float REPEAT=20.;    // tiles until the pattern starts again
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float hash(vec2 p){return fract(sin(dot(p,vec2(12.71,31.17)))*4373.55);}
// Lines of constant width, softened by the size of a pixel.
float grid(vec2 p, float width){
	vec2 d=abs(fract(p+.5)-.5);
	vec2 aa=max(fwidth(p),vec2(.0005));
	vec2 wide=max(vec2(width),aa);
	vec2 line=(1.-smoothstep(wide-aa*.5,wide+aa*.5,d))*clamp(width/wide,0.,1.);
	return max(line.x,line.y)*(1.-smoothstep(.12,.45,max(aa.x,aa.y)));
}
void fragment(){
	vec3 col=studio(SCREEN_UV,orbit);
	vec2 away=world.xz-center;
	float d=length(away);
	float near=1.-smoothstep(2.6,10.5,d);
	vec2 p=(world.xz-origin)/TILE;
	vec2 cell=mod(floor(p),REPEAT);
	float fine=max(fwidth(p.x),fwidth(p.y));
	// Large slabs that differ a little, joints between them, a mark on every fourth.
	float tone=(hash(cell)-.5)*(1.-smoothstep(.3,1.2,fine));
	col*=1.-near*(.055+.05*tone);
	col=mix(col,vec3(.41,.45,.55),near*.34*grid(p,.008));
	vec2 q=abs(mod(p+2.,4.)-2.);
	vec2 aa=max(fwidth(p),vec2(.001));
	float cross_mark=max((1.-smoothstep(.022,.022+aa.x,q.x))*(1.-smoothstep(.15,.15+aa.y,q.y)),(1.-smoothstep(.022,.022+aa.y,q.y))*(1.-smoothstep(.15,.15+aa.x,q.x)));
	col=mix(col,vec3(.25,.28,.38),near*.72*cross_mark*(1.-smoothstep(.05,.3,fine)));
	// She stands on the floor, not in front of it.
	col*=1.-.07*exp(-d*d*1.1);
	ALBEDO=OUTPUT_IS_SRGB?col:pow(max(col,vec3(0.)),vec3(2.2));
}
