extends "res://studio_button.gd"

# A glass button: a round-ended row, a tile with its picture above the name, or a row
# with a second line. With `switch` it is a line of text with a glass capsule.
const Plate = preload("res://controls/plate.gd")
const Engraving = preload("res://controls/engraving.gd")
const TRACK := Vector2(44,24)
var tile := false
var gap := 10.                # between the picture and the name
var carved := false:          # no glass at all, the print is cut into the panel
	set(value):
		carved = value
		if plate: plate.shown = not value
var ghost := false            # glass only under the pointer or when chosen
var print_size := 16          # of the name, smaller when it does not fit
var photo: Texture2D:         # a picture that fills the tile
	set(value):
		if photo==value: return
		photo = value
		appear = 0.
var appear := 0.
var note := "":
	set(value):
		note = value
		queue_redraw()
var plate: Plate
var bead: Plate
var ring := false
var slide := 0.
var slide_speed := 0.
var drawn := Vector4.ZERO
var pose := Transform2D.IDENTITY   # how the print is moved with the glass

func _ready():
	var tall := custom_minimum_size.y
	super()
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size.y = tall if tall>0. else (78. if tile else (54. if not note.is_empty() else 40.))
	if switch:
		plate = Plate.new(self,false,9.)
		plate.value("shadow",.5)
		bead = Plate.new(self,false,9.)
		bead.value("shadow",.7)
		bead.paint(Color(1.,1.,1.,.66),true)
		slide = float(button_pressed)
		resized.connect(roll)
		roll()
	else:
		plate = Plate.new(self,false,11.,20. if tile or not note.is_empty() else -1.)
		plate.ghost = ghost
		plate.shown = not carved
		plate.value("high",14.)
		dress(true)
	button_down.connect(func(): touch(true))
	button_up.connect(func(): touch(false))
	# The outline is for the keyboard only.
	focus_entered.connect(func():
		ring = not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		queue_redraw())

func touch(on: bool):
	var piece := bead if switch else plate
	piece.down = on

func active() -> bool:
	return toggle_mode and button_pressed and not switch

func dress(now := false):
	plate.paint(Plate.MINT if active() else Plate.CLEAR,now)
	plate.value("dark",float(primary))
	plate.hot = is_hovered() and not disabled
	plate.chosen = active()
	plate.value("strength",.35 if disabled else 1.)

func roll():
	var at := Rect2(Vector2(size.x-TRACK.x-2.,roundf((size.y-TRACK.y)*.5)),TRACK)
	plate.place(at)
	plate.paint(Color(Plate.MINT,Plate.MINT.a*clampf(slide,0.,1.)),true)
	# On its way the bead is stretched a little, like a drop.
	var wide := 18.+minf(8.,absf(slide_speed)*1.1)
	var x := lerpf(at.position.x+3.,at.end.x-3.-wide,clampf(slide,0.,1.))
	bead.place(Rect2(x,at.position.y+3.,wide,18.))

func _process(dt: float):
	if not is_visible_in_tree(): return
	if photo and appear<1.:
		appear = minf(1.,appear+dt*4.)
		queue_redraw()
	if not switch:
		dress()
		# The print follows the glass, but only when that can be seen.
		var sink := plate.sink()
		var now := Vector4(snappedf(plate.growth(),.0005),snappedf(sink.x,.05),snappedf(sink.y,.05),0.)
		if carved: now = Vector4(1.,Engraving.Palette.values.carve,snappedf(Plate.lamp,.02),0.)
		if now!=drawn:
			drawn = now
			queue_redraw()
		return
	bead.hot = is_hovered() and not disabled
	var goal := float(button_pressed)
	if slide==goal and slide_speed==0.: return
	var rate := 20.
	var error := slide-goal
	var b := slide_speed+rate*error
	var decay := exp(-rate*dt)
	slide = goal+(error+b*dt)*decay
	slide_speed = (slide_speed-rate*b*dt)*decay
	if absf(slide-goal)<.002 and absf(slide_speed)<.02:
		slide = goal
		slide_speed = 0.
	roll()

# The largest size up to `most` in which the text fits.
static func fit(font: Font, caption: String, most: int, room_left: float) -> int:
	var fs := most
	while fs>10 and font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x>room_left: fs -= 1
	return fs

func print_line(font: Font, caption: String, at: Vector2, fs: int, tint: Color, wide := -1.):
	UI.print_fine(self,pose,caption,Vector2(at.x,at.y+(font.get_ascent(fs)-font.get_descent(fs))*.5),fs,tint,wide)

func _draw():
	var font := get_theme_default_font()
	var tint := Color.WHITE if primary else UI.INK
	if disabled: tint.a = .55 if primary else .42
	if ring and has_focus():
		var line := UI.box(Color.TRANSPARENT,int(minf(size.y*.5,20.))+3,Color(.13,.45,.47,.8))
		line.set_border_width_all(2)
		draw_style_box(line,Rect2(Vector2.ZERO,size).grow(3.))
	if carved:
		draw_carved()
		return
	if not switch and plate:
		var grown := drawn.x if drawn.x>0. else 1.
		pose = Transform2D(0.,Vector2.ONE*grown,0.,size*.5*(1.-grown)+Vector2(drawn.y,drawn.z))
		draw_set_transform_matrix(pose)
	var y := size.y*.5
	if tile: draw_tile(font,tint)
	else: draw_row(font,tint,y)

func draw_carved():
	var font := get_theme_default_font()
	var seen := .4 if disabled else 1.
	if icon and text.is_empty():
		Engraving.picture(self,icon,size*.5,heat,seen)
		return
	var fs := fit(font,text,print_size,size.x-8.)
	var wide := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	Engraving.words(self,Vector2((size.x-wide)*.5,size.y*.5+(font.get_ascent(fs)-font.get_descent(fs))*.5),text,fs,heat,seen)

func draw_tile(font: Font, tint: Color):
	var y := size.y*.5
	var apart := 7.
	var fs := fit(font,text,print_size,size.x-12.)
	var wide := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	if photo:
		var area := Rect2(6.,5.,size.x-12.,size.y-28.)
		var scaled := photo.get_size()*(area.size.y/photo.get_height())
		var part := minf(1.,area.size.x/scaled.x)
		var source := Rect2(Vector2(photo.get_width()*(1.-part)*.5,0.),Vector2(photo.get_width()*part,photo.get_height()))
		draw_texture_rect_region(photo,Rect2(area.get_center().x-scaled.x*part*.5,area.position.y,scaled.x*part,area.size.y),source,Color(1.,1.,1.,appear))
		print_line(font,text,Vector2((size.x-wide)*.5,size.y-14.),fs,tint)
		return
	var picture := Vector2(icon.get_width()+apart,icon.get_height()+apart) if icon else Vector2.ZERO
	if size.y<64.:
		# In a low window the picture moves next to the name.
		fs = fit(font,text,print_size,size.x-24.-picture.x)
		wide = font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		var x := (size.x-wide-picture.x)*.5
		if icon: draw_texture(icon,Vector2(x,y-icon.get_height()*.5),tint)
		print_line(font,text,Vector2(x+picture.x,y),fs,tint)
		return
	var top := y-(fs*1.2+picture.y)*.5
	if icon: draw_texture(icon,Vector2((size.x-icon.get_width())*.5,top),tint)
	print_line(font,text,Vector2((size.x-wide)*.5,top+picture.y+fs*.6),fs,tint)

func draw_row(font: Font, tint: Color, y: float):
	if primary and note.is_empty() and UI.medium: font = UI.medium
	var side := 2. if switch else 18.
	var most := size.x-side*2.-(TRACK.x+10. if switch else 0.)
	var x := side
	if icon and not text.is_empty(): most -= icon.get_width()+gap
	var fs := fit(font,text,print_size,most)
	var length := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	if icon and text.is_empty(): x = (size.x-icon.get_width())*.5
	elif centered: x = maxf(side,(size.x-length-(icon.get_width()+gap if icon else 0.))*.5)
	if icon:
		# A wide main button has its picture at the start and the name in the middle.
		var apart := primary and centered and size.x>=250.
		draw_texture(icon,Vector2(side if apart else x,y-icon.get_height()*.5),tint)
		x = (size.x-length)*.5 if apart else x+icon.get_width()+gap
	if text.is_empty(): return
	if note.is_empty(): print_line(font,text,Vector2(x,y),fs,tint,maxf(1.,most+1.))
	else:
		print_line(font,text,Vector2(x,y-9.),fs,tint,maxf(1.,most+1.))
		UI.print_fine(self,pose,note,Vector2(x,y+15.),12,Color(Color(.80,.79,.90) if primary else UI.MUTED,tint.a),maxf(1.,most))
