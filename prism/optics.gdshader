shader_type canvas_item;
render_mode unshaded;
#include "res://acrylic.gdshaderinc"
uniform float heat;
uniform float push;
uniform float bend=1.;
uniform vec2 flow;
uniform int kind;
uniform float pad=22.;
uniform float lamp=0.0;

float bell(float x){return exp(-x*x);}
vec3 transmission(vec2 uv,vec2 slope,float lod,float thickness,vec2 pixel){
	vec3 n=normalize(vec3(slope,1.));
	vec3 incident=vec3(0.,0.,-1.);
	vec3 a=refract(incident,n,1./1.496);
	vec3 b=refract(incident,n,1./1.515);
	vec3 c=refract(incident,n,1./1.538);
	vec2 k=pixel*thickness;
	return vec3(textureLod(scene,uv-k*a.xy/a.z,lod).r,
		textureLod(scene,uv-k*b.xy/b.z,lod).g,
		textureLod(scene,uv-k*c.xy/c.z,lod).b);
}
float strip(vec3 ray,vec3 axis,float w,float h){
	vec3 side=normalize(cross(axis,vec3(0.,1.,0.)));
	vec3 up=cross(side,axis);
	vec2 d=abs(vec2(dot(ray,side),dot(ray,up)));
	return (1.-smoothstep(w,w+.11,d.x))*(1.-smoothstep(h,h+.09,d.y))*smoothstep(.1,.6,dot(ray,axis));
}
void fragment(){
	bool panel=kind==0;
	bool knob=kind==5;
	bool tinted=kind==4;
	bool dark=kind==2;
	vec2 half_size=extent*.5-pad;
	vec2 p=(UV-.5)*extent;
	vec2 px=SCREEN_UV/SCREEN_PIXEL_SIZE;
	vec2 mouse=pointer-px;
	float spot=exp(-dot(mouse,mouse)/(panel?18000.:5700.));
	float r=panel?29.:min(half_size.x,half_size.y);
	float rim=panel?11.:min(9.,r*.68);
	vec2 q=p-flow*2.;
	float d=sdf(q,half_size,r)-(heat+spot-2.*push)*(panel?.38:1.);
	vec2 grad=normalize(sign(q)*max(abs(q)-half_size+r,vec2(0.))+.0001);
	float u=clamp(1.+d/rim,0.,.998);
	float z=sqrt(1.-u*u);
	// Circular cross-section on the bevel, with a shallow crown across the face.
	vec2 slope=grad*u/max(.07,z)+p/half_size*(panel?.018:.105);
	if(knob){
		float rr=length(q);
		float ring=(rr-r*.69)/(r*.22);
		slope+=grad*ring*bell(ring)*3.4;
	}
	slope+=.12*flow-.075*normalize(mouse+.0001)*spot;
	vec3 n=normalize(vec3(slope,1.));
	vec3 ray=reflect(vec3(0.,0.,-1.),n);
	float fresnel=.042+.958*pow(1.-n.z,5.);
	float travel=(panel?43.:21.)*bend*(1.+.33*heat+.5*length(flow));
	float blur=mix(panel?4.3:3.4,1.,smoothstep(.05,.92,u));
	vec3 base=transmission(SCREEN_UV,slope,blur,travel,SCREEN_PIXEL_SIZE);
	vec3 col=mix(base,vec3(.98,.99,1.),panel?.32:.42);
	if(dark) col=vec3(.097,.093,.146)+.046*base;
	if(tinted) col=mix(vec3(.09,.71,.68),vec3(.69,1.,.92),.45+.48*sin(p.y*.105))*.73+.22*base;
	if(knob) col=mix(col,vec3(.39,.68,.76),.28);
	if(kind==3) col=mix(col,vec3(1.),.5);
	float phase=dot(grad,vec2(.58,.82))+lamp+.55*spot;
	vec3 spectrum=.53+.47*cos(phase*5.+vec3(0.,2.,4.)+UV.y*3.);
	vec2 light_dir=vec2(sin(lamp-.66),-cos(lamp-.66));
	vec3 key=normalize(vec3(light_dir+flow*.3,.42));
	vec3 cursor=normalize(vec3(mouse,78.));
	float source=strip(ray,key,.30,.5)+.72*strip(ray,normalize(vec3(-light_dir.y, -light_dir.x,.32)),.18,.48);
	float reflection=pow(max(0.,dot(ray,cursor)),38.)*spot;
	float facing=dot(n.xy,key.xy);
	col*=1.-.22*bell((d+rim*.69)/3.)-.1*u;
	col+=spectrum*(.11*u+.036*heat)+.036*spot;
	col=mix(col,vec3(.84,.92,1.),fresnel*.78);
	float streak=pow(abs(dot(grad,light_dir)),6.);
	col+=(.25+.51*streak)*source+reflection*.65;
	col+=bell((d+1.55)/1.28)*(.11+.63*streak+.21*spot);
	col+=bell((d+rim*.77)/1.8)*(.055+.26*max(0.,-facing));
	if(knob) col+=spectrum*.18*bell((length(q)-r*.68)/6.);
	// Soft cast shadow and a narrow pool of concentrated light on the far edge.
	vec2 offset=-light_dir*(panel?26.:9.);
	float sd=sdf(p-offset*(1.-.55*push)-flow*4.,half_size,r);
	float sh=(panel?.35:.24)*(1.-smoothstep(-rim,panel?29.:14.,sd));
	vec3 shade=vec3(.12,.17,.25);
	float focus=bell((d-3.)/9.)*smoothstep(.04,.95,-dot(grad,key.xy));
	if(tinted||dark||knob){
		sh+=focus*.47;
		shade=mix(shade,tinted?vec3(.36,1.,.94):(dark?vec3(.78,.58,1.):vec3(.6,.99,1.)),min(1.,focus*1.35));
		col+=focus*vec3(.25,.20,.32);
	}
	col=1.-(1.-min(col,vec3(.88)))*exp(-max(col-.88,vec3(0.))*7.);
	float coverage=1.-smoothstep(-1.,0.,d);
	COLOR=vec4(mix(shade,col,coverage),max(coverage,sh)*COLOR.a);
}
