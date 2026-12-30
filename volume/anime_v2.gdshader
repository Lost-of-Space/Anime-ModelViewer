shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, fog_disabled;
#include "res://volume/studio_light.gdshaderinc"
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 tint : source_color = vec4(1.);
uniform int kind;
uniform bool baked = false;
varying vec3 pigment;

void fragment(){
	vec4 pixel = texture(paint,UV)*tint;
	if(pixel.a<.32) discard;
	if(!FRONT_FACING) NORMAL=-NORMAL;
	vec3 rgb=OUTPUT_IS_SRGB?pow(pixel.rgb,vec3(2.2)):pixel.rgb;
	float value=dot(rgb,vec3(.213,.715,.072));
	pigment=max(vec3(0.),mix(vec3(value),rgb,baked?1.:1.09));
	ALBEDO=vec3(0.);
	ROUGHNESS=1.;
	SPECULAR=0.;
}

void light(){
	float d=dot(NORMAL,LIGHT);
	float penumbra=max(.045,fwidth(d));
	float lit=smoothstep(-.13-penumbra,-.13+penumbra,d)*smoothstep(.26,.68,ATTENUATION);
	float edge=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	vec3 shadow=(kind==2 || kind==3)?vec3(.91,.56,.61):vec3(.56,.54,.76);
	float strength=baked?.42:1.;
	if(kind==3) strength*=.55;
	vec3 tone=pigment*mix(shadow,vec3(1.),1.-strength*(1.-lit));
	tone*=mix(vec3(1.),sun,.24);
	float rim=smoothstep(.68,.84,edge)*smoothstep(.1,.54,d);
	tone+=rim*vec3(.12,.105,.15)*strength;
	if(kind==1){
		float band=dot(NORMAL,normalize(VIEW+LIGHT));
		tone+=vec3(.11,.09,.14)*smoothstep(.91,.95,band)*lit*strength;
	}
	SPECULAR_LIGHT+=kind>=6?pigment:tone;
}
