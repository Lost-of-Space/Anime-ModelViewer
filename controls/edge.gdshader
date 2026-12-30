shader_type canvas_item;
render_mode unshaded;

// The edge of a list. The picture of the screen was taken before the rows were drawn,
// so this is the bare panel laid over them, less and less towards the page.
uniform sampler2D screen : hint_screen_texture,repeat_disable,filter_nearest;
varying float whole;
void vertex(){
	whole=COLOR.a;
}
void fragment(){
	COLOR=vec4(textureLod(screen,SCREEN_UV,0.).rgb,smoothstep(0.,1.,UV.y)*whole);
}
