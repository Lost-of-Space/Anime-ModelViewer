extends RefCounted

const Surface = preload("res://clear/surface.gd")
const UI = preload("res://style.gd")
var pivot := Node2D.new()
var left := Control.new()
var home := Control.new()
var content := Control.new()
var preferences := ScrollContainer.new()
var expressions := ScrollContainer.new()
var face_controls := VBoxContainer.new()
var face_note: Label
var expressions_list := {}
var settings := VBoxContainer.new()
var style_controls := VBoxContainer.new()
var original_style: BaseButton
var iris_style: BaseButton
var scale_text: Label
var less: BaseButton
var more: BaseButton
var auto_size: BaseButton
var hover_mode: BaseButton
var click_mode: BaseButton
var hide_toggle: BaseButton
var entrance: Tween
var heading := Label.new()
var surfaces: Array[Control] = []
const Edge = preload("res://volume/edge.gd")
var launch := Edge.new(1.)
var camera_edge := Edge.new(-1.)
var back: Button
var brand := Label.new()
var demo_toggle: BaseButton
var full_toggle: BaseButton
var room_toggle: BaseButton
var visible_goal := false
var home_position := Vector2.ZERO
var speed := 0.

func glass(host: Control, kind: int):
	var face := Surface.new(host,kind)
	face.self_modulate.a = 0.
	surfaces.append(face)

func action(parent: Control, text: String, icon: String, pos: Vector2, size: Vector2, handler: Callable, dark := false) -> Button:
	var b := Button.new()
	parent.add_child(b)
	b.position = pos
	b.size = size
	b.text = text
	var tint := Color.WHITE if dark else UI.INK
	if not icon.is_empty(): b.icon = UI.icon(icon,tint)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for key in ["normal","hover","pressed","focus","hover_pressed"]:
		var suffix: String = "" if key == "normal" else "_"+key
		b.add_theme_color_override("font"+suffix+"_color",tint)
		b.add_theme_stylebox_override(key,UI.box(Color.TRANSPARENT,12,Color.TRANSPARENT,14))
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(handler)
	glass(b,2 if dark else 1)
	return b

func setup(layer: Control, app):
	layer.add_child(pivot)
	pivot.add_child(left)
	left.size = Vector2(294,436)
	glass(left,0)
	layer.add_child(launch)
	layer.add_child(camera_edge)
	launch.pressed.connect(app.edge_click.bind(launch))
	camera_edge.pressed.connect(app.edge_click.bind(camera_edge))
	left.add_child(brand)
	brand.position = Vector2(26,22)
	brand.text = "M O D E L   /   V I E W E R"
	brand.add_theme_color_override("font_color",UI.MUTED)
	brand.add_theme_font_size_override("font_size",12)
	UI.bold(brand)
	left.add_child(heading)
	heading.position = Vector2(24,44)
	heading.add_theme_font_size_override("font_size",24)
	UI.bold(heading)
	back = action(left,"","back",Vector2(232,16),Vector2(44,38),app.route.bind(-1))
	back.tooltip_text = "Назад   Esc"
	for group in [home,content,preferences,expressions]:
		left.add_child(group)
		group.position = Vector2(18,64)
		group.size = Vector2(258,322)
	var labels := ["Персонажі","Імпорт моделі","Останні","Студія поз","Міміка й рух","Налаштування"]
	var icons := ["cube","folder","clock","pose","face","settings"]
	var routes := [1,-1,2,0,4,3]
	for i in labels.size():
		var handler: Callable = app.choose.bind(0) if i==1 else app.route.bind(routes[i])
		var b := action(home,labels[i],icons[i],Vector2.ZERO,Vector2(258,47),handler,i==0)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("h_separation",16)
	expressions.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	face_note = app.label_for(expressions,"Для цієї моделі немає профілю міміки. Обери Vivian у розділі «Персонажі».",15)
	face_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	expressions.add_child(face_controls)
	face_controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	face_controls.add_theme_constant_override("separation",10)
	var idle = app.button(face_controls,"Рух у спокої",func(): pass)
	idle.toggle_mode = true
	idle.switch = true
	idle.set_pressed_no_signal(app.idle_enabled)
	idle.toggled.connect(app.toggle_idle)
	app.label_for(face_controls,"Вираз обличчя",15)
	var grid := GridContainer.new()
	grid.columns = 2
	face_controls.add_child(grid)
	for key in app.Liveliness.PRESETS:
		var b = app.button(grid,key,app.express.bind(key))
		b.toggle_mode = true
		b.centered = true
		expressions_list[key] = b
	app.button(face_controls,"Підморгнути",app.wink,"face")
	app.button(face_controls,"Обличчя крупним планом",app.portrait,"focus")
	app.button(face_controls,"Повернути ракурс",app.reset_view,"reset")

func layout(view: Vector2):
	left.size = Vector2(clampf(roundf(360.+(view.x-1200.)*.08),326.,420.),view.y-20.)
	back.position = Vector2(left.size.x-68,30)
	var span := left.size.x-48.
	for group in [home,content,preferences,expressions]:
		group.position = Vector2(24,96)
		group.size = Vector2(span,left.size.y-156.)
	var height := minf(47.,floorf((home.size.y-25.)/6.))
	var step := minf(68.,(home.size.y-height)/5.)
	for i in home.get_child_count():
		var b := home.get_child(i) as Button
		b.size = Vector2(span,height)
		b.position.y = home.size.y-height if i==5 else i*step

func reveal():
	if entrance: entrance.kill()
	entrance = home.create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	for i in home.get_child_count():
		var b := home.get_child(i) as Button
		entrance.tween_property(b,"position:x",0.,.24).from(-14.).set_delay(.014*i)
		entrance.tween_property(b,"modulate:a",1.,.18).from(.12).set_delay(.014*i)

func update_controls(app):
	var percent := roundi(app.ui_scale*100.)
	scale_text.text = "Масштаб інтерфейсу   %d%%" % percent
	less.disabled = percent<=80
	more.disabled = app.ui_scale>=app.scale_limit()-.001
	auto_size.set_pressed_no_signal(app.scale_choice==0)
	hover_mode.set_pressed_no_signal(app.open_on_hover)
	click_mode.set_pressed_no_signal(not app.open_on_hover)
	hide_toggle.visible = app.open_on_hover

func show_style(on: bool):
	iris_style.set_pressed_no_signal(on)
	original_style.set_pressed_no_signal(not on)

func setup_settings(app):
	preferences.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preferences.add_child(settings)
	settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings.add_theme_constant_override("separation",7)
	settings.add_child(style_controls)
	app.label_for(style_controls,"Стиль моделі   ·   G",15)
	var styles := HBoxContainer.new()
	style_controls.add_child(styles)
	original_style = app.button(styles,"Оригінал",app.set_style.bind(false))
	iris_style = app.button(styles,"Ірис",app.set_style.bind(true))
	for b in [original_style,iris_style]:
		b.centered = true
		b.toggle_mode = true
	show_style(app.iris_style)
	room_toggle = preload("res://studio_button.gd").new()
	room_toggle.text = "Кімната   ·   B"
	room_toggle.toggle_mode = true
	room_toggle.switch = true
	room_toggle.button_pressed = app.room_enabled
	room_toggle.toggled.connect(app.set_room)
	settings.add_child(room_toggle)
	app.label_for(settings,"Відкривати панелі",15)
	var modes := HBoxContainer.new()
	settings.add_child(modes)
	hover_mode = app.button(modes,"Наведення",app.set_hover_mode.bind(true))
	click_mode = app.button(modes,"Клік",app.set_hover_mode.bind(false))
	scale_text = app.label_for(settings,"",15)
	var scales := HBoxContainer.new()
	settings.add_child(scales)
	less = app.button(scales,"−",app.step_scale.bind(-1))
	auto_size = app.button(scales,"Авто",app.set_scale_choice.bind(0))
	more = app.button(scales,"+",app.step_scale.bind(1))
	for b in [less,more,auto_size,hover_mode,click_mode]: b.centered = true
	for b in [auto_size,hover_mode,click_mode]: b.toggle_mode = true
	var degrees: Label = app.label_for(settings,"Нахил панелей   13°",15)
	var angle = preload("res://angle_slider.gd").new()
	angle.max_value = 30
	angle.value = 13
	settings.add_child(angle)
	angle.value_changed.connect(func(v):
		app.inset = deg_to_rad(v)
		app.angled = false
		app.showcase = false
		degrees.text = "Нахил панелей   %d°" % v)
	for caption in ["На весь екран","Ховати меню автоматично","Реакція на курсор","Кільце під моделлю","Демонстрація 3D"]:
		var b = preload("res://studio_button.gd").new()
		b.text = caption
		b.toggle_mode = true
		b.switch = true
		settings.add_child(b)
		match caption:
			"На весь екран":
				full_toggle = b
				b.toggled.connect(func(on):
					app.get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED)
			"Ховати меню автоматично":
				hide_toggle = b
				b.button_pressed = app.auto_hide
				b.toggled.connect(func(on):
					app.auto_hide = on
					app.save_interface())
			"Реакція на курсор":
				b.button_pressed = app.responsive
				b.toggled.connect(func(on): app.responsive = on)
			"Кільце під моделлю":
				b.button_pressed = app.stage.visible
				b.toggled.connect(func(on): app.stage.visible = on)
			_:
				demo_toggle = b
				b.toggled.connect(func(on):
					app.showcase = on
					app.angled = false
					app.phase = 0.)

