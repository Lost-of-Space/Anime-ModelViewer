extends Control

# A question on a sheet of glass over the page, in place of a system window.
signal confirmed
const Plate = preload("res://controls/plate.gd")
const Button3 = preload("res://controls/button.gd")
const UI = preload("res://style.gd")
var title := ""
var dialog_text := ""
var ok_button_text := ""
var cancel_button_text := ""
var plate: Plate
var heading := Label.new()
var words := Label.new()
var yes := Button3.new()
var no := Button3.new()

func _init():
	hide()
	plate = Plate.new(self,false,15.,24.)
	plate.paint(Color(.95,.965,.98,.80),true)
	for label in [heading,words]:
		add_child(label)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = MOUSE_FILTER_IGNORE
		label.add_theme_color_override("font_color",UI.INK)
	heading.add_theme_font_size_override("font_size",18)
	UI.bold(heading)
	for b in [no,yes]:
		add_child(b)
		b.centered = true
	yes.primary = true
	yes.icon = UI.icon("trash",Color.WHITE)
	no.pressed.connect(hide)
	yes.pressed.connect(func():
		hide()
		confirmed.emit())

func popup_centered():
	heading.text = title
	words.text = dialog_text
	yes.text = ok_button_text
	no.text = cancel_button_text
	var room_left: Vector2 = get_parent().size
	size.x = room_left.x-48.
	heading.position = Vector2(20,18)
	heading.size = Vector2(size.x-40.,26)
	words.position = Vector2(20,52)
	words.size = Vector2(size.x-40.,0.)
	var tall := words.get_minimum_size().y
	size.y = 52.+maxf(tall,40.)+76.
	words.size.y = tall
	var half := (size.x-50.)*.5
	no.position = Vector2(20,size.y-58.)
	no.size = Vector2(half,40)
	yes.position = Vector2(size.x-20.-half,size.y-58.)
	yes.size = Vector2(half,40)
	position = Vector2(24.,roundf((room_left.y-size.y)*.5))
	move_to_front()
	show()
	no.grab_focus()
	create_tween().tween_property(self,"modulate:a",1.,.16).from(0.)

func _input(event: InputEvent):
	if visible and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		hide()
		get_viewport().set_input_as_handled()
