extends BaseButton

# One of several, with arrows on both sides. Pressing anywhere else goes forward.
signal stepped(direction: int)
const Plate = preload("res://controls/plate.gd")
const Fit = preload("res://controls/button.gd")
const UI = preload("res://style.gd")
const ARROW := 34.
var caption := ""
var text := "":
	set(value):
		if text==value: return
		before = text
		text = value
		if not is_inside_tree() or before.is_empty(): turn = 1.
		else:
			if motion: motion.kill()
			motion = create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
			motion.tween_property(self,"turn",1.,.26).from(0.)
		queue_redraw()
var before := ""
var pointer := 0.
var drawn := 1.
var way := 1
var turn := 1.:
	set(value):
		turn = value
		queue_redraw()
var motion: Tween
var plate: Plate

func _init(caption_text: String):
	caption = caption_text
	custom_minimum_size.y = 40
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	plate = Plate.new(self)
	plate.ghost = true
	plate.value("shadow",.6)
	for change in [mouse_entered,mouse_exited,focus_entered,focus_exited,button_down,button_up]: change.connect(queue_redraw)
	button_down.connect(func(): plate.down = true)
	button_up.connect(func(): plate.down = false)
	pressed.connect(func(): step(-1 if arrow()<0 else 1))

func arrow() -> int:
	if not is_hovered(): return 0
	var x := pointer
	return -1 if x>value_left()-ARROW and x<value_left() else (1 if x>size.x-ARROW else 0)

func value_left() -> float:
	return roundf(size.x*.40)+ARROW*.5 if not caption.is_empty() else ARROW

func step(direction: int):
	way = direction
	stepped.emit(direction)

func _gui_input(event: InputEvent):
	if event is InputEventMouse:
		pointer = event.position.x
		queue_redraw()
	if event is InputEventKey and event.pressed and event.keycode in [KEY_LEFT,KEY_RIGHT]:
		step(-1 if event.keycode==KEY_LEFT else 1)
		accept_event()

func _process(_dt: float):
	plate.hot = is_hovered()
	if absf(plate.veil-drawn)>.01:
		drawn = plate.veil
		queue_redraw()

func _draw():
	var font := get_theme_default_font()
	var y := roundf(size.y*.5)
	var left := value_left()
	var right := size.x-ARROW
	if not caption.is_empty():
		var fs := Fit.fit(font,caption,14,left-ARROW-18.)
		draw_string(font,Vector2(2.+12.*plate.veil,baseline(font,y,fs)),caption,HORIZONTAL_ALIGNMENT_LEFT,left-ARROW-14.,fs,UI.MUTED)
	var hot := arrow()
	for side in [-1,1]:
		var at := Vector2(left-ARROW*.5+3. if side<0 else right+ARROW*.5-5.,y)
		var tint := Color(UI.INK,1. if hot==side else .55)
		var push := 1.5 if hot==side else 0.
		draw_polyline(PackedVector2Array([at+Vector2(-side*2.5+side*push,-5.),at+Vector2(side*2.5+side*push,0.),at+Vector2(-side*2.5+side*push,5.)]),tint,1.8,true)
	var room_left := right-left-6.
	for pass_ in [0,1]:
		var line: String = before if pass_==0 else text
		var seen := 1.-turn if pass_==0 else turn
		if line.is_empty() or seen<=.01: continue
		var fs := Fit.fit(font,line,15,room_left)
		var wide := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		var shift := way*14.*((1.-turn) if pass_==1 else -turn)
		draw_string(font,Vector2((left+right-wide)*.5+shift,baseline(font,y,fs)),line,HORIZONTAL_ALIGNMENT_LEFT,-1,fs,Color(UI.INK,seen))
	if has_focus() and not is_hovered() and Input.get_mouse_button_mask()==0:
		var line := UI.box(Color.TRANSPARENT,23,Color(.13,.45,.47,.55))
		draw_style_box(line,Rect2(Vector2.ZERO,size).grow(2.))

func baseline(font: Font, y: float, fs: int) -> float:
	return roundf(y+(font.get_ascent(fs)-font.get_descent(fs))*.5)
