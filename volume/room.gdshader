shader_type spatial;
render_mode unshaded, fog_disabled, cull_back;
uniform vec3 tint : source_color;
uniform int finish;
uniform float opacity = 1.;
uniform vec3 extent=vec3(1.);
varying vec2 panel_uv;
varying vec3 world;
varying vec3 normal;
void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	normal = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	panel_uv=vec2(.5)+VERTEX.xy*vec2(1.,-1.)/extent.xy;
}
float hash(float n){return fract(sin(n*53.47)*1243.71);}
void fragment(){
	vec2 uv=panel_uv;
	vec3 color=tint;
	if(finish==1){
		// Staggered oak planks with a broad shaft of light from the window.
		vec2 p=world.xz*vec2(4.8,.74);
		float row=floor(p.x);
		p.y+=hash(row);
		float id=row+floor(p.y)*37.;
		vec2 gap=abs(fract(p)-.5);
		vec2 aa=max(fwidth(p),vec2(.001));
		vec2 seam=smoothstep(.5-aa,.5+aa,gap);
		float grain=sin(89.*p.x+sin(5.*p.y+id)+.6*sin(44.*p.x));
		color+=.045*(hash(id)-.5)+.009*grain*(1.-smoothstep(.01,.05,aa.x));
		color*=1.-.14*max(seam.x,seam.y);
		float x=world.x-.58*world.z;
		float light=smoothstep(-1.35,-1.15,x)*(1.-smoothstep(.96,1.15,x));
		light*=smoothstep(.012,.11,abs(fract(x*1.3)-.5));
		color+=vec3(.118,.101,.068)*light*(1.-smoothstep(-.8,1.7,world.z));
		color-=.17*exp(-max(0.,min(2.9-abs(world.x),2.4-abs(world.z)))*6.);
		color-=.08*exp(-dot(world.xz,world.xz)*.94);
	}else if(finish==2){
		color+=.035*(1.-uv.y);
		color-=.13*exp(-min(uv.x,1.-uv.x)*22.)+.17*exp(-abs(1.-uv.y)*18.);
		color+=vec3(.065,.057,.034)*(1.-smoothstep(.0,.55,abs(uv.x-.25)));
		vec2 wall=(uv-.5)*extent.xy;
		if(extent.x>5.){
			vec2 frame=abs(wall-vec2(1.5,-.17))-vec2(.47,.56);
			color-=.16*exp(-length(max(frame,vec2(0.)))*18.);
			vec2 cabinet=abs(wall-vec2(1.56,1.32))-vec2(.94,.3);
			color-=.2*exp(-length(max(cabinet,vec2(0.)))*10.);
		}else{
			float shade=exp(-abs(fract((wall.y+.53)/.58)-.5)*7.);
			color-=.14*shade*(1.-smoothstep(.93,1.11,abs(wall.x-.85)))*(1.-smoothstep(.67,.93,abs(wall.y)));
		}
	}else if(finish==3){
		// Frosted window with distant silhouettes.
		color=mix(vec3(.62,.76,.91),vec3(1.,.96,.865),smoothstep(.0,.85,uv.y));
		float city=floor(uv.x*14.);
		color=mix(color,vec3(.66,.74,.8),.55*smoothstep(.7,.735,uv.y-hash(city)*.18));
		color+=.1*exp(-length(uv-vec2(.32,.38))*3.);
	}else if(finish==4){
		float y=1.-uv.y;
		if(length((uv-vec2(.64,.32))*vec2(.8,1.))<.135) color=vec3(.86,.56,.39);
		if(y<.4+.12*sin(uv.x*5.)) color=vec3(.58,.68,.69);
		if(y<.32-.15*cos(uv.x*3.5)) color=vec3(.36,.49,.54);
		if(y<.17+.1*cos(uv.x*4.)) color=vec3(.21,.32,.38);
	}else{
		color*=.84+.19*dot(normal,normalize(vec3(-.7,1.,.25)));
	}
	ALBEDO=OUTPUT_IS_SRGB?color:pow(max(color,vec3(0.)),vec3(2.2));
	#ifdef FADE
	ALPHA=opacity;
	#endif
}
