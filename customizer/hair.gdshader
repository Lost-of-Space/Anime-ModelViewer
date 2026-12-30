shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
uniform vec3 dye : source_color = vec3(.3,.19,.43);
uniform sampler2D strands : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform sampler2D occlusion : hint_default_white, filter_linear_mipmap_anisotropic;
uniform bool textured = false;
uniform bool anime_v2 = false;
uniform vec2 sway = vec2(0.);
uniform float length_bias = 0.;
varying vec3 up;
varying vec3 tone;
varying float fibre;

void vertex(){
	// Positions are measured from the head joint, in metres.
	float free_end = max(0.,.061-VERTEX.y);
	VERTEX.xz += sway*free_end*smoothstep(0.,.17,free_end);
	VERTEX.y -= length_bias*free_end;
	up=normalize(MODELVIEW_MATRIX[1].xyz);
}

void fragment(){
	vec4 tex=texture(strands,UV);
	if(textured && tex.a<.37) discard;
	float ao=texture(occlusion,UV).r;
	if (!FRONT_FACING) NORMAL=-NORMAL;
	float line=sin(UV.x*235.+2.*sin(UV.x*45.));
	fibre=textured?mix(.32,1.12,tex.r)*(.47+.53*ao):.89+.035*line*(1.-smoothstep(.005,.02,fwidth(UV.x)));
	tone=(OUTPUT_IS_SRGB?pow(dye,vec3(2.2)):dye)*fibre;
	ALBEDO=vec3(0.);
	EMISSION=anime_v2?vec3(0.):tone*vec3(.32,.27,.4);
	ROUGHNESS=.68;
}
void light(){
	float nl=dot(NORMAL,LIGHT);
	float sun=smoothstep(-.16,.24,nl)*ATTENUATION;
	vec3 h=normalize(VIEW+LIGHT);
	float band=dot(up,NORMAL)-.74*dot(h,up);
	float shine=exp(-pow(11.*(band+.05),2.))+.28*exp(-pow(22.*(band-.11),2.));
	shine*=smoothstep(.15,.94,dot(h,NORMAL))*sun*fibre;
	float edge=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	vec3 glint=mix(vec3(.16,.14,.21),tone,.37);
	if(anime_v2){
		SPECULAR_LIGHT+=tone*mix(vec3(.68,.62,.83),vec3(1.),smoothstep(.25,.46,sun))+glint*.48*smoothstep(.48,.62,shine);
	}else{
		SPECULAR_LIGHT+=(tone*(.12+.72*sun)+glint*shine+vec3(.13,.11,.18)*edge*(.4+.6*sun))*LIGHT_COLOR/3.14159;
	}
}
