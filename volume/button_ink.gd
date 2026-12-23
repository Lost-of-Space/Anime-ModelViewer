extends SubViewport

# Each row is a cached, supersampled mask. The 3D button supplies the color.
const ROW := Vector2(448,56)
const SAMPLES := 3
var buttons: Array[Button] = []
var canvas := Control.new()

func _ready():
	transparent_bg = true
	disable_3d = true
	gui_disable_input = true
	render_target_update_mode = UPDATE_DISABLED
	add_child(canvas)
	canvas.draw.connect(paint)

func register(button: Button, material: ShaderMaterial):
	button.self_modulate.a = 0.
	var row := buttons.size()
	buttons.append(button)
	material.set_shader_parameter("ink_map",get_texture())
	material.set_shader_parameter("ink_origin",Vector3(ROW.x*.5,(row+.5)*ROW.y,SAMPLES))
	button.resized.connect(refresh)

func refresh():
	size = Vector2i(ROW.x,ROW.y*buttons.size())*SAMPLES
	canvas.size = size
	canvas.queue_redraw()
	render_target_update_mode = UPDATE_ONCE

func paint():
	for i in buttons.size():
		var b := buttons[i]
		var center := Vector2(ROW.x*.5,ROW.y*(i+.5))*SAMPLES
		var left := center.x-(b.size.x*.5-18.)*SAMPLES
		if b.icon:
			var extent := b.icon.get_size()*SAMPLES
			var x := center.x-extent.x*.5 if b.text.is_empty() else left
			canvas.draw_texture_rect(b.icon,Rect2(Vector2(x,center.y-extent.y*.5),extent),false)
			left += extent.x+b.get_theme_constant("h_separation")*SAMPLES
		if b.text.is_empty(): continue
		var font := b.get_theme_font("font")
		var fs := b.get_theme_font_size("font_size")*SAMPLES
		var width := font.get_string_size(b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x
		var x := left if b.alignment==HORIZONTAL_ALIGNMENT_LEFT else center.x-width*.5
		var baseline := center.y+(font.get_ascent(fs)-font.get_descent(fs))*.5
		canvas.draw_string(font,Vector2(x,baseline).round(),b.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs)
