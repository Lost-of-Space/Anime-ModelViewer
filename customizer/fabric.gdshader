shader_type spatial;
render_mode cull_disabled;
uniform vec3 cotton : source_color;
uniform int cut;
uniform bool blouse;
uniform bool cuff;
uniform bool anime_v2 = false;
uniform float panel_length;
float line(float dist,float width){
	float aa=max(fwidth(dist)*.6,.0003);
	return 1.-smoothstep(width-aa,width+aa,abs(dist));
}
void fragment(){
	if(!FRONT_FACING) NORMAL=-NORMAL;
	float t=UV.y;
	float a=UV.x;
	float hem=line(t-.951,.008);
	float seam=0.;
	float trim=0.;
	vec3 base=cotton;
	if(blouse && cut==3){
		// Coordinates in metres keep seams independent of pattern length.
		float edge=panel_length-(cuff?t*panel_length:t);
		hem=line(edge-.008,.0013);
		if(cuff){
			base*=mix(vec3(.84,.85,.93),vec3(1.),smoothstep(.033,.035,edge));
			seam=.31*line(edge-.036,.0015);
			trim=line(edge-.029,.001);
		}else{
			float band=1.-smoothstep(.021,.024,a);
			base*=1.-.12*band;
			seam=.32*line(a-.022,.0013)+.25*line(a-.003,.00085);
			trim=.64*line(a-.019,.00085);
		}
		// Tone-on-tone stitching on the shirt, with separate metal buttons.
		base*=1.-.24*hem-.18*trim;
		hem=0.;
		trim=0.;
	}else if(blouse){
		float front=abs(a-.5);
		if(!cuff){
			float edge=.115+.18*max(0.,1.-front*5.);
			float collar=1.-smoothstep(edge-.004,edge+.004,t);
			base=mix(base,cotton*vec3(.48,.4,.67),collar);
			trim=line(t-edge,.005);
			seam=line(front-.012,.001)*.25;
			vec2 b=vec2(front*2.2,mod(t-.32,.113)-.056);
			if(t>.32 && t<.82) trim=max(trim,1.-smoothstep(.010,.015,length(b)));
		}
		if(cut==1) hem=max(hem,line(t-.92,.005));
	}else{
		if(cut==2 && !cuff) hem=0.;
		if(cut==0) base*=mix(.69,1.,smoothstep(-1.,1.,sin(a*87.9646)));
		if(t<.13 && !cuff) base*=.52;
		if(!cuff) trim=line(t-.119,.005);
	}
	base*=1.-seam;
	float metal=max(hem,trim);
	ALBEDO=mix(base,vec3(.96,.68,.31),metal)*(FRONT_FACING?1.:.67);
	ROUGHNESS=mix(.79,.32,metal);
	METALLIC=metal*.45;
	RIM=.26;
	RIM_TINT=.65;
	if(anime_v2){
		float lit=smoothstep(.05,.14,dot(NORMAL,normalize(vec3(.45,.72,.58))));
		EMISSION=ALBEDO*mix(vec3(.75,.73,.86),vec3(1.),lit);
		ALBEDO=vec3(0.);
		SPECULAR=0.;
		RIM=0.;
	}
}
