shader_type canvas_item;
render_mode blend_premul_alpha;

// A solid piece of glass lying on a side panel, or a groove cut into the panel.
// The solid is traced for every pixel, so its walls, shadow and refraction follow
// the tilt of the panel. The light is the same as in volume/optics.gdshader.
global uniform vec4 ui_milk;
global uniform vec4 ui_mint;     // see controls/palette.gd
global uniform vec4 ui_night;
global uniform vec4 ui_halo;
global uniform float ui_shade;
global uniform float ui_shine;
global uniform float ui_rainbow;
global uniform float ui_lift;
uniform sampler2D screen : hint_screen_texture,repeat_disable,filter_linear;
uniform bool groove=false;
uniform vec2 center;            // of the piece, in the space of its control
uniform vec2 half_size=vec2(40.,19.);
uniform float radius=19.;
uniform float depth=11.;
uniform vec4 tint=vec4(1.,1.,1.,0.);  // red below zero stands for the accent colour
uniform float heat;
uniform float push;
uniform float strength=1.;      // how solid the glass looks
uniform float veil=1.;          // pieces that show up only under the pointer
uniform float shadow=1.;
uniform float high=5.;          // over the panel, buttons float at 14 like the 3D ones
uniform float dark;             // almost black glass that sheds violet light
uniform vec2 fill=vec2(0.);     // coloured part of a groove, from and to
uniform float lamp;
uniform float bend=1.;
uniform float frost=.2;         // blur of the panel, its top layer of milk grows with it
uniform mat3 orientation;
uniform vec2 cursor;
uniform vec2 viewport=vec2(1200.,780.);
varying vec2 local;
varying float whole;            // how visible the host is

void vertex(){
	whole=COLOR.a;
	local=(VERTEX-center)*vec2(1.,-1.);
}
float rect(vec2 p,vec2 b,float r){
	vec2 q=abs(p)-b+r;
	return length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-r;
}
vec2 rect_normal(vec2 p,vec2 b,float r){
	vec2 q=abs(p)-b+r;
	vec2 s=vec2(p.x<0.?-1.:1.,p.y<0.?-1.:1.);
	if(min(q.x,q.y)>0.) return s*normalize(q);
	return q.x>q.y?vec2(s.x,0.):vec2(0.,s.y);
}
float bell(float x){return exp(-x*x);}
float softbox(vec3 ray,vec3 light,vec2 extent){
	vec3 side=normalize(cross(light,vec3(0.,0.,1.)));
	vec3 vertical=cross(light,side);
	vec2 d=abs(vec2(dot(ray,side),dot(ray,vertical)));
	vec2 mask=1.-smoothstep(extent,extent+.12,d);
	return mask.x*mask.y*smoothstep(.15,.6,dot(ray,light));
}
// The colours below are multiplied by their alpha already.
vec4 over(vec4 top,vec4 below){
	return vec4(top.rgb*top.a+below.rgb*(1.-top.a),top.a+below.a*(1.-top.a));
}
// The panel is already in the picture. These take off its last steps in optics.gdshader:
// the soft limit of the bright tones and the layer of milk over the shadows.
vec3 knee(vec3 c){return 1.-(1.-min(c,vec3(.91)))*exp(-max(c-.91,vec3(0.))*9.);}
vec3 unknee(vec3 c){return min(c,vec3(.91))-log(min(vec3(1.),(1.-min(c,vec3(.995)))/.09))/9.;}
float skin(){return min(ui_milk.a/.216,1.)*(.17+.23*frost);}
vec3 bare_glass(vec3 c){return (unknee(c)-ui_milk.rgb*skin())/(1.-skin());}
// What the piece does to the panel below it, see project_controls() in volume/optics.gdshader.
// `v` is the place on the panel, measured from the foot of the piece.
vec3 cast(vec3 base,vec2 v,vec2 size,float lift,vec3 light,vec4 dye){
	float mint=tint.r<0.?tint.a:0.;
	vec2 offset=lift*light.xy/max(.48,light.z);
	float d=rect(v+offset,size,radius);
	float softness=4.+.65*lift;
	float amount=shadow*smoothstep(-.32,.78,dot(-normalize(offset+.0001),v/size));
	float shade=1.-smoothstep(-softness,softness,d);
	float low=min(dye.r,min(dye.g,dye.b))*.7;
	vec3 pure=(dye.rgb-low)/max(.05,max(dye.r,max(dye.g,dye.b))-low);
	vec3 glow=mix(vec3(.72,.85,.97)*.10,pure*.39,mint);
	glow=mix(glow,ui_halo.rgb*ui_halo.a*.39,dark);
	vec3 inside=bare_glass(base);
	vec3 lit=inside*(1.-vec3(.54,.45,.34)*shade*amount*mix(.68,1.,dark)*ui_shade);
	lit+=glow*bell((d+2.)/softness)*amount;
	return base+knee(unknee(base)+(lit-inside)*(1.-skin()))-knee(unknee(base));
}
void fragment(){
	vec2 dir=vec2(sin(lamp-.68),cos(lamp-.68));
	vec3 key=normalize(vec3(dir,1.17));
	vec3 relative=transpose(orientation)*key;
	vec2 pix=1./viewport;
	vec2 mouse=(cursor-SCREEN_UV*viewport)/vec2(220.,140.);
	float reach=exp(-dot(mouse,mouse));
	float px=max(fwidth(local.x),.001);
	vec4 dye=tint.r<0.?vec4(ui_mint.rgb,ui_mint.a*tint.a):tint;
	vec4 result;
	if(groove){
		float d=rect(local,half_size,radius);
		float inside=clamp(.5-d/px,0.,1.);
		vec2 g=rect_normal(local,half_size,radius);
		float toward=dot(g,normalize(relative.xy+vec2(.001,.0)));
		float wide=min(3.6,min(half_size.x,half_size.y)*.55);
		float wall=bell((d+wide*.35)/wide);
		// The wall near the lamp lies in shadow, the far one catches the light.
		vec4 color=vec4(.19,.24,.31,1.)*(.10+.05*heat);
		color=over(vec4(.07,.11,.17,.20*wall*smoothstep(-.25,1.,toward)),color);
		color=over(vec4(1.,1.,1.,.40*bell((d+1.1)/1.2)*smoothstep(.1,1.,-toward)),color);
		if(fill.y>fill.x){
			vec2 span=vec2((fill.y-fill.x)*.5,half_size.y-1.);
			vec2 v=local-vec2((fill.x+fill.y)*.5,0.);
			float f=rect(v,span,min(span.x,span.y));
			vec3 liquid=mix(mix(ui_mint.rgb,ui_mint.rgb*ui_mint.rgb,.85),mix(ui_mint.rgb,vec3(1.),.42),.5-v.y/max(1.,span.y)*.32);
			color=over(vec4(liquid,clamp(.5-f/px,0.,1.)*.92),color);
		}
		result=color*inside;
		// A thin lip where the cut meets the face of the panel.
		float lip=bell((d-.6)/.8)*(.08+.20*smoothstep(-.2,1.,-toward)+.1*reach);
		result=over(vec4(vec3(1.),lip*(1.-inside)),result);
	}else{
		// The same body, light and shadow as the 3D buttons of volume/optics.gdshader.
		vec2 size=half_size*(1.+.018*heat-.038*push);
		float lift=(high+2.4*heat-5.*push)*ui_lift;
		float bevel=min(depth*.48,radius*.84);
		vec3 eye=vec3(orientation[0].z,orientation[1].z,orientation[2].z);
		vec2 slope=eye.xy/max(.3,eye.z);
		// The top lies in the plane of the control, the rest reaches down to the panel.
		vec3 q=vec3(local+slope*2.,2.);
		float near=1e5;
		bool hit=false;
		vec2 w=vec2(0.);
		for(int i=0;i<18;i++){
			float d=rect(q.xy,size,radius);
			w=vec2(d+bevel,abs(q.z+depth*.5)-depth*.5+bevel);
			float s=length(max(w,vec2(0.)))+min(max(w.x,w.y),0.)-bevel;
			near=min(near,s);
			if(s<.02){hit=true;break;}
			q-=eye*s;
			if(q.z<-depth-1.)break;
		}
		float coverage=hit?1.:clamp(1.-near/px,0.,1.);
		// The panel under the piece, with the light and the shadow the piece throws on it.
		vec2 ground=local-slope*(lift+high*.7);
		vec3 bare=textureLod(screen,SCREEN_UV,0.).rgb;
		vec3 lit=cast(bare,ground,size,lift,relative,dye);
		float part=1.-min(1.,min(lit.r/max(bare.r,.01),min(lit.g/max(bare.g,.01),lit.b/max(bare.b,.01))));
		vec4 color=vec4(max(vec3(0.),lit-bare*(1.-part)),part);
		if(coverage>0.){
			vec2 g=rect_normal(q.xy,size,radius);
			vec3 inner=vec3(g*max(w.x,0.),(q.z+depth*.5<0.?-1.:1.)*max(w.y,0.));
			vec3 n=length(inner)<.0001?vec3(0.,0.,1.):normalize(inner);
			n=normalize(orientation*n);
			vec3 view=vec3(0.,0.,1.);
			vec3 reflected=reflect(-view,n);
			vec3 transmitted=refract(-view,n,1./1.51);
			vec2 shift=transmitted.xy*vec2(1.,-1.)*(depth+6.)*bend/max(.38,-transmitted.z);
			vec2 uv=SCREEN_UV+pix*shift;
			float edge=1.-clamp(n.z,0.,1.);
			vec3 base;
			base.r=textureLod(screen,uv+shift*pix*.034,0.).r;
			base.g=textureLod(screen,uv,0.).g;
			base.b=textureLod(screen,uv-shift*pix*.034,0.).b;
			// The glass shows what is behind the panel, its own shadow is seen only from above.
			base=clamp(bare_glass(base),0.,1.);
			base=mix(base,vec3(.95,.96,.98),.40*strength);
			vec3 glow=tint.r<0.?mix(mix(dye.rgb,dye.rgb*dye.rgb,.6),mix(dye.rgb,vec3(1.),.52),clamp(.48+q.y*.022*min(1.,22./size.y),0.,1.))
				:mix(dye.rgb*.93,mix(dye.rgb,vec3(1.),.52),clamp(.48+q.y/max(1.,size.y)*.42,0.,1.));
			base=mix(base,glow,dye.a);
			base=mix(base,ui_night.rgb+base*(1.-ui_night.a),dark);
			vec3 source=normalize(vec3(dir+mouse*vec2(.46,-.46)*reach,.39));
			float shine=softbox(reflected,source,vec2(.32,.51));
			float bounce=softbox(reflected,normalize(vec3(-dir,.29)),vec2(.16,.46));
			float fresnel=.04+.96*pow(edge,5.);
			float curved=smoothstep(.01,.26,edge);
			float sweep=bell((mouse.x*.8+mouse.y*.6)*1.8)*reach;
			vec3 spectrum=.5+.5*cos(5.*dot(n.xy,dir)+edge*4.+lamp+vec3(0.,2.,4.));
			base*=1.-.17*curved;
			base+=.018*heat+.025*reach;
			base+=spectrum*curved*.076*ui_rainbow;
			base=mix(base,vec3(.79,.89,.95),fresnel);
			float rim=smoothstep(.04,.42,1.-abs(dot(n,orientation[2])));
			base+=(shine*.52+bounce*.46+curved*sweep*.16)*mix(.09,1.,rim)*ui_shine;
			base+=bell((edge-.69)/.18)*(.11+.16*abs(dot(n,source)))*ui_shine;
			base=knee(base);
			// Clear glass lets the panel through, coloured glass does not.
			color=over(vec4(base,coverage*mix(.69,1.,max(dark,min(1.,dye.a*1.5)))),color);
		}
		result=color*veil;
	}
	// The colour is multiplied by its alpha already, so all of it fades together.
	COLOR=result*whole;
}
