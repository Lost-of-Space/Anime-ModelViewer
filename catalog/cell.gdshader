shader_type canvas_item;
render_mode unshaded;

// A character on a tile. `focus` is the face in the picture, it always comes to `place`.
// With `lift` the frame begins lower and the character stands out over it.
global uniform vec4 ui_mint;
global uniform float ui_cards;  // how much of the hue the glass plates have
uniform sampler2D screen : hint_screen_texture,repeat_disable,filter_linear;
uniform bool glass=false;       // a clear frosted plate behind the character
uniform vec2 extent=vec2(150.,190.);
uniform vec2 focus=vec2(.5,.15);
uniform vec2 place=vec2(.5,.33);
uniform float span=.44;         // how much of the height is seen
uniform float radius=20.;
uniform float lift;             // pixels
uniform float strip;            // a dark band under the name instead of the gradient, 0..1
uniform float art;              // fades in when it arrives
uniform float cutout=1.;        // the picture has no background of its own
uniform float heat;
uniform float push;
uniform float selected;
uniform float plain=.45;        // the frame of one that is not chosen
uniform float ground=.75;       // darkness under the name
uniform vec2 pointer=vec2(.5);
uniform float bright=.45;       // the middle of the background
uniform float deep=.65;         // its corners
uniform vec3 hue=vec3(.5,.55,.65);

varying float whole;            // how visible the tile is
void vertex(){
	whole=COLOR.a;
}
// How much of the figure stands at a place of the tile above the frame.
float figure(sampler2D map,vec2 at,vec2 to_uv,vec2 origin){
	vec2 uv=origin+at*to_uv;
	vec2 off=step(vec2(0.),uv)*step(uv,vec2(1.));
	return texture(map,uv).a*off.x*off.y;
}
// The figure ends at the sides and at the top of the tile in a round-cornered frame,
// so its outline goes on there as an even line.
float limit(vec2 at,float wide){
	vec2 q=abs(at-extent*.5)-extent*.5+1.+radius;
	return clamp(.5-(length(max(q,0.))+min(max(q.x,q.y),0.)-radius+wide),0.,1.);
}
// What lies behind the tile, blurred.
vec3 frosted(vec2 uv,vec2 pix){
	vec3 sum=vec3(0.);
	for(int i=0;i<20;i++){
		float a=float(i)*2.39996323;
		sum+=textureLod(screen,uv+vec2(cos(a),sin(a))*sqrt((float(i)+.5)/20.)*14.*pix,0.).rgb;
	}
	return sum/20.;
}
void fragment(){
	vec2 at=UV*extent;
	float px=max(fwidth(at.x),.001);
	vec2 half_size=(extent-vec2(0.,lift))*.5*(1.-.02*push)-1.;
	vec2 p=at-vec2(extent.x*.5,(extent.y+lift)*.5);
	vec2 q=abs(p)-half_size+radius;
	float d=length(max(q,0.))+min(max(q.x,q.y),0.)-radius;
	float inside=clamp(.5-d/px,0.,1.);
	float zoom=span*(1.-.05*heat);
	float ratio=TEXTURE_PIXEL_SIZE.y/TEXTURE_PIXEL_SIZE.x;
	vec2 uv=focus+((at/extent-place)-(pointer-.5)*.025*heat)*vec2(extent.x/extent.y/ratio,1.)*zoom;
	vec4 print=texture(TEXTURE,uv);
	vec2 off=step(vec2(0.),uv)*step(uv,vec2(1.));
	print.a*=off.x*off.y*art;
	float down=clamp((at.y-lift)/(extent.y-lift),0.,1.);
	float glow=length((vec2(at.x/extent.x,down)-vec2(.5,.38))*vec2(1.,1.1));
	vec3 color=mix(mix(hue,vec3(1.),bright),hue*deep,smoothstep(0.,.85,glow));
	if(glass){
		vec3 clear=mix(frosted(SCREEN_UV,SCREEN_PIXEL_SIZE),vec3(1.),.26);
		// Light from above and a little depth at the edge, no colour of its own.
		clear*=1.-.07*smoothstep(.15,1.,down)-.05*exp(-max(0.,-d-2.)*.35);
		color=mix(clear,color,ui_cards);
	}
	color=mix(color,print.rgb,print.a);
	color*=1.+.07*heat;
	color=mix(color,vec3(.04,.05,.08),ground*(1.-strip)*smoothstep(.62,1.,down));
	color=mix(color,vec3(.05,.06,.09),.80*strip*step(extent.y-44.,at.y));
	vec3 rim=mix(vec3(1.),ui_mint.rgb*vec3(.61,.92,.91),selected);
	float wide=1.4+1.6*selected;
	float line=smoothstep(-wide-1.,-wide,d)*mix(min(1.,plain+.25*heat),1.,selected);
	if(lift<1.){
		color=mix(color,rim,line);
		COLOR=vec4(color,inside*whole);
	}else{
		// The character stands before the upper edge of the frame, and the line of the
		// frame goes around the character there.
		vec2 to_uv=vec2(extent.x/extent.y/ratio,1.)*zoom/extent;
		vec2 origin=uv-at*to_uv;
		float reach=smoothstep(lift+radius+2.,lift+radius-8.,at.y)*cutout*art;
		float body=figure(TEXTURE,at,to_uv,origin)*limit(at,wide)*reach;
		float around=0.;
		for(int i=0;i<16;i++){
			float a=float(i)*.392699;
			vec2 near=at+vec2(cos(a),sin(a))*wide;
			around=max(around,figure(TEXTURE,near,to_uv,origin)*limit(near,wide));
		}
		float shell=clamp(around*reach-body,0.,1.)*(1.-smoothstep(-1.,.5,-d-wide));
		color=mix(color,rim,line*(1.-body));
		vec3 above=mix(rim,print.rgb,body/max(.001,max(body,shell)));
		float strong=mix(min(1.,plain+.25*heat),1.,selected);
		float a=max(body,shell*strong);
		// Inside the frame the tile itself, outside of it the figure and its outline.
		COLOR=vec4(mix(above,color,inside),max(inside,a)*whole);
	}
}
