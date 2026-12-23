extends "res://clear/demo.gd"

const Geometry = preload("res://volume/geometry.gd")
const Optics = preload("res://volume/optics.gdshader")
const OPEN_RATE := 29.
const CLOSE_RATE := 24.
var ink := preload("res://volume/button_ink.gd").new()
# Untyped on purpose: Glass 05 puts another body behind the same names.
var touch = preload("res://volume/interaction.gd").new()
var balance = preload("res://volume/balance.gd").new()
var dynamics := preload("res://volume/secondary.gd").new()
var presence := preload("res://volume/presence.gd").new()
var drift := Vector3.ZERO
var room := preload("res://volume/room.gd").new()
var room_enabled := true
const Liveliness = preload("res://volume/liveliness.gd")
var life: Liveliness
var idle_enabled := true
var lighting := preload("res://volume/lighting.gd").new()
var iris_style := true
var bodies := []
var tilt := 0.
var tilt_speed := 0.
var angled := false
var lean := 0.
var lean_speed := 0.
var manual := Vector2.ZERO
var rotating := false
var showcase := false
var phase := 0.
var projection := Node2D.new()
var frame := Basis.IDENTITY
var blur_slider: HSlider
var blur_label: Label
var blur := .2

const Navigation = preload("res://volume/navigation.gd")
var menu := Navigation.new()
var menu_bodies := []
var left_frame := Basis.IDENTITY
var left_tilt := Vector2.ZERO
var left_rate := Vector2.ZERO
var responsive := true
var inset := deg_to_rad(13.)
var auto_hide := true
var open_on_hover := true
var scale_choice := 0
var ui_scale := 1.
var settings_path := "user://glass04.cfg"
var resizing := false
var compact := false
var occupied := 0.
var camera_shift := 0.
var framing_speed := Vector2.ZERO
var active_view := -1
var last_model: Node3D
var pane_tween: Tween

func restore():
	restore_history()

func remember(path: String):
	record_model(path)

func save_interface():
	var config := ConfigFile.new()
	config.set_value("interface","hover",open_on_hover)
	config.set_value("interface","hide",auto_hide)
	config.set_value("interface","scale",scale_choice)
	config.set_value("character","idle",idle_enabled)
	config.set_value("character","iris",iris_style)
	config.set_value("scene","room",room_enabled)
	if config.save(settings_path)!=OK: status.text = "Не вдалося зберегти налаштування."

func set_hover_mode(enabled: bool):
	open_on_hover = enabled
	menu.launch.automatic = enabled and menu.visible_goal
	menu.camera_edge.automatic = enabled and opened
	menu.update_controls(self)
	save_interface()

func scale_limit() -> float:
	var pixels := get_window().size
	return minf(2.5,minf(pixels.x/620.,pixels.y/460.))

func step_scale(direction: int):
	var current := ui_scale*10.
	var next := floori(current+.001)+1 if direction>0 else ceili(current-.001)-1
	set_scale_choice(clampi(next*10,80,250))

func set_scale_choice(percent: int):
	scale_choice = percent
	save_interface()
	resize_interface()

func resize_interface():
	if resizing: return
	resizing = true
	var window := get_window()
	var pixels := Vector2(window.size)
	var automatic := clampf(snappedf(minf(pixels.x/1440.,pixels.y/900.),.1),1.,2.5)
	ui_scale = minf(scale_limit(),automatic if scale_choice==0 else scale_choice*.01)
	# Keep the framebuffer at native resolution. Only the layout uses logical units.
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	window.content_scale_size = Vector2i((pixels/ui_scale).round())
	arrange()
	position_menu()
	menu.update_controls(self)
	resizing = false

func build_navigation():
	var config := ConfigFile.new()
	if config.load(settings_path)==OK:
		idle_enabled = config.get_value("character","idle",true)
		iris_style = config.get_value("character","iris",true)
		room_enabled = config.get_value("scene","room",true)
		open_on_hover = config.get_value("interface","hover",true)
		auto_hide = config.get_value("interface","hide",true)
		scale_choice = int(config.get_value("interface","scale",0))
		if scale_choice<80 or scale_choice>250: scale_choice = 0
	var layer := projection.get_parent()
	menu.setup(layer,self)
	opened = false
	card.hide()
	library.get_child(0).hide()
	menu.left.theme = hud.theme
	# Move the existing viewer's tools here so both entry points use the same rig.
	scroll.reparent(menu.content,false)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 0
	status.reparent(menu.left,false)
	status.position = Vector2(18,395)
	status.size = Vector2(258,24)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.setup_settings(self)
	make_meshes(menu.surfaces,menu_bodies)
	route(-1)
	get_viewport().size_changed.connect(resize_interface)
	resize_interface()

func position_menu():
	var size := get_viewport().get_visible_rect().size
	compact = size.x < 1100
	menu.layout(size)
	menu.home_position = Vector2(10,10)
	menu.left.position = menu.home_position
	status.position = Vector2(24,menu.left.size.y-45)
	status.size = Vector2(menu.left.size.x-48,24)
	for i in menu.surfaces.size():
		var face = menu.surfaces[i]
		var extent: Vector2 = face.track.size
		if i==0:
			menu_bodies[0].mesh.size = extent+Vector2(300,300)
			menu_bodies[1].mesh = Geometry.build(extent+Vector2(menu.launch.EXTRA,0),32.,21.,false)
		elif menu.home.is_ancestor_of(face.track):
			menu_bodies[i+1].mesh = Geometry.build(extent,extent.y*.5,11.,false)
	info.position = Vector2(58,22)
	footer.position = Vector2(58,size.y-40)
	if compact and opened and menu.visible_goal:
		if active_view!=-1: toggle_panel()
		else: toggle_menu()
	menu.left.visible = menu.visible_goal
	if not menu.visible_goal: menu.left.position.x = -menu.left.size.x
	update_camera()

func edge_click(edge):
	if edge == menu.launch: toggle_menu()
	else: toggle_panel()

func hover_edges(point: Vector2):
	if not open_on_hover or Input.get_mouse_button_mask() or moving or rotating or dragging>=0: return
	for edge in [menu.launch,menu.camera_edge]:
		var is_left: bool = edge == menu.launch
		if (menu.visible_goal if is_left else opened): continue
		var width := get_viewport().get_visible_rect().size.x
		if (point.x if is_left else width-point.x)>edge.EXTRA: continue
		if not edge.get_global_rect().has_point(point): continue
		if not is_left:
			var size := get_viewport().get_visible_rect().size
			rest = Vector2(size.x-card.size.x-36,roundf((size.y-card.size.y)*.5))
		edge_click(edge)
		edge.automatic = true

func check_exit(edge, surface: Control):
	if not edge.automatic or not auto_hide or (edge==menu.launch and active_view==0): return
	if Input.get_mouse_button_mask() or not get_window().has_focus() or dialog.visible or bones.get_popup().visible:
		return
	track_exit(edge,surface,get_viewport().get_mouse_position())

func track_exit(edge, surface: Control, point: Vector2):
	# Include the destination while the glass is catching up with the pointer.
	var view := get_viewport().get_visible_rect().size
	var area := surface.get_global_rect().merge(edge.get_global_rect())
	if edge==menu.launch:
		area = area.merge(Rect2(0,0,menu.home_position.x+surface.size.x+edge.EXTRA,view.y))
	else:
		var start: float = rest.x-edge.EXTRA
		area = area.merge(Rect2(start,rest.y,view.x-start,surface.size.y))
	if not area.grow(2.).has_point(point): edge_click(edge)

func toggle_menu():
	if active_view==0: touch.cancel()
	menu.launch.automatic = false
	menu.visible_goal = not menu.visible_goal
	dragging = -1
	markers.queue_redraw()
	if compact and opened and menu.visible_goal: toggle_panel()
	if menu.visible_goal and menu.home.visible and not menu.left.visible: menu.reveal()
	menu.left.show()

func panel_motion() -> Vector2:
	return Vector2(0.,OPEN_RATE if opened else CLOSE_RATE)

func row_opacity(index: int, current: float, dt: float) -> float:
	if opened: return super(index,current,dt)
	var width := get_viewport().get_visible_rect().size.x
	var remaining := (width-card.position.x)/maxf(width-rest.x,1.)
	return minf(current,smoothstep(.04,.8,remaining))

func toggle_panel():
	menu.camera_edge.automatic = false
	var from_hidden := not card.visible
	super()
	if from_hidden: card.position = Vector2(get_viewport().get_visible_rect().size.x,rest.y)
	if compact and opened and menu.visible_goal: toggle_menu()

func set_room(on: bool):
	room_enabled = on
	room.visible = on
	menu.room_toggle.set_pressed_no_signal(on)
	save_interface()

func set_style(on: bool):
	iris_style = on
	lighting.apply(on)
	menu.show_style(on)
	save_interface()

func toggle_idle(on: bool):
	idle_enabled = on
	if is_instance_valid(life): life.idle = on
	save_interface()

func express(key: String):
	if not is_instance_valid(life): return
	life.expression = key
	for name in menu.expressions_list: menu.expressions_list[name].set_pressed_no_signal(name==key)

func wink():
	if is_instance_valid(life): life.wink_once()

func portrait():
	if not is_instance_valid(life): return
	pitch = 0.
	target = touch.world(touch.pos(touch.head))+Vector3.UP*.08-drift
	zoom.value = zoom.max_value
	turn(0.)
	update_camera()

func route(which: int):
	if which==0: touch.cancel()
	active_view = which
	dragging = -1
	markers.visible = which == 0
	menu.heading.text = ["Студія поз","Персонажі","Останні","Налаштування","Міміка й рух","Головне меню"][which]
	menu.home.visible = which == -1
	menu.back.visible = which != -1
	if which == 1:
		for item in library.get_children():
			if item.has_meta("imported"):
				library.remove_child(item)
				item.queue_free()
		for path in recent:
			if path == VIVIAN_ID or not available(path): continue
			var item := button(library,path.get_file().get_basename(),load_item.bind(path),"cube")
			item.tooltip_text = path
			item.set_meta("imported",true)
		library.get_child(1).text = "Доступні персонажі"
	menu.content.visible = which >= 0 and which < 3
	menu.preferences.visible = which == 3
	menu.expressions.visible = which == 4
	if which == 2: show_recent(true)
	elif which in [0,1]: switch_page(which)
	if which == 0 and rig: show_joints.button_pressed = true
	if pane_tween: pane_tween.kill()
	var group := menu.home if which == -1 else (menu.preferences if which == 3 else menu.content)
	if which==4: group = menu.expressions
	pane_tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	pane_tween.tween_property(group,"modulate:a",1.,.17).from(.06)
	pane_tween.tween_property(group,"position:x",24.,.21).from(6.)
	hot = -1
	markers.queue_redraw()

func handles_visible() -> bool:
	return active_view == 0 and menu.visible_goal and super()

func panel_response(surface: Control) -> Vector2:
	if not responsive or not surface.visible: return Vector2.ZERO
	var pos := surface.get_local_mouse_position()/surface.size-Vector2(.5,.5)
	var gain := 1.-smoothstep(.45,.82,maxf(absf(pos.x),absf(pos.y)))
	var press := 1.45 if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 1.
	return pos*gain*press*.16

func bind_character():
	touch.bind(rig)
	balance.bind(model,rig,touch)

func move_menu(dt: float):
	if not menu.left.is_inside_tree(): return
	if last_model != model:
		if last_model!=null: zoom.value = 1.
		last_model = model
		bind_character()
		presence.reset()
		drift = Vector3.ZERO
		lighting.bind(rig,stage,iris_style)
		if lighting.rig: balance.fit_shoe(lighting.sole,lighting.floor_plane.position.y+.001)
		menu.style_controls.visible = lighting.rig!=null
		life = null
		if rig and rig.has_meta("brow_shapes"):
			life = Liveliness.new()
			life.idle = idle_enabled
			life.presence = presence
			rig.add_child(life)
			if rig.has_meta("pmx_bodies"):
				dynamics = preload("res://volume/secondary.gd").new()
				rig.add_child(dynamics)
			express("Спокій")
		menu.face_controls.visible = life!=null
		menu.face_note.visible = life==null
		info.get_child(1).text = title.text
		if active_view in [1,2]: route(-1)
		markers.queue_redraw()
	if menu.left.visible:
		var x_goal := menu.home_position.x if menu.visible_goal else -menu.left.size.x
		var step := spring(menu.left.position.x,menu.speed,x_goal,OPEN_RATE if menu.visible_goal else CLOSE_RATE,dt)
		menu.left.position.x = step.x
		menu.speed = step.y
		if not menu.visible_goal and absf(step.x-x_goal)<1.:
			menu.left.hide()
			menu.speed = 0.
	var left_width := menu.left.size.x+menu.launch.EXTRA if menu.visible_goal else 0.
	var right_width := card.size.x+menu.camera_edge.EXTRA+6. if opened else 0.
	var shift_goal := right_width-left_width
	var total := right_width+left_width
	if camera_shift != shift_goal or occupied != total:
		var span := spring(occupied,framing_speed.x,total,CLOSE_RATE,dt)
		var offset := spring(camera_shift,framing_speed.y,shift_goal,CLOSE_RATE,dt)
		framing_speed = Vector2(span.y,offset.y)
		occupied = total if absf(span.x-total)<.1 and absf(span.y)<2. else span.x
		camera_shift = shift_goal if absf(offset.x-shift_goal)<.1 and absf(offset.y)<2. else offset.x
		update_camera()
	menu.demo_toggle.set_pressed_no_signal(showcase)
	menu.full_toggle.set_pressed_no_signal(get_window().mode == Window.MODE_FULLSCREEN)
	info.visible = not menu.left.visible
	footer.visible = not menu.left.visible and zoom.value<=1.1 and get_viewport().get_visible_rect().size.x>=940 and get_viewport().get_visible_rect().size.y>=620
	var goal := Vector2(inset,inset*.2)+panel_response(menu.left)
	if showcase: goal = Vector2(-.57*sin(phase*1.37),.25*sin(phase*2.74))
	for i in 2:
		var response := spring(left_tilt[i],left_rate[i],goal[i],24.,dt)
		left_tilt[i] = response.x
		left_rate[i] = response.y
	left_frame = Basis(Vector3.UP,left_tilt.x)*Basis(Vector3.RIGHT,left_tilt.y)
	left_frame = Basis.IDENTITY.slerp(left_frame,smoothstep(0.,menu.left.size.x,menu.left.position.x+menu.left.size.x))
	apply_projection(menu.left,menu.pivot,left_frame)

func update_camera():
	super()
	if not backdrop_mat: return
	var view := get_viewport().get_visible_rect().size
	var width := maxf(215.,view.x-occupied)
	var height := maxf(1.,minf(view.y-112.,width*1.40))
	var depth := distance*view.y/height*.91
	var shift := camera_shift
	camera.position = target+drift+camera.basis.z*depth+camera.basis.x*shift*depth*tan(deg_to_rad(camera.fov/2))/view.y
	markers.queue_redraw()

func panel_font(weight: int) -> Font:
	var path := OS.get_system_font_path("Segoe UI",weight)
	if path.is_empty(): return ThemeDB.fallback_font
	var font := FontFile.new()
	if font.load_dynamic_font(path)!=OK: return ThemeDB.fallback_font
	font.multichannel_signed_distance_field = true
	font.msdf_size = 64
	return font

func configure_text():
	# Keep glyph contours sharp through fractional scaling and the panel rotation.
	var regular := panel_font(400)
	var bold := panel_font(700)
	hud.theme.default_font = regular
	card.theme = hud.theme
	info.theme = hud.theme
	footer.theme = hud.theme
	# The button atlas already renders at three times the logical size.
	for b in ink.buttons:
		b.add_theme_font_override("font",ThemeDB.fallback_font)
	# The previous glyph runs still use these font RIDs until the first redraw.
	var previous_fonts: Array[Font] = []
	for label in [header.get_child(1),menu.brand,menu.heading,info.get_child(0),info.get_child(1)]:
		previous_fonts.append(label.get_theme_font("font"))
		label.add_theme_font_override("font",bold)
	RenderingServer.frame_post_draw.connect(previous_fonts.clear,CONNECT_ONE_SHOT)

func _ready():
	super()
	add_child(lighting)
	add_child(room)
	wheel.tooltip_text = "Напрям світла на склі та моделі в стилі «Ірис»"
	# Write the backdrop into the opaque pass before glass reads the screen.
	var sky := Shader.new()
	sky.code = backdrop_mat.shader.code.replace("depth_draw_never,", "").replace("VERTEX.xy,-1.", "VERTEX.xy,-.99999")
	backdrop_mat.shader = sky
	get_window().title = "ModelViewer   /   Glass 04   /   3D"
	info.get_child(0).text = "MODEL VIEWER     /     04    3D"
	footer.text = "ЛКМ   Потягнути     Колесо   Глибина     Alt + ЛКМ   Орбіта     F   Центр     B   Кімната     M   Меню     Tab   Камера"
	header.tooltip_text = "ЛКМ — пересунути, ПКМ — обертати, R — демонстрація, T — нахил або скидання"
	card.get_parent().add_child(projection)
	card.reparent(projection,false)
	rows[1].position.y = 177
	rows[2].position.y = 241
	rows[3].position.y = 372
	var row := group(305)
	blur_label = caption(row,"Розмиття фону")
	blur_slider = scale_control(row,0.,1.,blur,set_blur)
	blur_slider.position.x = 14
	row.get_child(0).position.x = 12
	blur_label.position.x += 16
	blur_label.add_theme_color_override("font_color",Color("232936"))
	set_blur(blur)
	RenderingServer.frame_pre_draw.disconnect(project_shadows)
	capture.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	for lens in lenses:
		# Keep the 2D controls for keyboard and pointer input.
		lens.self_modulate.a = 0.
		if lens.finish == 3:
			var slider: HSlider = lens.track.get_parent()
			for key in ["slider","grabber_area","grabber_area_highlight"]:
				slider.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	opener.hide()
	add_child(ink)
	for face in lenses:
		if face.track is Button and face.track.text == "−": face.track.hide()
	make_meshes(lenses,bodies)
	build_navigation()
	room.visible = room_enabled
	configure_text()
	ink.refresh()
	RenderingServer.frame_pre_draw.connect(sync_meshes)

func make_meshes(surfaces: Array, meshes: Array):
	var receiver := QuadMesh.new()
	receiver.size = Vector2(590,670)
	create_body(meshes,receiver,-1,0.)
	for lens in surfaces:
		var size: Vector2 = lens.track.size
		var kind: int = lens.finish
		if kind==0: size.x += menu.launch.EXTRA
		var depth := 21. if kind==0 else (15. if kind==5 else 11.)
		var radius := 32. if kind==0 else minf(size.x,size.y)*.5
		create_body(meshes,Geometry.build(size,radius,depth,kind==5),kind,depth)
		if lens.track is Button and lens.track.visible:
			ink.register(lens.track,meshes.back().material_override)

func set_blur(value: float):
	blur_label.text = "%d%%" % roundi(value*100.)

func create_body(meshes: Array, mesh: Mesh, kind: int, thickness: float):
	var body := MeshInstance3D.new()
	body.mesh = mesh
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = Optics
	mat.render_priority = -10 if kind<0 else (0 if kind==0 else 10)
	mat.set_shader_parameter("kind",kind)
	mat.set_shader_parameter("thickness",thickness)
	body.material_override = mat
	camera.add_child(body)
	meshes.append(body)

func draw_light():
	# The dial itself is a glass torus. Only a small index sits on top.
	var center := wheel.size*.5
	var axis := Vector2.UP.rotated(lamp)
	wheel.draw_arc(center,23.,0,TAU,72,Color("ffffff72"),1.6,true)
	wheel.draw_arc(center,19.,0,TAU,72,Color("8bdadb88"),1.4,true)
	wheel.draw_circle(center+axis*23.,2,Color.WHITE,true,-1,true)

func reset_view():
	super()
	balance.recenter()

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		if not event.alt_pressed and not (active_view==0 and menu.visible_goal) and touch.grab(camera,event.position):
			touch.grab_offset = balance.offset
			turning = false
			if orbit: orbit.kill()
			get_viewport().set_input_as_handled()
			return
	super(event)

func _input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_B:
		set_room(not room_enabled)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_G and lighting.rig:
		set_style(not iris_style)
		get_viewport().set_input_as_handled()
		return
	if touch.held and event is InputEventMouse:
		if event is InputEventMouseMotion: touch.pointer = event.position
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_WHEEL_UP: touch.move_depth(-event.factor)
			if event.button_index==MOUSE_BUTTON_WHEEL_DOWN: touch.move_depth(event.factor)
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and not event.pressed:
			touch.release()
		get_viewport().set_input_as_handled()
		return
	if touch.held and event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE:
		touch.release()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and not event.button_mask: hover_edges(event.position)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M:
			toggle_menu()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and active_view != -1:
			route(-1)
			get_viewport().set_input_as_handled()
			return
	if active_view == 0 and menu.visible_goal: handle_joint_drag(event)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if not event.pressed:
			rotating = false
		elif card.visible and Rect2(Vector2.ZERO,card.size).has_point(card.get_global_transform().affine_inverse()*event.position):
			rotating = true
			showcase = false
			manual = Vector2(tilt,lean)
			angled = true
			get_viewport().set_input_as_handled()
			return
	if rotating and event is InputEventMouseMotion:
		manual = (manual+event.relative*.006).clamp(Vector2(-.92,-.63),Vector2(.92,.63))
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_T,KEY_R]:
		rotating = false
		if event.keycode == KEY_R:
			showcase = not showcase
			phase = 0.
			angled = showcase
		else:
			showcase = false
			angled = not angled
			manual = Vector2(-.56,.22)
		get_viewport().set_input_as_handled()
		return
	super(event)

func _notification(what):
	super(what)
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		rotating = false
		touch.release()

func drag_panel(event: InputEvent):
	super(event)
	if moving and event is InputEventMouseButton and event.pressed:
		grip = header.get_global_transform()*event.position-card.position

func update_character(dt: float, editing: bool):
	balance.living = is_instance_valid(life) and idle_enabled and not editing
	balance.startle = presence.startle if is_instance_valid(life) else 0.
	balance.step(camera,touch,dt,origin,angles,editing)
	touch.step(camera,dt)
	presence.step(dt,camera,touch,balance,get_viewport().get_mouse_position(),get_viewport().gui_get_hovered_control()==null)
	# The camera walks along at a distance, without pinning her to the centre.
	var trail: Vector3 = balance.offset*.55
	if drift.distance_to(trail)>.0004:
		drift = drift.lerp(trail,1.-exp(-minf(dt,.08)*2.2))
		update_camera()
	stage.position.x = balance.offset.x
	stage.position.z = balance.offset.z
	if is_instance_valid(life):
		life.paused = editing
		if is_instance_valid(dynamics): dynamics.paused = life.paused
		life.interacting = touch.held
		life.held_bone = -1
		if touch.held: life.held_bone = touch.chain.z if touch.zone==touch.Zone.HAND else touch.chain.x
		life.travel = clampf(balance.velocity.length(),0.,1.)
		life.weight = balance.weight.value.x
		life.stride = balance.swing
		life.follow = balance.lean
		life.rise = balance.tip
		life.squat = clampf(-balance.hips.value.y*5.,0.,1.)
		life.inertia = balance.acceleration.rotated(Vector3.UP,-balance.yaw).limit_length(6.)
		life.rest_arms(dt,touch,angles,origin)

func _process(dt: float):
	super(dt)
	blur = lerpf(blur,blur_slider.value,1.-exp(-dt*32.))
	move_menu(dt)
	update_character(dt,active_view==0 and menu.visible_goal)
	lighting.update_light(lamp)
	room.update_view(camera,stage.position.y)
	var over_limb := not (active_view==0 and menu.visible_goal) and touch.pick(camera,get_viewport().get_mouse_position()).x>=0
	Input.set_default_cursor_shape(Input.CURSOR_DRAG if touch.held else (Input.CURSOR_POINTING_HAND if over_limb else Input.CURSOR_ARROW))
	var desired := manual if angled else Vector2(-inset,inset*.2)+panel_response(card)
	if showcase:
		phase += dt
		desired = Vector2(.80*sin(phase*1.37),.43*sin(phase*2.74))
	if moving: desired += (velocity*.00008).limit_length(.10)
	var rate := 44. if rotating else 23.
	var angle := spring(tilt,tilt_speed,desired.x,rate,dt)
	tilt = angle.x
	tilt_speed = angle.y
	var elevation := spring(lean,lean_speed,desired.y,rate,dt)
	lean = elevation.x
	lean_speed = elevation.y
	frame = Basis(Vector3.UP,tilt)*Basis(Vector3.RIGHT,lean)
	var visible_width := get_viewport().get_visible_rect().size.x-card.position.x if card.visible else 0.
	frame = Basis.IDENTITY.slerp(frame,smoothstep(0.,card.size.x,visible_width))
	# The 2D labels and mouse hit areas use the same orthographic projection.
	apply_projection(card,projection,frame)
	menu.launch.follow(menu.left,menu.visible_goal,left_frame,dt)
	menu.camera_edge.follow(card,opened,frame,dt)
	check_exit(menu.launch,menu.left)
	check_exit(menu.camera_edge,card)

func apply_projection(surface: Control, pivot: Node2D, rotation_basis: Basis):
	var center := surface.position+surface.size*.5
	var mapping := Transform2D(Vector2(rotation_basis.x.x,-rotation_basis.x.y),Vector2(-rotation_basis.y.x,rotation_basis.y.y),Vector2.ZERO)
	mapping.origin = center-mapping.basis_xform(center)
	pivot.transform = mapping

func sync_meshes():
	sync_group(card,bodies,lenses,slab,opener,frame)
	sync_group(menu.left,menu_bodies,menu.surfaces,menu.surfaces[0],null,left_frame)

func sync_group(surface: Control, meshes: Array, faces: Array, base: Control, trigger: Control, rotation_basis: Basis):
	var view := get_viewport().get_visible_rect().size
	var unit := .5*tan(deg_to_rad(camera.fov*.5))/view.y
	var center := surface.position+surface.size*.5
	var edge := menu.launch if surface == menu.left else menu.camera_edge
	var anchor := Vector3(center.x-view.x*.5,view.y*.5-center.y,0.)
	var plate := Vector3(edge.slab_center.x-view.x*.5,view.y*.5-edge.slab_center.y,0.)
	var geometry := PackedVector4Array()
	var states := PackedVector4Array()
	for i in meshes.size():
		var body: MeshInstance3D = meshes[i]
		var mat: ShaderMaterial = body.material_override
		var lens = faces[i-1] if i>0 else base
		var host: Control = lens.track
		body.visible = host == surface or host.is_visible_in_tree()
		if not body.visible: continue
		var root := host == trigger
		var basis_local := Basis.IDENTITY if root or i==0 else rotation_basis
		var local := Vector3.ZERO
		var opacity := 1.
		var scale_xy: float = 1.+.018*lens.heat-.038*lens.push if host is Button else 1.
		mat.set_shader_parameter("half_size",(surface.size+Vector2(edge.EXTRA,0))*.5)
		if i==0:
			local.z = -48.
			var exposed := plate.x+view.x*.5 if edge.side>0 else view.x*.5-plate.x
			opacity = lerpf(.25,1.,smoothstep(0.,surface.size.x*.5,exposed+surface.size.x*.5))
		elif root:
			local = Vector3(trigger.position.x+trigger.size.x*.5-center.x,center.y-trigger.position.y-trigger.size.y*.5,0.)
		elif host != surface:
			var coord := surface.get_global_transform().affine_inverse()*(host.get_global_transform()*(host.size*.5))-surface.size*.5
			var height: float = 14.+lens.heat*2.4-lens.push*5.
			# Inverse projection keeps the top of the control at its hit area.
			var lift := height+10.
			local = Vector3(coord.x,-coord.y,0.) + rotation_basis.transposed().z*(lift/rotation_basis.z.z)
			for row in rows:
				if row.is_ancestor_of(host): opacity = row.modulate.a
			if menu.home.is_ancestor_of(host): opacity = menu.home.modulate.a*host.modulate.a
			geometry.append(Vector4(local.x-edge.side*edge.EXTRA*.5,local.y,host.size.x*.5*scale_xy,host.size.y*.5*scale_xy))
			states.append(Vector4(height,opacity,lens.finish,0))
		var pivot := plate if host==surface else anchor
		var origin := Vector3(0,0,-.25)+(pivot+basis_local*local)*unit
		body.transform = Transform3D(basis_local*Basis.from_scale(Vector3(scale_xy,scale_xy,1)*unit),origin)
		mat.set_shader_parameter("viewport",view)
		mat.set_shader_parameter("lamp",lamp)
		mat.set_shader_parameter("cursor",get_viewport().get_mouse_position() if host==surface else lens.pointer)
		mat.set_shader_parameter("alpha",opacity)
		mat.set_shader_parameter("hover",lens.heat)
		mat.set_shader_parameter("orientation",rotation_basis)
		mat.set_shader_parameter("frost",blur)
		mat.set_shader_parameter("bend",refraction)
	geometry.resize(8)
	states.resize(8)
	var panel_mat: ShaderMaterial = meshes[faces.find(base)+1].material_override
	panel_mat.set_shader_parameter("engraving",Vector4(edge.side,edge.direction,edge.heat,edge.EXTRA))
	panel_mat.set_shader_parameter("shapes",geometry)
	panel_mat.set_shader_parameter("states",states)

