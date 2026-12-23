shader_type canvas_item;
render_mode unshaded;
#include "res://acrylic.gdshaderinc"
uniform float heat;
uniform float push;
uniform float bend=1.;
uniform vec2 flow;
uniform int kind;
uniform float pad;
uniform float lamp;
uniform vec4 shapes[8]; // center and half-extents in panel coordinates
uniform vec4 state[8]; // height, opacity, finish, reserved

float bell(float x) { return exp(-x*x); }
vec3 through(vec2 uv,vec2 path,float lod){
	vec3 a=textureLod(scene,uv+path*.976,lod).rgb;
	vec3 b=textureLod(scene,uv+path,lod).rgb;
	vec3 c=textureLod(scene,uv+path*1.027,lod).rgb;
	return vec3(a.r,b.g,c.b);
}

// Project the controls onto the receiver behind the slab. Evaluate at
// the refracted hit, so the bevel bends the shadows as well as the scene.
vec3 receiver(vec3 background,vec2 hit,vec2 light){
	vec3 col=background;
	for(int i=0;i<8;i++){
		vec4 s=shapes[i];
		vec2 v=hit-s.xy;
		if(any(greaterThan(abs(v),s.zw+vec2(46.))) || state[i].y<.001) continue;
		float h=state[i].x;
		float type=state[i].z;
		vec2 off=light*h;
		float r=min(s.z,s.w);
		float sd=sdf(v+off,s.zw,r);
		float blur=3.+.73*h;
		float density=1.-smoothstep(-blur,blur,sd);
		float inner=sdf(v+off*.49,s.zw,r);
		float penumbra=1.-smoothstep(-6.,13.,inner);
		float visibility=state[i].y;
		col*=1.-vec3(.54,.47,.37)*(.64*density+.36*penumbra)*visibility;
		vec3 tint=type==2.?vec3(.64,.31,.99):(type>=4.?vec3(.15,.97,.9):vec3(.75,.87,.96));
		float caustic=bell((sd+2.)/(blur*.73))*smoothstep(.0,.85,dot(-light,v/s.zw));
		col+=tint*caustic*visibility*(type==1.?.13:.46);
	}
	return col;
}
void fragment(){
	bool panel=kind==0;
	bool knob=kind==5;
	vec2 halfbox=extent*.5-pad;
	vec2 p=(UV-.5)*extent;
	vec2 pointer_delta=(pointer-SCREEN_UV/SCREEN_PIXEL_SIZE);
	vec2 mouse=pointer_delta/vec2(205.,128.);
	float reach=exp(-dot(mouse,mouse));
	vec2 light=vec2(sin(lamp-.66),-cos(lamp-.66));
	float r=panel?30.:min(halfbox.x,halfbox.y);
	float rim=panel?16.:min(9.,r*.74);
	vec2 q=p-flow*(panel?.8:1.);
	float d=sdf(q,halfbox,r)-(heat-1.35*push)*(panel?.2:1.2);
	vec2 grad=normalize(sign(q)*max(abs(q)-halfbox+r,vec2(0.))+.0001);
	float u=clamp(1.+d/rim,0.,.999);
	float z=sqrt(1.-u*u);
	vec2 slope=grad*u/max(.04,z)+p/halfbox*(panel?.014:.076);
	if(knob){
		float t=(length(q)-r*.69)/(r*.22);
		slope+=grad*t*bell(t)*3.4;
	}
	slope+=flow*.036-mouse*reach*.09;
	vec3 n=normalize(vec3(slope,1.));
	vec3 ray=reflect(vec3(0.,0.,-1.),n);
	vec3 inside=refract(vec3(0.,0.,-1.),n,1./1.504);
	float travel=(panel?37.:17.)*bend*(.76+.24*z+.1*heat+.16*length(flow));
	vec2 path=inside.xy*travel/max(.38,-inside.z);
	float lod=mix(panel?1.23:1.42,.48,u);
	vec3 col=through(SCREEN_UV,path*SCREEN_PIXEL_SIZE,lod);
	if(panel){
		col=receiver(col,p+halfbox+path,light);
		// A second reflection displaced along the inner edge of the glass.
		vec2 bounce=path+grad*(8.+9.*u);
		vec3 reflected=textureLod(scene,SCREEN_UV+bounce*SCREEN_PIXEL_SIZE,.85).rgb;
		col=mix(col,reflected,.46*bell((d+4.)/2.9));
		col=mix(col,vec3(.965,.978,.994),.15+.12*(1.-u));
	}else{
		col=mix(col,vec3(.97,.986,1.),.43);
		if(kind==2) col=vec3(.09,.088,.132)+.064*col;
		if(kind==4) col=mix(col,mix(vec3(.08,.64,.62),vec3(.65,1.,.91),.5+.45*sin(p.y*.102)),.74);
		if(kind==3) col=mix(col,vec3(1.),.58);
		if(knob) col=mix(col,vec3(.43,.74,.79),.28);
	}
	// A moving strip of reflected light, confined to curved surfaces.
	float edge=smoothstep(.025,.66,u);
	vec2 lamp_dir=normalize(light+.25*flow+.48*mouse*reach);
	float facing=dot(grad,lamp_dir);
	float key=pow(max(0.,facing),6.);
	float fill=pow(max(0.,-facing),8.);
	float fresnel=.04+.96*pow(1.-n.z,5.);
	float strip=bell((ray.z-.43)/.25);
	float sweep=bell((mouse.x*.76+mouse.y*.65)*1.9)*reach;
	vec3 prism=.5+.5*cos((u*5.+facing*3.+lamp)+vec3(0.,2.,4.));
	col*=1.-.24*bell((d+rim*.57)/2.5)-.14*edge;
	col+=prism*(.11*edge+.035*heat*edge);
	col+=.028*reach+.02*heat;
	col+=strip*(.81*key+.61*fill+.26*sweep);
	col=mix(col,vec3(.84,.92,1.),fresnel*.85);
	col+=bell((d+1.6)/1.32)*(.15+.65*key+.31*fill+.25*sweep);
	col+=bell((d+rim*.86)/1.5)*(.052+.2*fill+.11*sweep);
	if(knob) col+=prism*.16*bell((length(q)-r*.68)/5.);
	col=1.-(1.-min(col,vec3(.9)))*exp(-max(col-.9,vec3(0.))*8.);
	float sd=sdf(p+light*(panel?25.:6.),halfbox,r);
	float shadow=panel?.36*(1.-smoothstep(-16.,28.,sd)):.13*(1.-smoothstep(-3.,9.,sd));
	float a=1.-smoothstep(-1.,0.,d);
	COLOR=vec4(mix(vec3(.105,.15,.21),col,a),max(a,shadow)*COLOR.a);
}
