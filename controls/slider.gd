extends HSlider

# A bead of glass in a groove. The coloured part grows from the start of the scale, or
# from zero in the middle when the scale has two sides.
const Plate = preload("res://controls/plate.gd")
const BEAD := Vector2(28,22)
var trough: Plate
var bead: Plate
var home := 0.                # a double click returns here
var resets := true
var x := NAN
var speed := 0.
var holding := false
var marked := false           # zero has a mark while the bead is somewhere else

func _init():
	custom_minimum_size.y = 32
	mouse_default_cursor_shape = CURSOR_HSIZE
	scrollable = false
	for key in ["slider","grabber_area","grabber_area_highlight","focus"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())
	var blank := ImageTexture.create_from_image(Image.create(int(BEAD.x),int(BEAD.y),false,Image.FORMAT_RGBA8))
	for key in ["grabber","grabber_highlight","grabber_disabled"]: add_theme_icon_override(key,blank)
	trough = Plate.new(self,true)
	bead = Plate.new(self,false,13.)
	bead.paint(Color(1.,1.,1.,.66),true)
	bead.value("shadow",.8)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	drag_started.connect(func(): holding = true)
	drag_ended.connect(func(_c): holding = false)

func _ready():
	if resets and tooltip_text.is_empty(): tooltip_text = "Подвійне клацання — скинути"

func _gui_input(event: InputEvent):
	if resets and editable and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.double_click:
		value = home
		accept_event()

func spot(of: float) -> float:
	return BEAD.x*.5+of*(size.x-BEAD.x)

func _process(dt: float):
	if not is_visible_in_tree():
		x = NAN
		return
	var goal := spot(ratio)
	if is_nan(x): x = goal
	var rate := 74.
	var error := x-goal
	var b := speed+rate*error
	var decay := exp(-rate*dt)
	x = goal+(error+b*dt)*decay
	speed = (speed-rate*b*dt)*decay
	var y := size.y*.5
	trough.place(Rect2(6.,roundf(y)-4.,size.x-12.,8.))
	var from := spot(inverse_lerp(min_value,max_value,0.)) if min_value<0. and max_value>0. else 7.
	var middle := size.x*.5
	trough.mat.set_shader_parameter("fill",Vector2(minf(from,x)-middle,maxf(from,x)-middle))
	# Fast movement squeezes the bead a little.
	var stretch := minf(7.,absf(speed)*.006)
	bead.place(Rect2(x-BEAD.x*.5-stretch*.5,roundf(y)-BEAD.y*.5+stretch*.2,BEAD.x+stretch,BEAD.y-stretch*.4))
	bead.hot = editable and (holding or Rect2(Vector2.ZERO,size).has_point(get_local_mouse_position()))
	bead.down = holding
	modulate.a = 1. if editable else .5
	if marked!=(absf(x-from)>BEAD.x*.5+2.):
		marked = not marked
		queue_redraw()

func _draw():
	if marked and min_value<0. and max_value>0.:
		var zero := roundf(spot(inverse_lerp(min_value,max_value,0.)))
		draw_line(Vector2(zero,size.y*.5-10.),Vector2(zero,size.y*.5-6.),Color("20283680"),1.5)
		draw_line(Vector2(zero,size.y*.5+6.),Vector2(zero,size.y*.5+10.),Color("20283680"),1.5)
	if has_focus() and Input.get_mouse_button_mask()==0:
		draw_line(Vector2(8.,size.y-2.),Vector2(size.x-8.,size.y-2.),Color(.13,.45,.47,.55),1.5)
