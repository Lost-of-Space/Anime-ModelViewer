shader_type spatial;
render_mode ambient_light_disabled, fog_disabled;
#include "res://volume/studio_light.gdshaderinc"
#include "res://customizer/sport.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec3 fabric : source_color = vec3(.25,.24,.46);
uniform vec3 iris_color : source_color = vec3(.68,.45,.94);
uniform vec3 head_light = vec3(0.,.7,-.7);
uniform bool anime = true;
uniform bool anime_v2 = false;
// 0 suit, 1 face, 2 iris, 3 reflection, 4 sclera, 5 mouth, -1 brows and lashes
uniform int kind;
varying vec3 base;
varying vec3 fill;
varying float metal;
varying float skin;
varying float cheek;

float oval(vec2 p,vec2 radius){
	vec2 q=p/radius;
	return exp(-dot(q,q));
}
float stripe(float dist,float half_size){
	float aa=max(.00015,fwidth(dist)*.6);
	return 1.-smoothstep(half_size-aa,half_size+aa,abs(dist));
}
void fragment(){
	vec4 t=texture(paint,UV);
	if(kind!=0 && t.a<.32) discard;
	vec3 raw=OUTPUT_IS_SRGB?pow(t.rgb,vec3(2.2)):t.rgb;
	vec3 world=normalize(mat3(INV_VIEW_MATRIX)*NORMAL);
	fill=surroundings(world,NORMAL,1.);
	metal=0.;
	skin=0.;
	cheek=0.;
	base=raw;
	if(kind==0){
		// Rest-space coordinates keep the piping attached to the moving suit.
		float x=UV2.x;
		float h=UV2.y;
		float seam=x-.27*abs(h-1.145);
		vec3 cloth=OUTPUT_IS_SRGB?pow(fabric,vec3(2.2)):fabric;
		float panel=smoothstep(.063,.072,seam);
		base=cloth*mix(1.,.46,panel);
		float collar=h-.44*min(x,.16);
		float bib=smoothstep(1.33,1.34,collar)*(1.-smoothstep(.135,.225,x));
		base=mix(base,vec3(.87,.82,.94),bib);
		if(h<.38 || (x>.53 && h>1.31) || abs(h-1.13)<.031 || (h>1.472 && x<.075)) base=cloth*.25;
		metal=max(stripe(h-.38,.0045),stripe(abs(h-1.13)-.024,.0028));
		if(h>1.31) metal=max(metal,stripe(x-.53,.005));
		if(x<.163) metal=max(metal,stripe(collar-1.334,.004));
		float edge=stripe(seam-.068,.0014)*smoothstep(.78,.87,h)*(1.-smoothstep(1.29,1.34,h));
		base+=cloth*.75*edge;
		base=mix(base,vec3(.92,.46,.096),metal);
		if(sport){
			float border=sport_edge(UV2);
			metal=0.;
			base=sport_color(UV2,cloth,border);
			if(border<0.){
				base=vec3(.98,.69,.57);
				skin=1.;
			}
		}else if(h>1.50 && x<.075){
			base=vec3(.98,.69,.57);
			skin=1.;
		}
	}else if(kind==1){
		skin=1.;
		vec2 p=vec2(abs(UV.x-.5),UV.y);
		float flush=oval(p-vec2(.20,.62),vec2(.091,.048))+.56*oval(p-vec2(0.,.64),vec2(.036,.033));
		base*=mix(vec3(1.),vec3(1.,.59,.61),flush*.62);
		base*=mix(vec3(1.),vec3(.91,.75,.83),oval(p-vec2(.162,.47),vec2(.103,.052)));
		// Signed cheek boundary in face UV space. The nose casts a small
		// wedge opposite the light, even when the head turns independently.
		vec2 key=normalize(vec2(head_light.x,-head_light.z)+vec2(0.,.0001));
		float across=(UV.x-.5)*3.8;
		float threshold=.39+1.9*abs(UV.y-.57)*abs(UV.y-.57);
		float nose=oval(vec2(p.x+.22*(UV.y-.646),UV.y)-vec2(.011,.646),vec2(.021,.027));
		cheek=key.y-across*key.x-threshold-.19*nose*abs(key.x);
	}else if(kind==2){
		// Two iris islands on the original atlas.
		vec2 p=(vec2(fract(UV.x*2.)-.5,UV.y-.512))*vec2(4.6,4.28);
		vec2 lamp=(mat3(VIEW_MATRIX)*sun_dir).xy;
		p+=NORMAL.xy*.034;
		float r=length(p);
		float lower=smoothstep(-.42,.92,p.y);
		vec3 hue=OUTPUT_IS_SRGB?pow(iris_color,vec3(2.2)):iris_color;
		vec3 iris=mix(.08*hue,hue,lower);
		iris+=(.14+.4*hue)*oval(p-vec2(0.,.56),vec2(.65,.26));
		float ray=atan(p.y,p.x+.0001);
		float spokes=.5+.5*sin(31.*ray+sin(13.*ray)*2.+r*3.);
		iris*=.73+.36*raw.r+.15*spokes*smoothstep(.3,.65,r);
		iris+=(.085+.21*hue)*stripe(r-.66,.025)*lower;
		iris*=1.-.8*smoothstep(.73,1.,r);
		iris=mix(vec3(.018,.008,.044),iris,smoothstep(.29,.37,length(p*vec2(1.45,.9))));
		vec2 glint=p-vec2(.68*lamp.x,-.39);
		iris+=vec3(.98,.93,.88)*(1.-smoothstep(.08,.16,length(glint*vec2(.88,1.26))));
		iris+=vec3(.7,.66,1.)*oval(p-vec2(-.45,.34),vec2(.084,.065));
		EMISSION=OUTPUT_IS_SRGB?pow(iris,vec3(1./2.2)):iris;
		base=vec3(0.);
	}else if(kind==4){
		base=raw*mix(vec3(.67,.61,.78),vec3(.99,.95,1.),smoothstep(.33,.61,UV.y));
	}else if(kind<0){
		base=raw*vec3(.68,.53,.75)+vec3(.018,.005,.018);
	}
	ALBEDO=vec3(0.);
	ROUGHNESS=1.;
	SPECULAR=0.;
}

void light(){
	vec3 col=base;
	if(kind==0 || kind==1){
		float d=dot(NORMAL,LIGHT);
		float nv=clamp(dot(NORMAL,VIEW),0.,1.);
		float gloss=max(0.,dot(NORMAL,normalize(LIGHT+VIEW)));
		float rim=pow(1.-nv,3.);
		float width=anime?.068:.48;
		float lit=smoothstep(-width,width,d-.05)*ATTENUATION;
		if(skin>.5){
			float faceMask=smoothstep(-width,width,cheek);
			if(kind==1) lit=mix(lit,faceMask,.80)*mix(.80,1.,ATTENUATION);
			vec3 shade=vec3(.69,.48,.59)*mix(vec3(1.),fill,.38);
			col=base*mix(shade,vec3(1.,.99,1.)*sun,lit);
			col+=vec3(.064,.013,.009)*4.*lit*(1.-lit);
			col+=vec3(.084,.052,.039)*pow(gloss,42.)*lit;
			col+=vec3(.14,.115,.19)*rim;
		}else{
			vec3 shade=vec3(.41,.39,.61)*fill;
			col=base*(shade+sun*lit*(.34+.27*max(d,0.)));
			col+=vec3(.048,.044,.079)*pow(gloss,16.)*lit;
			col+=vec3(.21,.19,.33)*rim*(.35+.65*lit);
			col+=metal*(vec3(.8,.61,.37)*pow(gloss,56.)+vec3(.69,.45,.21)*rim);
		}
	}
	if(anime_v2 && (kind==0 || kind==1)){
		float shade=1.-smoothstep(-.18,-.08,dot(NORMAL,LIGHT))*smoothstep(.28,.62,ATTENUATION);
		if(kind==1) shade*=.45;
		vec3 tint=skin>.5?vec3(.96,.68,.73):vec3(.69,.67,.83);
		col=base*mix(vec3(1.),tint,shade)*mix(vec3(1.),sun,.24);
	}
	SPECULAR_LIGHT+=max(col,vec3(0.));
}
