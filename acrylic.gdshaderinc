uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec2 extent;
uniform vec2 pointer = vec2(-500.);
float sdf(vec2 p,vec2 half_size,float r) {
	vec2 q = abs(p)-half_size+r;
	return length(max(q,vec2(0.)))+min(max(q.x,q.y),0.)-r;
}
vec3 acrylic(vec2 uv, vec2 pixel, float tint) {
	vec3 c = textureLod(scene,uv,4.35).rgb;
	vec2 v = pixel*13.;
	c = (c*2.+textureLod(scene,uv+v,4.).rgb+textureLod(scene,uv-v,4.).rgb
	    +textureLod(scene,uv+vec2(v.x,-v.y),4.).rgb+textureLod(scene,uv+vec2(-v.x,v.y),4.).rgb)/6.;
	float lum = dot(c,vec3(.2126,.7152,.0722));
	c = mix(vec3(lum),c,1.5);
	float grain = fract(52.982*fract(dot(uv/pixel,vec2(.06711056,.00583715))))-.5;
	return mix(c,vec3(.985,.99,1.),tint)+grain*.025;
}
float reveal(vec2 pos){
	vec2 delta = (pos-pointer)/132.;
	return exp(-dot(delta,delta));
}
