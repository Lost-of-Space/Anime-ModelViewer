shader_type spatial;
render_mode unshaded,cull_back,depth_draw_never, fog_disabled;
uniform sampler2D screen : hint_screen_texture,repeat_disable,filter_linear;
uniform int kind;
uniform float alpha=1.;
uniform float lamp;
uniform float bend=1.;
uniform mat3 orientation;
uniform float frost=.2;
uniform vec2 half_size=vec2(171.,218.);
uniform float hover;
uniform float thickness;
uniform vec2 viewport;
uniform vec4 engraving; // plate side, chevron direction, hover, handle width
uniform sampler2D ink_map : filter_linear,repeat_disable;
uniform vec3 ink_origin=vec3(0.);
uniform vec2 cursor;
uniform vec4 shapes[12];
uniform vec4 states[12];
varying vec3 local;

void vertex(){
	local=VERTEX;
	// Orthographic HUD inside the perspective viewport, at native pixel pitch.
	vec3 view=(MODELVIEW_MATRIX*vec4(VERTEX,1.)).xyz;
	vec4 clip=PROJECTION_MATRIX*vec4(view,1.);
	clip.xy*=(-view.z)/.25;
	// Constant W also makes the interpolated surface coordinates orthographic.
	POSITION=clip/clip.w;
}
float rect(vec2 p,vec2 b,float r){
	vec2 q=abs(p)-b+r;
	return length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-r;
}
global uniform vec4 ui_milk;     // see controls/palette.gd
global uniform vec4 ui_mint;
global uniform vec4 ui_night;
global uniform vec4 ui_halo;
global uniform float ui_shade;
global uniform float ui_shine;
global uniform float ui_rainbow;
// Pure light in the accent colour.
vec3 mint_light(){
	float low=min(ui_mint.r,min(ui_mint.g,ui_mint.b))*.7;
	return (ui_mint.rgb-low)/max(.05,max(ui_mint.r,max(ui_mint.g,ui_mint.b))-low);
}
float bell(float x){return exp(-x*x);}
float softbox(vec3 ray,vec3 light,vec2 extent){
	vec3 side=normalize(cross(light,vec3(0.,0.,1.)));
	vec3 vertical=cross(light,side);
	vec2 d=abs(vec2(dot(ray,side),dot(ray,vertical)));
	vec2 mask=1.-smoothstep(extent,extent+.12,d);
	return mask.x*mask.y*smoothstep(.15,.6,dot(ray,light));
}
vec3 project_controls(vec3 base, vec2 p, vec3 light){
	for(int i=0;i<12;i++){
		vec4 s=shapes[i];
		if(states[i].y<.001)continue;
		vec2 v=p-s.xy;
		if(any(greaterThan(abs(v),s.zw+50.)))continue;
		float h=states[i].x;
		vec2 offset=h*light.xy/max(.48,light.z);
		float d=rect(v+offset,s.zw,min(s.z,s.w));
		float softness=4.+.65*h;
		float type=states[i].z;
		float amount=states[i].y*smoothstep(-.32,.78,dot(-normalize(offset+.0001),v/s.zw));
		float shade=1.-smoothstep(-softness,softness,d);
		vec3 tint=type==2.?ui_halo.rgb*ui_halo.a:(type>=4.?mint_light():vec3(.72,.85,.97));
		if(type==5.) shade*=smoothstep(17.,39.,length(v+offset));
		base*=1.-vec3(.54,.45,.34)*shade*amount*(type==2.?1.:.68)*ui_shade;
		base+=tint*bell((d+2.)/softness)*amount*(type==1.||type==3.?.10:.39);
	}
	return base;
}
// Flat-bottomed divider and two square-ended strokes with a mitered join.
float groove(vec2 p){
	float divider_x=engraving.w-7.;
	float divider=max(abs(p.x-divider_x)-1.15,abs(p.y)-(half_size.y-22.));
	vec2 arm=normalize(vec2(engraving.x*engraving.y,1.));
	float stroke=1.65;
	// Center the outer bounds, including the miter protruding beyond the tip.
	// Project the rounded outer lip onto the front plane before taking the midpoint.
	float slope=engraving.x*orientation[2].x/orientation[0].x;
	float bevel=thickness*.48;
	float lip=bevel*(sqrt(1.+slope*slope)-1.)+(.5*thickness-bevel)*abs(slope)-.5*thickness*slope;
	float center=(divider_x-lip)*.5+.5*stroke*arm.x*abs(arm.x)/arm.y;
	vec2 v=vec2(p.x-center+5.*arm.x/arm.y,abs(p.y));
	float chevron=max(abs(dot(v,vec2(arm.y,-arm.x)))-stroke,dot(v,arm)-10./arm.y);
	return min(divider,chevron);
}
void fragment(){
	vec2 dir=vec2(sin(lamp-.68),cos(lamp-.68));
	vec3 key=normalize(vec3(dir,1.17));
	vec3 relative=transpose(orientation)*key;
	vec2 pix=1./viewport;
	vec2 mouse=(cursor-SCREEN_UV*viewport)/vec2(220.,140.);
	float reach=exp(-dot(mouse,mouse));
	vec3 n=normalize(NORMAL);
	float cut=0.;
	float glint=0.;
	vec2 handle=vec2(half_size.x-engraving.x*local.x,local.y);
	if(kind==0 && local.z>10. && handle.x<engraving.w){
		vec2 p=handle;
		float d=groove(p);
		vec2 dx=vec2(.5,0.);
		vec2 grad=vec2(groove(p+dx)-groove(p-dx),groove(p+dx.yx)-groove(p-dx.yx));
		cut=1.-smoothstep(-.65,.65,d);
		vec2 slope=grad*vec2(engraving.x,-1.)*.21*bell(d/.7);
		n=normalize(n+orientation*vec3(slope,0.));
		glint=dot(slope,normalize(relative.xy+vec2(.001,.15)));
	}
	vec3 eye=vec3(0.,0.,1.);
	vec3 reflected=reflect(-eye,n);
	vec3 transmitted=refract(-eye,n,1./1.51);
	vec2 shift=transmitted.xy*vec2(1.,-1.)*(thickness+6.)*bend/max(.38,-transmitted.z);
	vec2 uv=SCREEN_UV+pix*shift;
	float edge=1.-clamp(n.z,0.,1.);
	
	vec3 base=textureLod(screen,uv,0.).rgb;
	base.r=textureLod(screen,uv+shift*pix*.034,0.).r;
	base.b=textureLod(screen,uv-shift*pix*.034,0.).b;
	if(kind>=0 && frost>.01){
		// Sample the native frame because mip levels can be stale after resizing.
		float radius=32.*frost*frost;
		vec3 sum=vec3(0.);
		float weight=0.;
		for(int i=0;i<64;i++){
			float t=(float(i)+.5)/64.;
			float a=float(i)*2.39996323;
			vec2 delta=vec2(cos(a),sin(a))*sqrt(t)*radius;
			float w=exp(-2.6*t);
			sum+=textureLod(screen,uv+delta*pix,0.).rgb*w;
			weight+=w;
		}
		base=mix(base,sum/weight,smoothstep(.0,.24,frost));
	}
	float opacity=alpha;
	if(kind<0){
		// Receiver behind the panel: intersect a cone of light with both slab faces.
		vec2 p=local.xy;
		float density=0.;
		for(int j=0;j<32;j++){
			float a=float(j)*2.39996;
			vec2 ray=key.xy/key.z+vec2(cos(a),sin(a))*sqrt(float(j)+.5)*.079;
			vec3 start=vec3(p,-48.);
			vec3 direction=vec3(ray,1.);
			float denom=dot(orientation[2],direction);
			float distance_to_slab=-dot(orientation[2],start)/max(.001,denom);
			vec2 hit=(transpose(orientation)*(start+distance_to_slab*direction)).xy;
			float d=rect(hit,half_size,32.);
			density+=(1.-smoothstep(-6.,6.,d))*(.31+.59*bell((d+6.)/11.))*smoothstep(0.,6.,distance_to_slab);
		}
		base=vec3(.072,.14,.22);
		opacity*=density/32.;
	}else{
		// When the framebuffer copy is empty, let the live scene show through.
		float transmission=1.-smoothstep(.0,.09,max(max(base.r,base.g),base.b));
		base=mix(base,vec3(.83,.88,.94),transmission);
		if(kind<=1) opacity*=1.-.46*transmission;
		if(kind==0){
			vec2 hit=local.xy+(transpose(orientation)*vec3(shift.x,-shift.y,0.)).xy;
			// The light and shadow of the buttons shine through the top layer of the milk,
			// which grows with the frost. Only what makes the panel denser lies below them.
			base=mix(base,ui_milk.rgb,max(0.,(ui_milk.a-.216)/.784));
			base=project_controls(base,hit,relative);
			base=mix(base,ui_milk.rgb,min(ui_milk.a/.216,1.)*(.17+.23*frost));
			vec2 corner=abs(local.xy)-(half_size-32.);
			float inset=32.-length(max(corner,vec2(0.)))-min(max(corner.x,corner.y),0.);
			base*=1.-.10*bell((inset-6.)/3.8);
			base+=vec3(.035,.068,.070)*bell((inset-2.)/2.7);
			for(int j=0;j<12;j++){
				if(states[j].z!=3.)continue;
				// The track stays centered in the content area as its thumb moves.
				float track_x=-engraving.x*engraving.w*.5+orientation[0].z*(states[j].x+10.)/orientation[2].z;
				vec2 v=local.xy-vec2(track_x,shapes[j].y);
				// The same groove as in controls/glass.gdshader, coloured up to the thumb.
				float d=rect(v,vec2(137.,4.),4.);
				float inside=1.-smoothstep(-.6,.6,d);
				float thumb=shapes[j].x-track_x;
				base=mix(base,vec3(.19,.24,.31),.15*inside);
				base=mix(base,vec3(.07,.11,.17),.30*inside*bell((d+1.)/2.2)*smoothstep(-.4,1.,v.y*relative.y));
				vec3 liquid=mix(mix(ui_mint.rgb,ui_mint.rgb*ui_mint.rgb,.85),mix(ui_mint.rgb,vec3(1.),.42),.5+v.y*.11);
				base=mix(base,liquid,.92*(1.-smoothstep(-.6,.6,rect(v-vec2((thumb-136.)*.5,0.),vec2(max(3.,(thumb+136.)*.5),3.),3.))));
				base+=.25*bell((d-.6)/.8)*smoothstep(.2,-1.,v.y*relative.y);
			}
		}else{
			// Behind the button lies the panel, not the room itself.
			if(kind!=2 && kind!=4) base=mix(base,ui_milk.rgb,max(0.,ui_milk.a-.216));
			base=mix(base,vec3(.95,.96,.98),.40);
			if(kind==1) opacity*=.69;
			if(kind==2) base=ui_night.rgb+base*(1.-ui_night.a);
			if(kind==3) base=mix(base,vec3(1.),.59);
			if(kind==4) base=mix(base,mix(mix(ui_mint.rgb,ui_mint.rgb*ui_mint.rgb,.6),mix(ui_mint.rgb,vec3(1.),.52),.48-local.y*.022),ui_mint.a);
			if(kind==5) {
				float hue=dot(normalize(local.xy),vec2(cos(lamp+.84),sin(lamp+.84)));
				vec3 rim=mix(vec3(.29,.19,.66),vec3(.10,.78,.73),hue*hue);
				base=mix(base,rim,.57*smoothstep(38.,47.,length(local.xy)));
			}
		}
		vec3 source=normalize(vec3(dir+mouse*vec2(.46,-.46)*reach,.39));
		float shine=softbox(reflected,source,vec2(.32,.51));
		float bounce=softbox(reflected,normalize(vec3(-dir,.29)),vec2(.16,.46));
		float fresnel=.04+.96*pow(edge,5.);
		float curved=smoothstep(.01,.26,edge);
		float sweep=bell((mouse.x*.8+mouse.y*.6)*1.8)*reach;
		vec3 spectrum=.5+.5*cos(5.*dot(n.xy,dir)+edge*4.+lamp+vec3(0.,2.,4.));
		base*=1.-.17*curved;
		base+=.018*hover+.025*reach;
		if(ink_origin.y>0. && local.z>0.){
			// Local coordinates keep the print under the same glass highlights.
			vec2 texel=ink_origin.z/vec2(textureSize(ink_map,0));
			vec2 uv_ink=(ink_origin.xy+local.xy*vec2(1.,-1.))*texel;
			// Integrate the projected pixel footprint, including the panel tilt.
			vec2 dx=dFdx(uv_ink)/3.;
			vec2 dy=dFdy(uv_ink)/3.;
			float coverage=0.;
			for(int i=-1;i<=1;i++){
				for(int j=-1;j<=1;j++){
					coverage+=texture(ink_map,uv_ink+float(i)*dx+float(j)*dy).a/9.;
				}
			}
			base=mix(base,kind==2?vec3(.99):vec3(.085,.096,.13),coverage);
			opacity=mix(opacity,alpha,coverage);
		}
		base+=spectrum*curved*(kind==5?.16:.076)*ui_rainbow;
		base=mix(base,vec3(.79,.89,.95),fresnel);
		float bevel=smoothstep(.04,.42,1.-abs(dot(n,orientation[2])));
		base+=(shine*.52+bounce*.46+curved*sweep*.16)*mix(.09,1.,bevel)*ui_shine;
		float ink=handle.x<28.?.92:.30;
		base=mix(base,mix(vec3(.47,.50,.545),vec3(.34,.37,.42),engraving.z),cut*ink);
		base+=vec3(.77,.90,1.)*(glint*.54+cut*.035*reach);
		base+=bell((edge-.69)/.18)*(.11+.16*abs(dot(n,source)))*ui_shine;
		base=1.-(1.-min(base,vec3(.91)))*exp(-max(base-.91,vec3(0.))*9.);
	}
	ALBEDO=OUTPUT_IS_SRGB?base:pow(base,vec3(2.2));
	ALPHA=opacity;
}
