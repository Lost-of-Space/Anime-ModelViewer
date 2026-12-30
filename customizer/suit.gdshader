shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://customizer/sport.gdshaderinc"
uniform vec3 fabric : source_color = vec3(.23,.24,.45);
uniform vec3 skin : source_color = vec3(.99,.82,.76);
void fragment(){
	float x = UV2.x;
	float y = UV2.y;
	vec3 trim = vec3(.92,.61,.21);
	vec3 dark = fabric * .32;
	float panel = smoothstep(.065,.072,x-.27*abs(y-1.145));
	vec3 col = mix(fabric, fabric*.63,panel);
	if(y<.38 || (x>.53 && y>1.31)) col = dark;
	if(abs(y-.38)<.005 || (abs(x-.53)<.006 && y>1.31)) col=trim;
	if(abs(y-1.13)<.031) col=dark;
	if(abs(y-1.106)<.003 || abs(y-1.154)<.003) col=trim;
	float collar=y-.44*min(x,.16);
	if(collar>1.334 && x<.245) col=mix(vec3(.83,.81,.92),fabric,smoothstep(.14,.225,x));
	if(abs(collar-1.334)<.005 && x<.163) col=trim;
	if(y>1.472 && x<.075) col=dark;
	if(y>1.502 && x<.075) col=skin;
	if(sport){
		float edge=sport_edge(UV2);
		col=edge<0.?skin:sport_color(UV2,fabric,edge);
	}
	ALBEDO=col;
	ROUGHNESS=.65;
}
