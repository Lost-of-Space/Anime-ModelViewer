extends "res://concept/demo.gd"

var lamp := 0.
var wheel := Control.new()
var wheel_drag := false

func add_glass(host: Control, kind: int):
	var lens := Lens.new(host,kind)
	lens.mat.shader = preload("res://prism/optics.gdshader")
	var padding := 56 if kind == 0 else 24
	lens.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,-padding)
	lens.mat.set_shader_parameter("extent",lens.size)
	lens.mat.set_shader_parameter("pad",float(padding))
	if host is Button and host.text == "Збоку": kind = 4
	if host is Button and host.text == "Спереду": kind = 2
	if host is Button and host.text == "По центру": kind = 1
	lens.mat.set_shader_parameter("kind",kind)
	lenses.append(lens)

func _ready():
	super()
	get_window().title = "ModelViewer   /   Liquid Glass 02"
	info.get_child(0).text = "MODEL VIEWER     /     02"
	backdrop_mat.shader = preload("res://prism/studio.gdshader")
	card.size = Vector2(342,436)
	header.size.x = 269
	card.get_child(2).position.x = 282
	for row in rows:
		row.position.x = 20
	rows[0].position.y = 72
	var front := rows[0].get_child(0) as Button
	var side := rows[0].get_child(1) as Button
	front.add_theme_color_override("font_color",Color.WHITE)
	front.add_theme_color_override("font_hover_color",Color.WHITE)
	front.add_theme_color_override("font_pressed_color",Color.WHITE)
	front.add_theme_color_override("font_focus_color",Color.WHITE)
	front.size = Vector2(166,40)
	side.size = front.size
	side.position = Vector2(0,55)
	rows[0].size = Vector2(302,102)
	rows[0].add_child(wheel)
	wheel.size = Vector2(96,96)
	wheel.position = Vector2(193,0)
	wheel.mouse_default_cursor_shape = Control.CURSOR_DRAG
	wheel.tooltip_text = "Поверніть кільце, щоб змінити напрямок світла"
	add_glass(wheel,5)
	wheel.gui_input.connect(adjust_light)
	wheel.draw.connect(draw_light)
	rows[1].position.y = 188
	rows[2].position.y = 265
	rows[3].position.y = 354
	rows[3].get_child(0).size.x = 302
	var reset := rows[3].get_child(0) as Button
	reset.icon = UI.icon("focus",UI.INK)
	for key in ["font_color","font_pressed_color","font_hover_color","font_focus_color"]:
		reset.add_theme_color_override(key,UI.INK)
	for i in [1,2]:
		var slider := rows[i].get_child(2) as HSlider
		slider.position.x = 14
		rows[i].get_child(0).position.x = 12
		rows[i].get_child(1).position.x += 16
		rows[i].get_child(1).add_theme_color_override("font_color",Color("232936"))
	arrange()
	card.hide()
	opened = false
	toggle_panel()

func arrange():
	super()
	if card.size.y > 400 and get_viewport().get_visible_rect().size.y < 540:
		footer.hide()

func draw_light():
	var center := wheel.size*.5
	var position_on_ring := Vector2.UP.rotated(lamp)*34.
	wheel.draw_circle(center+position_on_ring,4,Color("293241"),true,-1,true)
	wheel.draw_circle(center,7,Color("293241"),false,1.8,true)
	for i in 8:
		var axis := Vector2.UP.rotated(TAU*i/8.+lamp)
		wheel.draw_line(center+axis*10,center+axis*14,Color("293241"),1.7,true)

func adjust_light(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		wheel_drag = event.pressed
	if wheel_drag and (event is InputEventMouseMotion or event is InputEventMouseButton):
		var dir: Vector2 = event.position-wheel.size*.5
		if dir.length() < 4.: return
		lamp = dir.angle()+PI*.5
		for surface in lenses: surface.mat.set_shader_parameter("lamp",lamp)
		wheel.queue_redraw()

