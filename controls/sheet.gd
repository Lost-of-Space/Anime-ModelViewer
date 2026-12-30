extends Control

# A question in the middle of the window, in place of a system one. Everything behind it is
# dimmed and waits for the answer.
signal confirmed
const Plate = preload("res://controls/plate.gd")
const Button3 = preload("res://controls/button.gd")
const UI = preload("res://style.gd")
const WIDE := 420.
var title := ""
var dialog_text := ""
var ok_button_text := ""
var cancel_button_text := ""
var box := Control.new()
var plate: Plate
var heading := Label.new()
var words := Label.new()
var yes := Button3.new()
var no := Button3.new()

func _init():
	hide()
	mouse_filter = MOUSE_FILTER_STOP
	# The glass shows the dimmed picture with the menus, not the bare scene.
	var capture := BackBufferCopy.new()
	capture.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(capture)
	add_child(box)
	box.mouse_filter = MOUSE_FILTER_STOP
	plate = Plate.new(box,false,15.,24.)
	plate.paint(Color(.95,.965,.98,.90),true)
	for label in [heading,words]:
		box.add_child(label)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_color",UI.INK)
	heading.add_theme_font_size_override("font_size",18)
	for b in [no,yes]:
		box.add_child(b)
		b.centered = true
	yes.primary = true
	yes.icon = UI.icon("trash",Color.WHITE)
	no.pressed.connect(hide)
	yes.pressed.connect(func():
		hide()
		confirmed.emit())
	resized.connect(arrange)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color(.12,.15,.2,.34))

func arrange():
	var wide := minf(WIDE,size.x-32.)
	heading.position = Vector2(22,20)
	heading.size = Vector2(wide-44.,26)
	words.position = Vector2(22,54)
	words.size = Vector2(wide-44.,0.)
	var tall := words.get_minimum_size().y
	words.size.y = tall
	box.size = Vector2(wide,54.+maxf(tall,40.)+78.)
	var half := (wide-54.)*.5
	no.position = Vector2(22,box.size.y-60.)
	no.size = Vector2(half,40)
	yes.position = Vector2(wide-22.-half,box.size.y-60.)
	yes.size = Vector2(half,40)
	box.position = ((size-box.size)*.5).round()

func popup_centered():
	UI.bold(heading)
	heading.text = title
	words.text = dialog_text
	yes.text = ok_button_text
	no.text = cancel_button_text
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	arrange()
	move_to_front()
	show()
	no.grab_focus()
	create_tween().tween_property(self,"modulate:a",1.,.16).from(0.)

func _gui_input(event: InputEvent):
	# A click beside the question is a no.
	if event is InputEventMouseButton:
		if event.pressed and event.button_index==MOUSE_BUTTON_LEFT: hide()
		accept_event()

# While it is open the keys belong to the question alone.
func _input(event: InputEvent):
	if not visible or not event is InputEventKey: return
	if event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]: return
	if event.pressed:
		if event.keycode==KEY_ESCAPE: hide()
		elif event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_TAB]: (yes if no.has_focus() else no).grab_focus()
	get_viewport().set_input_as_handled()
