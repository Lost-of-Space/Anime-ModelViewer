extends HSlider

func _ready():
	custom_minimum_size.y = 32
	mouse_default_cursor_shape = CURSOR_HSIZE
	tooltip_text = "Подвійне клацання — скинути кут"
	for key in ["slider","grabber_area","grabber_area_highlight","focus"]:
		add_theme_stylebox_override(key,StyleBoxEmpty.new())
	var blank := ImageTexture.create_from_image(Image.create(14,22,false,Image.FORMAT_RGBA8))
	for key in ["grabber","grabber_highlight","grabber_disabled"]:
		add_theme_icon_override(key,blank)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func _gui_input(event: InputEvent):
	if editable and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
		value = 0
		accept_event()

func _draw():
	var y := roundf(size.y*.5)
	var span := size.x-14
	var center := roundf(size.x*.5)
	var x := roundf(7+ratio*span)
	var ink := Color("212429") if editable else Color("bfc3c9")
	var hot := editable and (has_focus() or Rect2(Vector2.ZERO,size).has_point(get_local_mouse_position()))
	for i in 37:
		var height := 13 if i%9 == 0 else (8 if i%3 == 0 else 4)
		var left := roundf(7+span*i/36.)
		var color := ink if left >= minf(center,x) and left <= maxf(center,x) else Color("b2b7be")
		draw_rect(Rect2(left,y-floorf(height*.5),1,height),color)
	if hot: draw_circle(Vector2(x,y),13,Color("11172212"),true,-1,true)
	draw_rect(Rect2(x-2,y-10,4,20),ink)
	draw_rect(Rect2(x-1,y-1,2,2),Color.WHITE)
