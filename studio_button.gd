extends BaseButton

const UI = preload("res://style.gd")
const PAD := 12. # between the edge of the row and whatever it holds
var text := "":
	set(value):
		text = value
		queue_redraw()
var icon: Texture2D
var primary := false
var rail := false
var centered := false
var switch := false
var motion: Tween
var heat := 0.:
	set(value):
		heat = value
		queue_redraw()

func _ready():
	focus_mode = FOCUS_ALL
	custom_minimum_size.y = 38
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_entered.connect(animate.bind(1.))
	mouse_exited.connect(animate.bind(0.))
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	button_down.connect(queue_redraw)
	button_up.connect(queue_redraw)

func animate(target: float):
	if motion: motion.kill()
	motion = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	motion.tween_property(self,"heat",target,.14)

func _draw():
	var font := get_theme_default_font()
	var active := toggle_mode and button_pressed and not switch
	var hover := 0. if disabled else heat
	var dark := primary or active
	var tint := Color.WHITE if dark else UI.INK
	if disabled: tint.a = .45
	var y := roundf(size.y*.5) + (1. if get_draw_mode() == DRAW_PRESSED and not toggle_mode else 0.)
	var fill := Color("e2e4e7")
	fill.a = hover*.75 if rail else .45+hover*.5
	if dark: fill = UI.INK.lerp(Color("414347"),hover)
	if disabled: fill = Color("e7e8ea")
	var rect := Rect2(Vector2.ZERO,size)
	draw_style_box(UI.box(fill,4),rect)
	if has_focus() and not is_hovered():
		draw_style_box(UI.box(Color.TRANSPARENT,4,Color("73777f")),rect)
	var x := PAD
	var fs := 15
	var length := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
	if centered: x = roundf((size.x-length)*.5)
	if icon:
		var width := icon.get_width()
		if text.is_empty(): x = roundf((size.x-width)*.5)
		elif not rail: x = maxf(PAD,roundf((size.x-width-9-length)*.5))
		if rail and not text.is_empty(): x += roundf(hover*3)
		draw_texture(icon,Vector2(x,y-width*.5),tint)
		x += width+9
	if switch:
		var track := Rect2(size.x-PAD-36,y-9,36,18)
		draw_style_box(UI.box(UI.INK if button_pressed and not disabled else Color("c6c9cd"),4),track)
		draw_style_box(UI.box(Color.WHITE,2),Rect2(track.position+Vector2(20 if button_pressed else 3,3),Vector2(13,12)))
	if not text.is_empty():
		var baseline := roundf(y+(font.get_ascent(fs)-font.get_descent(fs))*.5)
		draw_string(font,Vector2(x,baseline),text,HORIZONTAL_ALIGNMENT_LEFT,maxf(1,size.x-x-(PAD+44. if switch else 6.)),fs,tint)
	if rail and not text.is_empty():
		draw_string(font,Vector2(size.x-24,y+5),str(get_index()+1),HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color(tint,.65))
