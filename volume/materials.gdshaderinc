// What Vivian is made of. Both drawn styles share these materials and their reflections.
#include "res://volume/studio_light.gdshaderinc"

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.);
// 0 clothes, 1 hair, 2 skin, 3 face, 4 stockings, 5 jewel, 6 iris, 7 other parts of the eyes and mouth
uniform int kind;
uniform vec4 silver[16];      // parts of the texture that hold metal, as corners
uniform int silver_count = 0;
uniform float silver_from = .36; // darker parts there are something else

struct Matter {
	vec3 base;     // colour of the body, for metal the colour of its mirror image
	vec3 f0;       // reflectance seen straight on
	float rough;
	float metal;
	float sheen;   // fuzz of the fabric
	float mirror;  // how open the surface is to its surroundings
	float lock;    // 1 for strands of hair
};

// The compatibility renderer hands out encoded colours, reflections need real amounts.
vec3 real_colour(vec3 c){return mix(c/12.92,pow((c+.055)/1.055,vec3(2.4)),step(vec3(.04045),c));}
vec3 encoded_colour(vec3 c){return mix(c*12.92,1.055*pow(max(c,vec3(.0001)),vec3(1./2.4))-.055,step(vec3(.0031308),c));}

// `base` holds real amounts of light, `seen` the same colour as the eye judges it.
Matter matter(vec2 uv, vec3 base, vec3 seen, float nv){
	Matter m;
	m.base=base;
	m.f0=vec3(.04);
	m.rough=.8;
	m.metal=0.;
	m.sheen=0.;
	m.mirror=1.;
	m.lock=0.;
	float light_part=max(seen.r,max(seen.g,seen.b));
	float colourful=(light_part-min(seen.r,min(seen.g,seen.b)))/max(light_part,.02);
	bool lock=kind==1 && light_part>.50 && (colourful>.07 || light_part>.86);
	if(kind==0 || kind==1){
		float plated=0.;
		for(int i=0;i<silver_count;i++){
			vec4 zone=silver[i];
			if(uv.x>zone.x && uv.y>zone.y && uv.x<zone.z && uv.y<zone.w) plated=1.;
		}
		plated*=smoothstep(silver_from,silver_from+.14,light_part)*(1.-smoothstep(.09,.16,colourful));
		if(plated>.02) lock=false;
		if(!lock){
			// Cotton, matte leather and satin ribbons in one texture.
			float dark=1.-smoothstep(.40,.72,light_part);
			float satin=dark*smoothstep(.26,.48,colourful);
			m.rough=mix(mix(mix(.86,.50,dark),.36,satin),.20,plated);
			m.sheen=mix(.10,.05,dark)+.14*satin;
			m.mirror=mix(mix(.45,.55,max(dark*.6,satin)),1.,plated);
			m.f0=mix(vec3(.035),vec3(.05)+base*.10,satin);
			m.f0=mix(m.f0,clamp(base*vec3(.88,.90,.95)+.06,vec3(0.),vec3(.96)),plated);
			m.metal=plated;
		}
	}
	if(lock){
		m.rough=.42;
		m.mirror=.35;
		m.f0=vec3(.046);
		m.lock=1.;
	}else if(kind==2 || kind==3){
		m.rough=.52;
		m.f0=vec3(.028);
		m.mirror=kind==3?.25:.55;
	}else if(kind==4){
		// Sheer knit: skin shines through where it is seen straight on.
		float sheer=pow(nv,2.2);
		m.base=mix(base*vec3(.62,.58,.70),base*vec3(1.14,1.10,1.12)+vec3(.013,.008,.008),sheer);
		m.rough=.40;
		m.sheen=.10;
		m.mirror=.55;
	}else if(kind==5){
		m.rough=.06;
		m.f0=vec3(.10);
		m.base=vec3(.16,.025,.50)*(.35+.9*dot(base,vec3(.33)));
	}
	return m;
}
// Facets of the jewel: light enters, bounces off the back and returns coloured.
vec3 fire(vec3 base, vec3 n, vec3 view, vec2 uv, float nv, mat4 to_world){
	vec3 inside=refract(-view,n,.62);
	vec3 back=reflect(inside,normalize(n+vec3(sin(uv.x*190.),cos(uv.y*170.),0.)*.55));
	float hit=pow(max(0.,dot(normalize((to_world*vec4(back,0.)).xyz),sun_dir)),6.);
	return base*.35+vec3(.42,.10,.95)*hit*.55+vec3(.08,.02,.22)*pow(1.-nv,2.);
}
// The lamp in the surface: GGX with Smith visibility and Schlick's Fresnel.
vec3 glint(vec3 f0, float rough, float nl, float nv, float nh, float vh){
	float a=max(rough*rough,.012);
	float a2=a*a;
	float q=nh*nh*(a2-1.)+1.;
	float spread=a2/(3.14159*q*q);
	float seen=.5/mix(2.*nl*nv,nl+nv,a);
	return min(spread*seen*nl*3.14159,6.)*(f0+(1.-f0)*pow(1.-vh,5.));
}
// Uneven strands, as a wave along the texture.
float strand(float x){
	float i=floor(x);
	float a=fract(sin(i*91.17)*4375.5);
	float b=fract(sin((i+1.)*91.17)*4375.5);
	return mix(a,b,smoothstep(0.,1.,x-i));
}
vec3 strand_direction(vec3 n, vec3 up, vec2 uv){
	return normalize(up-n*dot(up,n)+n*(strand((uv.x-uv.y)*150.)-.5)*.17);
}
