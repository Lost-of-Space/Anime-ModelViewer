extends BaseButton

# One character of the catalogue, or one look in the panel of a character.
const UI = preload("res://style.gd")
const Fit = preload("res://controls/button.gd")
const People = preload("res://catalog/people.gd")
const Palette = preload("res://controls/palette.gd")
var look := []
var caption := ""
var note := ""
var saved := false
var picked := false
var small := false
var centered := false         # the name stands in the middle of the lower edge
var figures := false          # the character stands out over the frame
var raised := 0.
var pictures
var art := TextureRect.new()
var mat := ShaderMaterial.new()
var heat := 0.
var push := 0.
var glow := 0.
var seen := 0.
var pointer := Vector2(.5,.5)
const TICK := 17
var tick: Texture2D           # it is on this computer

func _init():
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.shader = preload("res://catalog/cell.gdshader")
	art.material = mat
	art.show_behind_parent = true
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(art)
	art.set_anchors_preset(PRESET_FULL_RECT)
	resized.connect(frame)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func setup(row: Array, title: String, line: String, here: bool, source):
	look = row
	caption = title
	note = line
	saved = here
	pictures = source
	tooltip_text = title
	art.texture = preload("res://catalog/blank.gd").texture()
	aim(mat,look)
	if small:
		mat.set_shader_parameter("radius",16.)
		mat.set_shader_parameter("ground",.5)
	if saved: tick = UI.mark("check",TICK)

# What a picture shows, see people.gd.
static func aim(to: ShaderMaterial, row: Array):
	var drawn: bool = row[2]!=""
	to.set_shader_parameter("glass",true)
	var tone := Color(row[6])
	to.set_shader_parameter("hue",Vector3(tone.r,tone.g,tone.b))
	to.set_shader_parameter("focus",Vector2(row[3],row[4]))
	to.set_shader_parameter("span",row[5])
	to.set_shader_parameter("place",Vector2(.5,.33 if drawn else .5))
	to.set_shader_parameter("cutout",float(drawn))

func frame():
	mat.set_shader_parameter("extent",size)
	if look.is_empty() or look[2]=="": return
	# With the face near the edge of the frame the head stands out.
	mat.set_shader_parameter("lift",raised*size.y*.195)
	mat.set_shader_parameter("strip",raised)
	mat.set_shader_parameter("place",Vector2(.5,lerpf(.33,.30,raised)))
	mat.set_shader_parameter("span",look[5]*(.82 if small else 1.))

func _process(dt: float):
	if not is_visible_in_tree(): return
	var picture: Texture2D = pictures.fetch(look)
	if picture and art.texture!=picture:
		art.texture = picture
		seen = maxf(seen,.001)
	if not picture and seen>0.:
		seen = 0.
		mat.set_shader_parameter("art",0.)
	if seen>0. and seen<1.:
		seen = minf(1.,seen+dt*4.5)
		mat.set_shader_parameter("art",seen)
		queue_redraw()
	var goal := float(figures)
	if raised!=goal:
		raised = goal if absf(raised-goal)<.004 else lerpf(raised,goal,1.-exp(-dt*11.))
		frame()
	var over := is_hovered()
	var pace := 1.-exp(-dt*16.)
	heat = lerpf(heat,float(over or (has_focus() and Input.get_mouse_button_mask()==0)),pace)
	push = lerpf(push,float(get_draw_mode()==DRAW_PRESSED),1.-exp(-dt*34.))
	glow = lerpf(glow,float(picked),pace)
	if over: pointer = pointer.lerp((get_local_mouse_position()/size).clamp(Vector2.ZERO,Vector2.ONE),pace)
	mat.set_shader_parameter("heat",heat)
	mat.set_shader_parameter("push",push)
	mat.set_shader_parameter("selected",glow)
	mat.set_shader_parameter("pointer",pointer)

func _draw():
	var font: Font = UI.strong if UI.strong else get_theme_default_font()
	if seen<1.:
		var letter := caption.left(1)
		var wide := font.get_string_size(letter,HORIZONTAL_ALIGNMENT_LEFT,-1,44).x
		draw_string(font,Vector2((size.x-wide)*.5,size.y*.5+8.),letter,HORIZONTAL_ALIGNMENT_LEFT,-1,44,Color(UI.INK.lerp(Color.WHITE,Palette.values.cards),.45*(1.-seen)))
	var side := 14.
	var fs := Fit.fit(font,caption,15,size.x-side*2.-(TICK*(2. if centered else 1.) if tick else 0.))
	# The name keeps its place whether there is a second line or not.
	var y := size.y-lerpf(28.,25.,raised)
	if centered: side = (size.x-font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x)*.5
	if centered: y = size.y-15.
	if not small: draw_string(font,Vector2(side,y),caption,HORIZONTAL_ALIGNMENT_LEFT,size.x-side*2.+2.,fs,Color.WHITE)
	if note and not small: draw_string(get_theme_default_font(),Vector2(side,size.y-11.),note,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color(1.,1.,1.,.82))
	if tick:
		# On the dark lower edge, in line with the name.
		var at := Vector2(size.x-side_of_tick()-TICK,(y-5. if not small else size.y-15.)-TICK*.5)
		var mint: Color = Palette.values.mint
		draw_texture(tick,at+Vector2(0.,1.),Color(0.,0.,0.,.45))
		draw_texture(tick,at,Color(mint,1.).lerp(Color.WHITE,.25))

func side_of_tick() -> float:
	return 7. if small else 12.
