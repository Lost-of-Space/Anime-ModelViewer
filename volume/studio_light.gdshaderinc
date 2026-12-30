// The surroundings as light: what a smooth surface mirrors and a rough one collects.
// Directions are in world space, the sides of the open scene follow the picture.
uniform vec3 sun = vec3(1.,.95,.88);          // colour of the key light
uniform vec3 sun_dir = vec3(-.4,.78,.49);
uniform vec3 above = vec3(.93,.95,1.);
uniform vec3 below = vec3(.72,.60,.52);
uniform vec3 side_left = vec3(.80,.78,.77);
uniform vec3 side_right = vec3(.84,.84,.85);
uniform float sides_on_screen = 0.;

vec3 surroundings(vec3 world, vec3 seen, float rough){
	float blur=mix(.10,1.,rough);
	float side=mix(world.x,seen.x,sides_on_screen);
	vec3 col=mix(side_left,side_right,smoothstep(-blur,blur,side));
	col=mix(col,above,smoothstep(.25-blur*.5,.55+blur*.5,world.y));
	col=mix(col,below,1.-smoothstep(-.12-blur*.7,-.12+blur*.7,world.y));
	return col;
}
// Mirror image: the same room with a dark skirting line and the lamp as a soft box.
vec3 mirrored(vec3 world, vec3 seen, float rough){
	vec3 col=surroundings(world,seen,rough);
	float sharp=1.-rough;
	col*=1.-.72*sharp*sharp*exp(-pow((world.y+.10)*5.5,2.));
	float toward=dot(world,sun_dir);
	col+=sun*2.6*sharp*smoothstep(.90-.25*rough,.955+.03*sharp,toward);
	// A tall window opposite the lamp gives metal its second light edge.
	vec3 other=normalize(vec3(-sun_dir.x,.25,-sun_dir.z));
	col+=above*1.1*sharp*smoothstep(.80-.2*rough,.93,dot(world,other));
	return col;
}
// Split-sum approximation by Karis: how much of the mirror image a surface returns.
vec3 returned(vec3 f0, float rough, float nv){
	vec4 r=rough*vec4(-1.,-.0275,-.572,.022)+vec4(1.,.0425,1.04,-.04);
	float a=min(r.x*r.x,exp2(-9.28*nv))*r.x+r.y;
	vec2 ab=vec2(-1.04,1.04)*a+r.zw;
	return f0*ab.x+ab.y;
}
