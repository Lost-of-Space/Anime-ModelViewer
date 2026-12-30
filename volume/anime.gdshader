shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
// Drawn light on physical materials. Diffuse light falls in clear steps with coloured
// shadows. Reflections use roughness, metalness and Fresnel of the real material.
#include "res://volume/materials.gdshaderinc"

varying vec3 stuff;           // gloss of the strands, sheen of the fabric, crispness of the shadow
varying vec3 f0;
varying vec3 along;           // direction of the strands
varying vec3 above_her;       // up, in view space
// Light from everywhere. It is added together with the lamp: this renderer sums separate
// passes after encoding the colours, and that would burn out everything bright.
varying vec3 around;

void fragment(){
	vec4 tex=texture(paint,UV)*tint;
	if(tex.a<.25) discard;
	vec3 base=OUTPUT_IS_SRGB?real_colour(tex.rgb):tex.rgb;
	vec3 n=NORMAL;
	if(!FRONT_FACING) n=-n;
	NORMAL=n;
	vec3 seen=OUTPUT_IS_SRGB?tex.rgb:sqrt(tex.rgb);
	float nv=clamp(dot(n,VIEW),0.,1.);
	vec3 up=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
	Matter m=matter(UV,base,seen,nv);
	base=m.base;
	f0=m.f0;
	float rough=m.rough;
	float metal=m.metal;
	bool lock=m.lock>.5;
	float crisp=kind==3?.45:(kind==2?.7:1.);
	float luma=dot(base,vec3(.25,.65,.10));
	base=max(mix(vec3(luma),base,kind==3?1.08:(kind==4?.92:1.14)),vec3(0.));
	ALBEDO=OUTPUT_IS_SRGB?encoded_colour(base):base;
	ROUGHNESS=rough;
	METALLIC=metal;
	SPECULAR=.5;
	stuff=vec3(m.lock,m.sheen,crisp);
	if(kind>=6){
		// Eyes are painted light. They stay clear in any shadow.
		vec3 eye=base;
		if(kind==6){
			float low=smoothstep(.80,.90,UV.y);
			eye=base*mix(.95,1.7,low)+vec3(.03,.002,.008)*low;
			vec2 across=vec2(dot(n,vec3(1.,0.,0.)),0.);
			eye+=base*.30*smoothstep(.35,.0,abs(fract(UV.x*1.276+.24)-.5-across.x*.1))*low;
		}
		ALBEDO=vec3(0.);
		around=vec3(0.);
		EMISSION=OUTPUT_IS_SRGB?encoded_colour(eye):eye;
		SPECULAR=0.;
		ROUGHNESS=1.;
	}else{
		vec3 world=normalize((INV_VIEW_MATRIX*vec4(n,0.)).xyz);
		vec3 filled=surroundings(world,n,1.);
		// Light that wandered through skin, hair or cloth keeps their colour.
		vec3 shade=vec3(.56,.55,.74);
		if(kind==2) shade=vec3(.95,.72,.76);
		if(kind==3) shade=vec3(1.17,.97,.99);
		if(lock) shade=vec3(.64,.58,.80);
		if(kind==4) shade=vec3(.62,.54,.70);
		vec3 even=vec3(dot(filled,vec3(.3,.5,.2)));
		vec3 fill=mix(even,filled,kind==3?.25:.65)*shade*1.12;
		vec3 r=reflect(-VIEW,n);
		vec3 world_r=normalize((INV_VIEW_MATRIX*vec4(r,0.)).xyz);
		vec3 image=mirrored(world_r,r,rough);
		vec3 shine=image*returned(f0,rough,nv)*m.mirror;
		// Metal in drawings has hard borders between its light and dark parts.
		if(metal>0.){
			float v=dot(image,vec3(.3,.5,.2));
			shine=mix(shine,v*vec3(.96,.98,1.05)*returned(f0,rough,nv),.6*metal);
			shine*=mix(1.,mix(.62,1.22,smoothstep(.62,.80,v)),metal);
		}
		vec3 glow=vec3(0.);
		if(kind==5) glow=fire(base,n,VIEW,UV,nv,INV_VIEW_MATRIX);
		around=base*fill*(1.-metal)+shine+glow;
	}
	along=up;
	above_her=up;
	if(lock) along=strand_direction(n,up,UV);
}

void light(){
	if(kind<6){
		vec3 n=NORMAL;
		SPECULAR_LIGHT+=around;
		// For the face the lamp comes down, so the shadow falls along the cheek
		// and not under the brows.
		vec3 lamp_dir=kind==3?normalize(LIGHT-along*dot(LIGHT,along)*.72):LIGHT;
		float d=dot(n,lamp_dir);
		float nl=clamp(d,0.,1.);
		float nv=clamp(dot(n,VIEW),.02,1.);
		vec3 h=normalize(LIGHT+VIEW);
		float nh=clamp(dot(n,h),0.,1.);
		float vh=clamp(dot(VIEW,h),0.,1.);
		// One clear border between light and shadow, its softness depends on the material.
		float wide=mix(.13,.035,stuff.z);
		float reached=smoothstep(.5-.42*(1.-stuff.z)-.12,.5+.42*(1.-stuff.z)+.12,ATTENUATION);
		if(kind==3) reached=mix(1.,reached,.8);
		float border=kind==3?.0:.03;
		float lit=smoothstep(border-wide,border+wide,d)*reached;
		// What the shade lacks up to full daylight.
		vec3 day=sun*(kind==3?vec3(.12,.24,.21):(kind==2?vec3(.20,.36,.32):(stuff.x>0.?vec3(.38,.42,.24):vec3(.47,.47,.32))));
		vec3 fall=day*lit*(.86+.14*nl);
		// Blood under the skin colours the border.
		if(kind==2 || kind==3){
			float edge=smoothstep(border-wide*3.2,border,d)*(1.-smoothstep(border+wide*.3,border+wide*3.6,d));
			fall+=vec3(.075,-.02,-.03)*edge*(.35+.65*reached);
		}
		DIFFUSE_LIGHT+=fall;
		vec3 spot=glint(f0,ROUGHNESS,nl,nv,nh,vh)*sun;
		// The highlight is flat with a clean border, as if painted.
		float strength=max(spot.r,max(spot.g,spot.b));
		float flat_one=smoothstep(.05,.11,strength)*.08+smoothstep(.45,.70,strength)*.42;
		vec3 painted=spot/max(strength,.0001)*flat_one;
		spot=mix(spot,painted,.65)*reached;
		if(kind==3) spot*=.25;
		if(stuff.x>0.){
			// Strands reflect as fibres: a bright ring, and a second one tinted by the hair.
			vec3 lamp=normalize(LIGHT*.55+along*.75+VIEW*.35);
			float t1=dot(along,normalize(lamp+VIEW));
			float ring=pow(max(0.,1.-t1*t1),2.);
			float first=exp(-pow((t1-.40)*19.,2.));
			float second=exp(-pow((t1-.52)*8.,2.));
			// Only where the locks curve upwards. Hanging hair stays calm.
			float seen_part=smoothstep(.12,.55,nv)*smoothstep(.04,.30,dot(n,above_her));
			spot=(vec3(.25,.24,.27)*smoothstep(.42,.60,first)+ALBEDO*.12*smoothstep(.2,.8,second))*seen_part*(.38+.62*lit)*ring;
		}
		// Fuzz of the fabric catches light at the edge.
		spot+=ALBEDO*stuff.y*pow(1.-nv,2.6)*(.45+lit);
		// A thin line of light on the side of the lamp, and a cool one opposite.
		float rim=smoothstep(.62,.74,1.-nv);
		vec3 cool=mix(above,vec3(.55,.68,1.),.6);
		spot+=(sun*.30*smoothstep(.05,.45,d)*reached+cool*.13*smoothstep(-.1,.5,-dot(n.xz,LIGHT.xz)))*rim*(ALBEDO*.8+.12)*(kind==3?.5:1.);
		SPECULAR_LIGHT+=spot;
	}
}
