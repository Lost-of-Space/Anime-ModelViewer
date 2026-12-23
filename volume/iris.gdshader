shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.);
uniform bool hair;
uniform bool skin;
uniform bool face;
uniform bool detail;
uniform bool jewel;
uniform bool iris;
varying vec3 pigment;

void fragment(){
	vec4 tex=texture(paint,UV)*tint;
	if(tex.a<.25) discard;
	vec3 base=tex.rgb;
	float luma=dot(base,vec3(.24,.65,.11));
	pigment=max(vec3(.0),mix(vec3(luma),base,1.16));
	if(!FRONT_FACING) NORMAL=-NORMAL;
	ALBEDO=pigment;
	SPECULAR=0.;
	ROUGHNESS=.75;
}

void light(){
	vec3 n=normalize(NORMAL);
	float d=dot(n,LIGHT);
	float nv=clamp(dot(n,VIEW),0.,1.);
	vec3 h=normalize(LIGHT+VIEW);
	float nh=max(0.,dot(n,h));
	float shadow=smoothstep(.06,.94,ATTENUATION);
	float lit=smoothstep(-.04,.19,d)*shadow;
	float half_tone=smoothstep(-.38,.45,d)*(.3+.7*shadow);
	vec3 cool=vec3(.57,.56,.76);
	vec3 warm=vec3(1.085,1.025,1.);
	if(skin) cool=vec3(.82,.625,.71);
	vec3 tone=mix(cool,warm,.56*lit+.29*half_tone+.15*max(d,0.));
	if(face){
		float soft=mix(.25,.8,smoothstep(-.38,.55,d))+.2*shadow;
		tone=mix(vec3(.96,.77,.83),vec3(1.04,1.,.99),soft);
	}
	vec3 result=pigment*tone;
	// A broad strip of reflected light follows the hair, with broken tips.
	if(hair){
		float band=exp(-pow(abs(n.y-.34+.085*n.x)*9.,2.));
		float filament=smoothstep(.56,.84,pigment.b);
		result+=vec3(.095,.09,.15)*band*filament*(.35+.65*lit);
		result+=vec3(.055,.05,.08)*pow(nh,21.)*shadow;
	}else if(jewel){
		result+=vec3(.72,.92,1.)*pow(nh,35.)*shadow;
		result+=vec3(.28,.16,.34)*pow(1.-nv,2.);
	}else if(!skin && !detail){
		result+=vec3(.15,.13,.17)*pow(nh,28.)*shadow;
	}
	// Cool backlight on the shadow side, warm glints on the lit edge.
	float rim=smoothstep(.3,.85,1.-nv);
	float edge_light=clamp(dot(n,normalize(vec3(.8,.42,-.22))),0.,1.);
	vec3 edge=mix(vec3(.39,.53,.85),vec3(1.,.83,.71),lit);
	result+=edge*rim*(.065+.52*edge_light)*(skin?.48:1.);
	if(detail) result=pigment*(.93+.07*shadow);
	if(iris) result=pigment*vec3(1.055,1.,1.03)+vec3(.018,.006,.016);
	DIFFUSE_LIGHT+=result/max(pigment,vec3(.025));
}
