extends "res://main.gd"

const Lens = preload("res://concept/surface.gd")
var card := Control.new()
var header := Control.new()
var opener: Button
var rows: Array[Control] = []
var lenses: Array[Control] = []
var rest := Vector2.ZERO
var grip := Vector2.ZERO
var moving := false
var opened := true
var transition: Tween
var orbit: Tween
var zoom: HSlider
var zoom_text: Label
var frost_text: Label
var bend_slider: HSlider
var backdrop_mat: ShaderMaterial
var info := VBoxContainer.new()
var footer: Label

func remember(_path: String):
	# Experiments in this scene never update the main viewer's history.
	pass

func restore():
	if FileAccess.file_exists(Vivian.PATH): open_vivian(false)
	else: demo()

func _ready():
	super()
	get_window().title = "ModelViewer   /   Liquid Glass 01"
	hud.hide()
	markers.hide()
	show_joints.button_pressed = false
	backdrop_mat = camera.get_child(0).material_override
	backdrop_mat.shader = preload("res://concept/backdrop.gdshader")
	var layer := Control.new()
	overlay.add_child(layer)
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(info)
	info.position = Vector2(30,23)
	UI.bold(label_for(info,"MODEL VIEWER     /     01",12,UI.MUTED))
	UI.bold(label_for(info,title.text,36))
	footer = label_for(layer,"ЛКМ   Орбіта       ПКМ   Зсув       Колесо   Масштаб       F   Центр       Tab   Панель",14)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opener = tool(layer,"Камера","pose",Vector2(138,42),toggle_panel)
	layer.add_child(card)
	card.size = Vector2(314,378)
	add_glass(card,0)
	card.add_child(header)
	header.size = Vector2(244,66)
	header.mouse_default_cursor_shape = Control.CURSOR_DRAG
	header.tooltip_text = "Перетягніть панель. Подвійне клацання поверне її на місце."
	header.gui_input.connect(drag_panel)
	var grip_icon := label_for(header,"⠿",24,UI.MUTED)
	grip_icon.position = Vector2(18,15)
	var heading := label_for(header,"Камера",21)
	UI.bold(heading)
	heading.position = Vector2(46,18)
	for child in header.get_children(): child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var close := tool(card,"−","",Vector2(38,34),toggle_panel)
	close.position = Vector2(258,16)
	close.tooltip_text = "Згорнути   Tab"
	var views := group(68)
	var front := tool(views,"Спереду","",Vector2(132,40),turn.bind(0.))
	var side := tool(views,"Збоку","",Vector2(132,40),turn.bind(PI*.5))
	side.position.x = 142
	var magnify := group(128)
	zoom_text = caption(magnify,"Масштаб")
	zoom = scale_control(magnify,0.6,2.8,1.,change_zoom)
	var glass := group(207)
	frost_text = caption(glass,"Заломлення скла")
	bend_slider = scale_control(glass,0.,2.,1.,change_bend)
	var frame := group(298)
	tool(frame,"По центру","focus",Vector2(274,48),reset_view,2)
	get_viewport().size_changed.connect(arrange)
	arrange()
	reset_view()
	card.hide()
	for row in rows:
		row.modulate.a = 0.
		row.position.x = 44.
	opened = false
	toggle_panel()

func add_glass(host: Control, kind: int):
	lenses.append(Lens.new(host,kind))

func group(y: float) -> Control:
	var row := Control.new()
	card.add_child(row)
	row.position = Vector2(20,y)
	row.size = Vector2(274,61)
	rows.append(row)
	return row

func caption(row: Control, text: String) -> Label:
	label_for(row,text,15)
	var value := label_for(row,"100%",14,UI.MUTED)
	value.size.x = 72
	value.position.x = 202
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return value

func scale_control(row: Control, low: float, high: float, start: float, callback: Callable) -> HSlider:
	var s := HSlider.new()
	row.add_child(s)
	s.position = Vector2(0,27)
	s.size = Vector2(274,32)
	s.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	s.min_value = low
	s.max_value = high
	s.step = .01
	s.value = start
	for key in ["slider","grabber_area","grabber_area_highlight"]:
		var track := UI.box(Color("202936") if key != "slider" else Color("737e8e60"),2)
		track.content_margin_top = 2
		track.content_margin_bottom = 2
		s.add_theme_stylebox_override(key,track)
	var blank := ImageTexture.create_from_image(Image.create(30,26,false,Image.FORMAT_RGBA8))
	for key in ["grabber","grabber_highlight","grabber_disabled"]: s.add_theme_icon_override(key,blank)
	s.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	var thumb := Control.new()
	s.add_child(thumb)
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.size = Vector2(30,23)
	add_glass(thumb,3)
	var lens = lenses.back()
	var sync := func(): thumb.position = Vector2(roundf(s.ratio*(s.size.x-30)),4)
	s.value_changed.connect(func(_v): sync.call())
	s.value_changed.connect(callback)
	s.drag_started.connect(func(): lens.down = true)
	s.drag_ended.connect(func(_changed): lens.down = false)
	sync.call()
	return s

func tool(parent: Control, text: String, symbol: String, extent: Vector2, callback: Callable, kind := 1) -> Button:
	var b := Button.new()
	parent.add_child(b)
	b.text = text
	if symbol: b.icon = UI.icon(symbol,Color.WHITE if kind==2 else UI.INK)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size = extent
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for key in ["normal","pressed","hover","hover_pressed","focus"]:
		var suffix: String = "" if key=="normal" else "_"+key
		b.add_theme_stylebox_override(key,UI.box(Color.TRANSPARENT,8,Color.TRANSPARENT,12))
		b.add_theme_color_override("font"+suffix+"_color",Color.WHITE if kind==2 else UI.INK)
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(callback)
	add_glass(b,kind)
	return b

func change_zoom(v: float):
	distance = 4.05/v
	zoom_text.text = "%d%%" % roundi(100*v)
	update_camera()

func change_bend(v: float):
	frost_text.text = "%d%%" % roundi(100*v)
	for lens in lenses: lens.material.set_shader_parameter("bend",v)

func turn(angle: float):
	if orbit: orbit.kill()
	orbit = create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	var dest := yaw+wrapf(angle-yaw,-PI,PI)
	orbit.tween_method(func(v): yaw = v; update_camera(),yaw,dest,.48)

func reset_view():
	if orbit: orbit.kill()
	target = Vector3.ZERO
	yaw = .25
	pitch = .1
	zoom.value = 1.
	change_zoom(1.)

func update_camera():
	if not backdrop_mat: return
	var viewport := get_viewport().get_visible_rect().size
	var basis_cam := Basis.from_euler(Vector3(-pitch,yaw,0))
	var shift := 275. if viewport.x > 890 else 0.
	var depth := distance * viewport.y/maxf(1,minf(viewport.y-92,viewport.x-shift))*.91
	var unit := depth*tan(deg_to_rad(camera.fov/2))/viewport.y
	camera.transform = Transform3D(basis_cam,target+basis_cam.z*depth+basis_cam.x*shift*unit)
	backdrop_mat.set_shader_parameter("orbit",yaw)

func arrange():
	var view := get_viewport().get_visible_rect().size
	opener.position = Vector2(view.x-168,24)
	footer.position = Vector2(30,view.y-40)
	footer.visible = view.x >= 720
	if transition: transition.kill()
	rest = Vector2(view.x-card.size.x-36,roundf((view.y-card.size.y)*.5))
	card.position = rest
	card.visible = opened
	for row in rows:
		row.position.x = 20
		row.modulate.a = 1.
	update_camera()

func toggle_panel():
	moving = false
	opened = not opened
	if transition: transition.kill()
	if not card.visible: card.position.x = get_viewport().get_visible_rect().size.x+30
	card.show()
	transition = create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	transition.tween_property(card,"position:x",rest.x if opened else get_viewport().get_visible_rect().size.x+30,.38 if opened else .29)
	for i in rows.size():
		var row := rows[i]
		var delay := i*.032 if opened else 0.
		transition.tween_property(row,"position:x",20. if opened else 44.,.25).set_delay(delay)
		transition.tween_property(row,"modulate:a",1. if opened else 0.,.22).set_delay(delay)
	if not opened: transition.chain().tween_callback(card.hide)

func drag_panel(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			moving = false
			arrange()
			return
		moving = event.pressed
		if moving:
			if transition: transition.kill()
			opened = true
			grip = event.position
			for row in rows:
				row.position.x = 20
				row.modulate.a = 1.
	if event is InputEventMouseMotion and moving:
		var limit := get_viewport().get_visible_rect().size-card.size-Vector2(10,10)
		rest = (event.global_position-grip).clamp(Vector2(10,10),limit)
		card.position = rest

func _notification(what):
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT: moving = false

func _input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		toggle_panel()
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent):
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F: reset_view()
		return
	if event is InputEventMouseMotion and event.button_mask and orbit: orbit.kill()
	super(event)
	if event is InputEventMouseButton:
		zoom.value = clampf(4.05/distance,.6,2.8)
		change_zoom(zoom.value)
