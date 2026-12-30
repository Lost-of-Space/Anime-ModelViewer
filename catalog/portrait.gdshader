shader_type canvas_item;
render_mode unshaded;

global uniform vec4 ui_mint;
uniform vec2 extent;
uniform vec2 pointer = vec2(.5);
uniform float heat = 0.;
uniform float push = 0.;
uniform float selected = 0.;
uniform bool has_art = false;
uniform vec2 focus = vec2(.67,.31);
uniform float span = .39;

varying float whole;            // how visible the card is
void vertex(){
	whole=COLOR.a;
}
void fragment(){
	vec2 p = (UV-.5)*extent;
	vec2 q = abs(p)-extent*.5+12.;
	float d = length(max(q,0.))+min(max(q.x,q.y),0.)-12.;
	vec2 n = normalize(max(q,vec2(.001)))*sign(p);
	float edge = smoothstep(-6.,0.,d);
	vec2 coords = UV + edge*edge*n*vec2(.014,.037);
	float zoom = 1.-.052*heat+.035*push;
	vec2 parallax = (pointer-.5)*heat;
	vec2 scale = span*vec2(1.,extent.y/extent.x*TEXTURE_PIXEL_SIZE.y/TEXTURE_PIXEL_SIZE.x);
	vec2 uv = focus+((coords-vec2(.726,.39))*zoom-parallax*.035)*scale;
	uv.y = clamp(uv.y,.045,.94);
	vec3 under = vec3(.15,.21,.29);
	vec3 art = under;
	if(has_art){
		art = texture(TEXTURE,uv).rgb;
		under = textureLod(TEXTURE,vec2(.64,.64),6.).rgb;
	}
	vec3 dark = mix(vec3(.046,.06,.1),under,.29-.17*UV.y);
	vec3 col = mix(dark,art,smoothstep(.15,.67,coords.x));
	col *= 1.-.32*smoothstep(.59,1.,UV.y);
	float sheen = exp(-22.*pow(abs(UV.x+.22*UV.y-pointer.x),2.));
	col += heat*(sheen*.085+.026);
	vec3 light = mix(vec3(.84,.9,1.),mix(ui_mint.rgb,vec3(1.),.22),selected);
	col += light*(.13+.34*heat)*edge*(.6-.34*n.y);
	col = mix(col,light,(.4+.56*selected)*smoothstep(-2.-selected,-.55-selected,d));
	COLOR = vec4(col,(1.-smoothstep(-1.,0.,d))*whole);
}
