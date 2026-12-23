extends Control

signal turned(angle: float)
var angle := 0.0:
	set(value):
		angle = value
		queue_redraw()
var dragging := false

func _ready():
	tooltip_text = "Тягніть кільце, щоб обертати камеру. Подвійне клацання — вид спереду."
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed and not event.double_click
		if event.double_click: turned.emit(0.)
		queue_redraw()
	if dragging and (event is InputEventMouseMotion or event is InputEventMouseButton):
		var v: Vector2 = event.position-size*.5
		if v.length() > 6: turned.emit(v.angle()+PI*.5)

func _draw():
	var center := size*.5
	var r := 20. if dragging or get_rect().has_point(get_parent().get_local_mouse_position()) else 18.
	draw_circle(center,r,Color("c9cbd0"),false,1,true)
	for i in 12:
		var axis := Vector2.UP.rotated(i*TAU/12)
		draw_line(center+axis*(r-3),center+axis*r,Color("9499a1"),1,true)
	var d := Vector2.UP.rotated(angle)
	draw_colored_polygon(PackedVector2Array([center+d*11,center+d.rotated(2.3)*6,center+d.rotated(-2.3)*6]),Color("25282e"))
	draw_circle(center+d*r,2.5,Color("202329"),true,-1,true)
