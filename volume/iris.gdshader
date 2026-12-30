shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
// Soft studio light on physical materials: warm lamp, cool shade, no drawn borders.
#include "res://volume/materials.gdshaderinc"

varying vec3 f0;
varying vec2 stuff;           // gloss of the strands, sheen of the fabric
varying vec3 along;           // direction of the strands
varying vec3 above_her;       // up, in view space
varying vec3 ambience;        // tint of the surroundings on this side
// Mirror image of the surroundings. It is added together with the lamp: this renderer
// sums separate passes after encoding the colours.
varying vec3 image;

void fragment(){
	vec4 tex=texture(paint,UV)*tint;
	if(tex.a<.25) discard;
	vec3 seen=OUTPUT_IS_SRGB?tex.rgb:sqrt(tex.rgb);
	vec3 base=OUTPUT_IS_SRGB?real_colour(tex.rgb):tex.rgb;
	vec3 n=FRONT_FACING?NORMAL:-NORMAL;
	NORMAL=n;
	float nv=clamp(dot(n,VIEW),0.,1.);
	Matter m=matter(UV,base,seen,nv);
	// Colours a little fuller than in the texture, judged as the eye sees them.
	vec3 pigment=encoded_colour(m.base);
	pigment=clamp(mix(vec3(dot(pigment,vec3(.24,.65,.11))),pigment,1.16),vec3(0.),vec3(1.));
	base=real_colour(pigment);
	ALBEDO=OUTPUT_IS_SRGB?pigment:base;
	ROUGHNESS=m.rough;
	METALLIC=m.metal;
	SPECULAR=.5;
	f0=m.f0;
	stuff=vec2(m.lock,m.sheen);
	above_her=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
	along=m.lock>.5?strand_direction(n,above_her,UV):above_her;
	vec3 world=normalize((INV_VIEW_MATRIX*vec4(n,0.)).xyz);
	vec3 filled=surroundings(world,n,1.);
	ambience=mix(vec3(1.),filled/dot(filled,vec3(.3,.5,.2)),.55);
	vec3 r=reflect(-VIEW,n);
	vec3 world_r=normalize((INV_VIEW_MATRIX*vec4(r,0.)).xyz);
	image=mirrored(world_r,r,m.rough)*returned(m.f0,m.rough,nv)*m.mirror;
	// Seen straight on, cloth and leather face her own dark folds and the viewer rather
	// than the bright walls. Without this an even veil would turn black into grey.
	if(kind!=5) image*=mix(mix(.22,1.,pow(1.-nv,2.)),1.,m.metal);
	else image=image*.45+fire(base,n,VIEW,UV,nv,INV_VIEW_MATRIX)*.8;
}

void light(){
	vec3 n=normalize(NORMAL);
	float d=dot(n,LIGHT);
	float shadow=smoothstep(.06,.94,ATTENUATION);
	if(kind>=6){
		// Eyes are painted light. They stay clear in any shadow.
		DIFFUSE_LIGHT+=kind==6?vec3(1.055,1.,1.03)+vec3(.018,.006,.016):vec3(.93+.07*shadow);
	}else{
		float nl=clamp(d,0.,1.);
		float nv=clamp(dot(n,VIEW),.02,1.);
		vec3 h=normalize(LIGHT+VIEW);
		float nh=clamp(dot(n,h),0.,1.);
		float vh=clamp(dot(VIEW,h),0.,1.);
		bool skin=kind==2 || kind==3;
		float lit=smoothstep(-.04,.19,d)*shadow;
		float half_tone=smoothstep(-.38,.45,d)*(.3+.7*shadow);
		vec3 cool=vec3(.57,.56,.76);
		vec3 warm=vec3(1.085,1.025,1.);
		if(skin) cool=vec3(.82,.625,.71);
		vec3 tone=mix(cool*ambience,warm,.56*lit+.29*half_tone+.15*nl);
		if(kind==3){
			float soft=mix(.25,.8,smoothstep(-.38,.55,d))+.2*shadow;
			tone=mix(vec3(.96,.77,.83),vec3(1.04,1.,.99),soft);
		}
		// What the surface mirrors is missing from its own colour.
		DIFFUSE_LIGHT+=tone*(1.-returned(f0,ROUGHNESS,nv)*.6)*(kind==5?.4:1.);
		SPECULAR_LIGHT+=image*mix(1.,mix(.55,1.,shadow),METALLIC);
		vec3 spot=glint(f0,ROUGHNESS,nl,nv,nh,vh)*sun*shadow;
		if(kind==3) spot*=.35;
		// Weave and grain break the wide highlight up; the core of it stays.
		spot*=mix(smoothstep(.0,.16,max(spot.r,max(spot.g,spot.b))),1.,METALLIC);
		if(stuff.x>0.){
			// Strands reflect as fibres: a white strip, and a wider one in the colour of the hair.
			vec3 lamp=normalize(LIGHT*.55+along*.75+VIEW*.35);
			float t=dot(along,normalize(lamp+VIEW));
			float ring=pow(max(0.,1.-t*t),2.);
			float white=exp(-pow((t-.40)*11.,2.));
			float tinted=exp(-pow((t-.52)*6.,2.));
			float place=smoothstep(.10,.60,nv)*smoothstep(.02,.40,dot(n,above_her));
			spot=spot*.35+(vec3(.17,.165,.20)*white+ALBEDO*.20*tinted)*ring*place*(.35+.65*lit);
		}
		// Fuzz of the fabric catches light at the edge.
		spot+=ALBEDO*stuff.y*pow(1.-nv,2.6)*(.5+lit);
		// Cool backlight on the shadow side, warm on the lit edge. It is part of what the
		// surface takes in, so dark and rough things keep it faint.
		float rim=smoothstep(.3,.85,1.-nv);
		float edge_light=clamp(dot(n,normalize(vec3(.8,.42,-.22))),0.,1.);
		vec3 edge=mix(vec3(.39,.53,.85),vec3(1.,.83,.71),lit);
		spot+=edge*rim*(.04+.42*edge_light)*(skin?.42:1.)*(ALBEDO*.75+.10)*(1.-.6*METALLIC);
		SPECULAR_LIGHT+=spot;
	}
}
