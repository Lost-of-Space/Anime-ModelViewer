extends Button

const UI = preload("res://style.gd")
var art := TextureRect.new()
var glass := ShaderMaterial.new()
var heat := 0.
var push := 0.
var pointer := Vector2(.5,.5)
var actions := VBoxContainer.new()
var tag: Label
var subtitle := ""
var turned := Vector2.ONE

func setup(id: String, caption: String, active: bool, open: Callable, remove: Callable):
	custom_minimum_size.y = 132
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	flat = true
	for state in ["normal","pressed","hover","focus","disabled"]:
		add_theme_stylebox_override(state,StyleBoxEmpty.new())
	pressed.connect(open)
	add_child(art)
	art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	art.mouse_filter = MOUSE_FILTER_IGNORE
	glass.shader = preload("res://catalog/portrait.gdshader")
	art.material = glass
	if id=="25":
		glass.set_shader_parameter("focus",Vector2(.623,.34))
	elif id=="47":
		glass.set_shader_parameter("focus",Vector2(.652,.29))
	elif id=="76":
		glass.set_shader_parameter("focus",Vector2(.754,.251))
		glass.set_shader_parameter("span",.34)
	elif id in ["builtin","38"]:
		glass.set_shader_parameter("focus",Vector2(.617,.29))
	resized.connect(layout)
	subtitle = "ВБУДОВАНА" if id=="builtin" else "ZENLESS ZONE ZERO"
	tag = text_line("",11,13)
	mark(active)
	var title := text_line(caption,20,33)
	UI.bold(title)
	title.size = Vector2(158,55)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.max_lines_visible = 2
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(actions)
	actions.position = Vector2(15,91)
	actions.mouse_filter = MOUSE_FILTER_IGNORE
	if remove.is_valid():
		var trash := Button.new()
		trash.icon = UI.icon("trash",Color.WHITE,16)
		trash.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		trash.tooltip_text = "Видалити набір"
		trash.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		for state in ["normal","hover","pressed","focus"]:
			trash.add_theme_stylebox_override(state,UI.box(Color("111524a0") if state=="normal" else Color("a52e44ec"),15,Color("ffffff60")))
		add_child(trash)
		trash.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
		trash.position = Vector2(size.x-40,10)
		trash.size = Vector2(30,30)
		trash.pressed.connect(remove)
	layout()

# Over the edge of the list, see controls/scroll.gd.
func roll_to(turn: Vector2):
	turned = turn
	scale = turn

func mark(active: bool):
	tag.text = "●  У СЦЕНІ" if active else subtitle
	tag.add_theme_color_override("font_color",Color("97f7eb") if active else Color("d6e1ee"))
	glass.set_shader_parameter("selected",float(active))

func text_line(caption: String, font_size: int, y: int) -> Label:
	var label := Label.new()
	add_child(label)
	label.text = caption
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.position = Vector2(16,y)
	label.size.x = 154
	label.add_theme_color_override("font_color",Color.WHITE)
	label.add_theme_color_override("font_shadow_color",Color("0b142488"))
	label.add_theme_constant_override("shadow_offset_y",1)
	label.add_theme_font_size_override("font_size",font_size)
	return label

func layout():
	glass.set_shader_parameter("extent",size)
	actions.size.x = minf(172.,size.x*.56)

func picture(image: Texture2D):
	art.texture = image
	glass.set_shader_parameter("has_art",true)

func _process(dt):
	if not is_visible_in_tree(): return
	var target := (get_local_mouse_position()/size).clamp(Vector2.ZERO,Vector2.ONE)
	pointer = pointer.lerp(target,1.-exp(-dt*17.))
	heat = lerpf(heat,float(is_hovered() or (has_focus() and get_viewport().gui_get_hovered_control()==null)),1.-exp(-dt*15.))
	push = lerpf(push,float(get_draw_mode()==DRAW_PRESSED),1.-exp(-dt*31.))
	scale = turned*(1.-.022*push)
	glass.set_shader_parameter("heat",heat)
	glass.set_shader_parameter("push",push)
	glass.set_shader_parameter("pointer",pointer)
