extends "res://clear/demo.gd"

const Geometry = preload("res://volume/geometry.gd")
const Optics = preload("res://volume/optics.gdshader")
const OPEN_RATE := 29.
const CLOSE_RATE := 24.
var ink := preload("res://volume/button_ink.gd").new()
# Untyped on purpose: Glass 05 puts another body behind the same names.
var touch = preload("res://volume/interaction.gd").new()
var balance = preload("res://volume/balance.gd").new()
const Secondary = preload("res://volume/secondary.gd")
var dynamics: Secondary
var presence := preload("res://volume/presence.gd").new()
var drift := Vector3.ZERO
var room := preload("res://volume/room.gd").new()
var room_enabled := true
var open_floor := preload("res://volume/open_floor.gd").new()
# The camera either watches from its place and trails behind a little, or walks along.
var following := false
var drift_speed := Vector3.ZERO
var watch_button: Button
var follow_button: Button
const Liveliness = preload("res://volume/liveliness.gd")
var life: Liveliness
var idle_enabled := true
var lighting := preload("res://volume/lighting.gd").new()
var model_style := 2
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
const CLEAR_BLUR := .8        # panels are clear glass with a blur unless the user changes it
var blur := CLEAR_BLUR
var adult_options := false
var settings_delay := Timer.new()
var preferences_ready := false
var pending_settings := false
var fullscreen_preference := false

const Kit = preload("res://controls/kit.gd")

# Everything the older viewers draw flat is made of glass here.
func _init():
	UI.strong = panel_font(700)
	UI.medium = glass_face()
	show_joints.free()
	show_joints = Kit.GlassButton.new()
	scroll.free()
	scroll = Kit.Scroll.new()

func new_slider() -> HSlider:
	return Kit.Scale.new()

func button(parent: Control, caption: String, callback: Callable, icon := "", pose := false, primary := false) -> StudioButton:
	var b := Kit.GlassButton.new()
	b.text = caption
	if icon: b.icon = UI.icon(icon,Color.WHITE)
	b.primary = primary
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(callback)
	parent.add_child(b)
	if pose: actions.append(b)
	return b

func switch_page(index: int):
	super(index)
	# The page as a whole already glides in, see route().
	slide.kill()
	scroll.modulate.a = 1.

func show_recent(enabled: bool):
	switch_page(2 if enabled else 0)
	if not enabled: return
	for child in recent_page.get_children():
		recent_page.remove_child(child)
		child.queue_free()
	button(recent_page,"Відкрити модель",choose.bind(0),"folder",false,true).centered = true
	if recent.is_empty():
		var empty := label_for(recent_page,"Тут з’являться моделі, які ви відкриєте.",15,UI.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for path in recent:
		var item := Kit.GlassButton.new()
		item.text = "Vivian" if path==VIVIAN_ID else path.get_file().get_basename()
		item.icon = UI.icon("cube",Color.WHITE,22)
		item.ghost = true
		item.disabled = not available(path)
		item.note = "Файл недоступний" if item.disabled else ("Вбудована модель" if path==VIVIAN_ID else path.get_base_dir())
		item.tooltip_text = "Zenless Zone Zero" if path==VIVIAN_ID else path
		item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item.pressed.connect(load_item.bind(path))
		recent_page.add_child(item)

# A message takes the place of the small line over the heading for a while.
var notice := ""
var notice_time := 0.

func show_notice(dt: float):
	if status.text!=notice:
		notice = status.text
		notice_time = 0. if notice.is_empty() else 4.5
	notice_time = maxf(0.,notice_time-dt)
	status.modulate.a = move_toward(status.modulate.a,float(notice_time>0.),dt*6.)
	menu.brand.modulate.a = 1.-status.modulate.a

func queue_settings():
	if preferences_ready:
		pending_settings = true
		settings_delay.start(.3)

func _exit_tree():
	if pending_settings: save_interface()

func adjust_light(event: InputEvent):
	var previous_angle := lamp_goal
	super(event)
	if previous_angle!=lamp_goal: queue_settings()

func change_bend(v: float):
	super(v)
	queue_settings()

const Navigation = preload("res://volume/navigation.gd")
var menu := Navigation.new()
# The right panel has two pages: the camera, and poses with animations.
var clips := preload("res://volume/clips.gd").new()
var poses := preload("res://volume/poses_page.gd").new()
var camera_tab: Button
var poses_tab: Button
var posing := false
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

var downloads := preload("res://catalog/downloads.gd").new()

func restore():
	keep_library_open = true
	add_child(catalog.store)
	library.add_child(downloads)
	downloads.setup(self,catalog.store)
	restore_history()

func load_item(path: String):
	for id in catalog.store.packs:
		if catalog.store.path(id)==path:
			downloads.show_model(id)
			return
	super(path)

func remember(path: String):
	record_model(path)

func save_interface():
	if not preferences_ready: return
	pending_settings = false
	settings_delay.stop()
	var config := ConfigFile.new()
	config.load(settings_path)
	config.set_value("interface","fullscreen",fullscreen_preference)
	config.set_value("interface","blur",blur_slider.value)
	config.set_value("interface","refraction",bend_goal)
	config.set_value("interface","angle",inset)
	config.set_value("catalog","figures",catalog.figures)
	Palette.save_to(config)
	config.set_value("interface","responsive",responsive)
	config.set_value("scene","ring",stage.visible)
	config.set_value("scene","lamp",lamp_goal)
	if has_method("setup_customizer"):
		config.set_value("character","adult_options",adult_options)
	config.set_value("interface","hover",open_on_hover)
	config.set_value("interface","hide",auto_hide)
	config.set_value("interface","scale",scale_choice)
	config.set_value("character","idle",idle_enabled)
	config.set_value("character","style",model_style)
	if has_method("set_responsive_turns"):
		config.set_value("character","responsive_turns",get("responsive_turns"))
	config.set_value("scene","room",room_enabled)
	config.set_value("camera","follow",following)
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

var catalog := preload("res://catalog/panel.gd").new()

func build_navigation():
	add_child(settings_delay)
	settings_delay.one_shot = true
	settings_delay.timeout.connect(save_interface)
	var config := ConfigFile.new()
	if config.load(settings_path)==OK:
		fullscreen_preference = config.get_value("interface","fullscreen",false)
		if fullscreen_preference: get_window().mode = Window.MODE_FULLSCREEN
		blur = clampf(config.get_value("interface","blur",CLEAR_BLUR),0.,1.)
		blur_slider.set_value_no_signal(blur)
		set_blur(blur)
		refraction = clampf(config.get_value("interface","refraction",1.),0.,2.)
		bend_slider.set_value_no_signal(refraction)
		change_bend(refraction)
		inset = clampf(config.get_value("interface","angle",inset),0.,deg_to_rad(30.))
		responsive = config.get_value("interface","responsive",true)
		stage.visible = config.get_value("scene","ring",true)
		lamp_goal = config.get_value("scene","lamp",0.)
		lamp = lamp_goal
		adult_options = config.get_value("character","adult_options",false)
		idle_enabled = config.get_value("character","idle",true)
		if has_method("set_responsive_turns"):
			set("responsive_turns",config.get_value("character","responsive_turns",true))
		model_style = clampi(int(config.get_value("character","style",2)),0,lighting.ANIME_V2)
		room_enabled = config.get_value("scene","room",true)
		following = config.get_value("camera","follow",false)
		open_on_hover = config.get_value("interface","hover",true)
		auto_hide = config.get_value("interface","hide",true)
		Palette.load_from(config)
		scale_choice = int(config.get_value("interface","scale",0))
		if scale_choice<80 or scale_choice>250: scale_choice = 0
	var layer := projection.get_parent()
	menu.setup(layer,self)
	opened = false
	card.hide()
	library.get_child(0).hide()
	catalog.setup(self)
	catalog.show_figures(config.get_value("catalog","figures",false),true)
	library.get_child(1).hide()
	library.move_child(downloads,2)
	if presets.has("Vivian"): presets["Vivian"].hide()
	menu.left.theme = hud.theme
	Kit.Look.tips(hud.theme)
	# Move the existing viewer's tools here so both entry points use the same rig.
	scroll.reparent(menu.content,false)
	scroll.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.setup_library(self)
	status.reparent(menu.left,false)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.add_theme_font_size_override("font_size",14)
	status.modulate.a = 0.
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.setup_settings(self)
	preferences_ready = true
	make_meshes(menu.surfaces,menu_bodies)
	poses.setup(self)
	build_preview(layer)
	info.get_parent().add_child(style_fan)
	info.get_parent().move_child(style_fan,info.get_index())
	style_fan.setup(self,menu.STYLE_NAMES)
	show_page(false)
	route(-1)
	get_viewport().size_changed.connect(resize_interface)
	resize_interface()

# The picture of a character stands beside the menu on its own glass.
const Palette = preload("res://controls/palette.gd")

# The cards of the characters are coloured or clear, the change is a short fade.
func set_card_colour(on: bool):
	var from: float = Palette.values.cards
	Palette.values.cards = float(on)
	create_tween().tween_method(func(v): RenderingServer.global_shader_parameter_set("ui_cards",v),from,float(on),.25)
	queue_settings()

var style_fan := preload("res://volume/style_fan.gd").new()
var developer := preload("res://volume/developer.gd").new()
var preview_pivot := Node2D.new()
var preview_size := Vector2.ZERO

# The second glass panel holds one of the two: a character of the catalogue or the menu
# of the developer.
# The cards of the styles stand in the free corner of the scene, left of the right panel.
func place_fan(dt: float):
	var view := get_viewport().get_visible_rect().size
	var right := (card.position.x if card.visible else view.x)-menu.camera_edge.EXTRA
	# Below a short panel the corner is free.
	if roundf((view.y+card.size.y)*.5)<view.y-190.*style_fan.unit: right = view.x
	var bottom := view.y-(34. if footer.visible and footer.position.x+footer.size.x>right-370.*style_fan.unit else 0.)
	var taken := 0.
	if menu.left.visible: taken = menu.left.position.x+menu.left.size.x+menu.launch.EXTRA
	var sheet := side_sheet()
	if sheet.visible: taken = maxf(taken,sheet.position.x+sheet.size.x)
	style_fan.step(dt,right,bottom,not clean and right-taken>150.*style_fan.unit)

func side_sheet() -> Control:
	return developer if developer.wanted or developer.visible else catalog.preview
var preview_bodies := []
var preview_frame := Basis.IDENTITY

func build_preview(layer: Node):
	layer.add_child(preview_pivot)
	developer.setup(self)
	for sheet in [catalog.preview,developer]:
		preview_pivot.add_child(sheet)
		sheet.theme = hud.theme
		sheet.set_meta("glass_panel",true)
	create_body(preview_bodies,QuadMesh.new(),-1,0.)
	create_body(preview_bodies,Geometry.build(Vector2(340,560),32.,21.,false),0,21.)

func place_preview():
	var sheet = side_sheet()
	var view := get_viewport().get_visible_rect().size
	var from: float = menu.home_position.x+menu.left.size.x+menu.launch.EXTRA+16.
	var spare := view.x-from-menu.camera_edge.EXTRA-24.
	var area := Rect2(from,0.,clampf(view.x*.45,540.,650.) if spare>=540. else clampf(spare,310.,400.),minf(view.y-20.,720.))
	if sheet==developer:
		# It is small, and in a low window it takes the place of the main menu.
		area.size.x = 350.
		if spare<350.:
			area.position.x = menu.home_position.x+menu.launch.EXTRA+16.
			if sheet.wanted and menu.visible_goal: toggle_menu()
	area.position.y = roundf((view.y-area.size.y)*.5)
	# Without room beside the menu it takes the place of the list.
	sheet.narrow = sheet!=developer and area.end.x+10.>view.x
	if sheet.narrow: area = Rect2(menu.home_position,menu.left.size)
	sheet.place = area.position
	sheet.size = area.size
	if preview_size.is_equal_approx(area.size): return
	preview_size = area.size
	preview_bodies[0].mesh.size = area.size+Vector2(300,300)
	preview_bodies[1].mesh = Geometry.build(area.size,32.,21.,false)

func move_preview(dt: float):
	var sheet = side_sheet()
	if sheet==developer:
		if catalog.preview.visible:
			catalog.preview.wanted = false
			catalog.preview.shown = 0.
			catalog.preview.hide()
		if sheet.wanted and menu.visible_goal and sheet.place.x<menu.home_position.x+menu.left.size.x: sheet.dismiss()
	elif sheet.wanted and not (catalog.visible and menu.visible_goal): sheet.dismiss()
	if sheet.wanted and opened and card.position.x<sheet.place.x+sheet.size.x+menu.camera_edge.EXTRA+16.: toggle_panel()
	var covered: bool = sheet.narrow and sheet.wanted
	for part in [menu.heading,menu.brand,status]: part.visible = not covered
	menu.content.visible = active_view in [1,2] and not covered
	menu.back.visible = active_view!=-1 and not covered
	if not sheet.visible: return
	var step := spring(sheet.shown,sheet.speed,float(sheet.wanted),16.,dt)
	sheet.shown = step.x
	sheet.speed = step.y
	if sheet.narrow: sheet.shown = float(sheet.wanted)
	if not sheet.wanted and sheet.shown<.01:
		sheet.shown = 0.
		sheet.speed = 0.
		sheet.hide()
	sheet.modulate.a = clampf(sheet.shown*1.3-.3,0.,1.)
	sheet.position = Vector2(sheet.place.x-(1.-sheet.shown)*56.,sheet.place.y)
	preview_frame = Basis(Vector3.UP,(1.-sheet.shown)*.5)*left_frame
	Kit.Plate.frames[sheet.get_instance_id()] = preview_frame
	apply_projection(sheet,preview_pivot,preview_frame)

func sync_preview():
	var sheet = side_sheet()
	var view := get_viewport().get_visible_rect().size
	var unit := .5*tan(deg_to_rad(camera.fov*.5))/view.y
	var center: Vector2 = sheet.position+sheet.size*.5
	var middle := Vector3(center.x-view.x*.5,view.y*.5-center.y,0.)
	for i in 2:
		var body: MeshInstance3D = preview_bodies[i]
		body.visible = sheet.visible and not sheet.narrow
		if not body.visible: continue
		var turned := Basis.IDENTITY if i==0 else preview_frame
		var at := middle+Vector3(0.,0.,-48. if i==0 else 0.)
		body.transform = Transform3D(turned*Basis.from_scale(Vector3(1.,1.,1.)*unit),Vector3(0,0,-.25)+at*unit)
		var values := {half_size=sheet.size*.5,viewport=view,lamp=lamp,cursor=get_viewport().get_mouse_position(),
			alpha=clampf(sheet.shown,0.,1.),hover=0.,orientation=preview_frame,frost=blur,bend=refraction,engraving=Vector4(1.,1.,0.,0.)}
		for key in values: body.material_override.set_shader_parameter(key,values[key])

func position_menu():
	var size := get_viewport().get_visible_rect().size
	compact = size.x < 1100
	menu.layout(size)
	menu.home_position = Vector2(10,10)
	menu.left.position = menu.home_position
	status.position = Vector2(26,20)
	status.size = Vector2(menu.left.size.x-106,22)
	menu_bodies[0].mesh.size = menu.left.size+Vector2(300,300)
	place_preview()
	menu_bodies[1].mesh = Geometry.build(menu.left.size+Vector2(menu.launch.EXTRA,0),32.,21.,false)
	for i in range(1,menu.surfaces.size()):
		var extent: Vector2 = menu.surfaces[i].track.size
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
	if not edge.automatic or not auto_hide: return
	if Input.get_mouse_button_mask() or not get_window().has_focus() or dialog.visible or bones.get_popup().visible:
		return
	track_exit(edge,surface,get_viewport().get_mouse_position())

func track_exit(edge, surface: Control, point: Vector2):
	# Include the destination while the glass is catching up with the pointer.
	var view := get_viewport().get_visible_rect().size
	var area := surface.get_global_rect().merge(edge.get_global_rect())
	if edge==menu.launch:
		area = area.merge(Rect2(0,0,menu.home_position.x+surface.size.x+edge.EXTRA,view.y))
		var sheet = side_sheet()
		if sheet.wanted: area = area.merge(Rect2(sheet.place,sheet.size))
	else:
		var start: float = rest.x-edge.EXTRA
		area = area.merge(Rect2(start,rest.y,view.x-start,surface.size.y))
	if not area.grow(2.).has_point(point): edge_click(edge)

func toggle_menu():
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
	if opened: return super(index if index<6 else 2,current,dt)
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
	# There is no way through the walls.
	if on and not pace_name().is_empty(): show_pace("")
	room_enabled = on
	apply_scene()
	menu.show_scene(on)
	save_interface()

func apply_scene():
	room.visible = room_enabled
	open_floor.visible = not room_enabled
	lighting.set_place(room_enabled)
	balance.fence(room_enabled)
	# The room is built around her when she has gone further than its walls.
	if absf(balance.offset.x)>balance.bounds.x or absf(balance.offset.z)>balance.bounds.z: move_world(-balance.offset)

# Carries the character, the camera and the floor pattern somewhere else together.
# On the screen nothing happens.
func move_world(by: Vector3):
	if by.is_zero_approx(): return
	by.y = 0.
	if touch!=balance: touch.shift(by)
	balance.shift(by)
	presence.shift(by)
	if is_instance_valid(dynamics): dynamics.shift(by)
	drift += by
	clips.shift(by)
	open_floor.shift(by)
	stage.position.x = balance.offset.x
	stage.position.z = balance.offset.z
	update_camera()

func set_following(on: bool):
	following = on
	drift_speed = Vector3.ZERO
	show_camera_mode()
	save_interface()

func show_camera_mode():
	# Only the chosen mode is coloured, the views above it are plain buttons.
	for i in lenses.size():
		if not lenses[i].track is Button or not rows[0].is_ancestor_of(lenses[i].track): continue
		lenses[i].finish = 1
		bodies[i+1].material_override.set_shader_parameter("kind",1)
	for b in [watch_button,follow_button]: paint_button(b,(b==follow_button)==following)

func paint_button(b: Button, dark: bool):
	for i in lenses.size():
		if lenses[i].track!=b: continue
		# Without glass its name is cut into the panel.
		lenses[i].finish = 4 if dark else 6
		bodies[i+1].material_override.set_shader_parameter("kind",lenses[i].finish)
		if not b.has_meta("carving"):
			var carving := preload("res://controls/carving.gd").new(b)
			b.add_child(carving)
			b.set_meta("carving",carving)
		b.get_meta("carving").visible = not dark

# Turns to the page with poses or back to the camera.
func show_page(with_poses: bool):
	posing = with_poses
	for i in rows.size():
		var shown: bool = rows[i]==camera_tab.get_parent() or (rows[i]==poses)==with_poses
		# A page that comes up fades in the way the rows do.
		if shown and not rows[i].visible: rows[i].modulate.a = 0.
		rows[i].visible = shown
	paint_button(camera_tab,not with_poses)
	paint_button(poses_tab,with_poses)
	if with_poses: poses.refresh()

func can_pose() -> bool:
	return touch.has_method("strike") and rig!=null

func pose_name() -> String:
	return touch.pose_name if can_pose() else ""

# Speeds of the gaits she can keep up by herself, to look at them or compare them.
const PACES := {"Ходьба":1.22,"Пробіжка":3.7,"Біг":4.3}

func can_walk() -> bool:
	return can_pose() and touch.has_method("march")

func pace_name() -> String:
	if not can_walk() or touch.marching==Vector3.ZERO: return ""
	for key in PACES:
		if absf(touch.marching.length()-PACES[key])<.01: return key
	return ""

# An empty name lets her stop. She needs room, so the walk leads into the open scene, and
# the camera goes with her. She starts to the left of the picture, seen from the side.
func show_pace(key: String):
	if not can_walk(): return
	if key.is_empty(): touch.march(Vector3.ZERO)
	else:
		if clips.current>=0: release_clip()
		touch.strike("")
		if room_enabled: set_room(false)
		if not following: set_following(true)
		var way: Vector3 = touch.marching.normalized()
		if way==Vector3.ZERO: way = (-camera.global_basis.x).slide(Vector3.UP).normalized()
		touch.march(way*PACES[key])
	poses.refresh()

func show_pose(key: String):
	if clips.current>=0: release_clip()
	if can_walk(): touch.march(Vector3.ZERO)
	if can_pose():
		if not key.is_empty():
			# A pose brings its own face. One chosen after that replaces it.
			express("Спокій")
		touch.strike(key)
	poses.refresh()

# Shows a pose or an animation of the file, -1 returns to the living character.
func show_clip(index: int):
	if index<0: release_clip()
	else:
		touch.cancel()
		if can_pose(): touch.strike("")
		if can_walk(): touch.march(Vector3.ZERO)
		clips.play(index)
	poses.refresh()

func release_clip():
	clips.stop()
	# Joints turned by a saved pose come back.
	for i in angles.size():
		if not angles[i].is_zero_approx(): apply_joint(i)

func move_camera(dt: float):
	var offset: Vector3 = balance.offset
	# Far away numbers get coarse. She is brought back near the middle unnoticed.
	if not room_enabled and offset.length()>48.:
		move_world(offset.normalized()*4.-offset)
		offset = balance.offset
	dt = minf(dt,.08)
	var before := drift
	if following:
		# Swaying hips do not shake the picture, a step does not go unnoticed either.
		# It looks a little ahead of her, or she would run out of the picture.
		var there: Vector3 = offset+balance.velocity*Vector3(1.,0.,1.)*.33
		var goal := there-(there-drift).limit_length(.03)
		for axis in [0,2]:
			var next := spring(drift[axis],drift_speed[axis],goal[axis],5.5,dt)
			drift[axis] = next.x
			drift_speed[axis] = next.y
		if drift_speed.length()<.002: drift_speed = Vector3.ZERO
	else:
		# The camera walks along at a distance, without pinning her to the centre.
		var most := .96 if room_enabled else .7
		var trail := offset-(offset*.45).limit_length(most)
		var rate := 2.2+7.*smoothstep(most+.04,most+.74,(offset-drift).length())
		if drift.distance_to(trail)>.0004: drift = drift.lerp(trail,1.-exp(-dt*rate))
	if drift!=before: update_camera()

func set_style(which: int):
	model_style = which
	lighting.apply(which)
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
	if catalog.visible and which == -1: which = 1
	catalog.hide()
	active_view = which
	dragging = -1
	markers.visible = false
	menu.heading.text = [" ","Персонажі","Останні","Налаштування","Міміка й рух","Сцени","Мій персонаж","Головне меню"][which]
	menu.home.visible = which == -1
	menu.back.visible = which != -1
	if which == 1:
		downloads.rebuild()
		for item in library.get_children():
			if item.has_meta("imported"):
				library.remove_child(item)
				item.queue_free()
		for path in recent:
			if path == VIVIAN_ID or path.begins_with(catalog.store.folder+"/") or not available(path): continue
			var item := button(library,path.get_file().get_basename(),load_item.bind(path),"cube")
			item.tooltip_text = path
			item.set_meta("imported",true)
	menu.content.visible = which >= 0 and which < 3
	menu.preferences.visible = which == 3
	menu.expressions.visible = which == 4
	menu.scenes.visible = which == 5
	menu.custom_page.visible = which == 6
	if which == 2: show_recent(true)
	elif which in [0,1]: switch_page(which)
	if pane_tween: pane_tween.kill()
	var group := menu.home if which == -1 else (menu.preferences if which == 3 else menu.content)
	if which==4: group = menu.expressions
	if which==5: group = menu.scenes
	if which==6: group = menu.custom_page
	pane_tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	pane_tween.tween_property(group,"modulate:a",1.,.17).from(.06)
	var x: float = group.get_meta("x",24.)
	pane_tween.tween_property(group,"position:x",x,.21).from(x-18.)
	hot = -1
	markers.queue_redraw()

func handles_visible() -> bool:
	return false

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
		drift_speed = Vector3.ZERO
		update_camera()
		apply_scene()
		clips.bind(model)
		poses.fill()
		var figure := model.get_child(0) if model and model.get_child_count() else null
		lighting.bind(rig,stage,model_style,figure if figure and figure.has_meta("static_figure") else null)
		if lighting.rig: balance.fit_shoe(lighting.sole,lighting.floor_plane.position.y+.001)
		life = null
		if rig and (rig.has_meta("brow_shapes") or (rig.has_meta("catalog_pmx") and can_walk())):
			life = Liveliness.new()
			life.idle = idle_enabled
			life.presence = presence
			rig.add_child(life)
			if rig.has_meta("pmx_bodies"):
				dynamics = Secondary.new()
				rig.add_child(dynamics)
			express("Спокій")
		menu.face_controls.visible = life!=null and life.face!=null
		menu.face_note.visible = not menu.face_controls.visible
		info.get_child(1).text = title.text
		if active_view==1 and library.visible: downloads.mark_current()
		elif active_view in [1,2]: route(-1)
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
	var sheet = side_sheet()
	if sheet.wanted and not sheet.narrow and not compact: left_width += sheet.size.x+16.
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
	place_fan(dt)
	footer.visible = not menu.left.visible and zoom.value<=1.1 and get_viewport().get_visible_rect().size.x>=940 and get_viewport().get_visible_rect().size.y>=620
	var goal := Vector2(inset,inset*.2)+panel_response(menu.left)
	if showcase: goal = Vector2(-.57*sin(phase*1.37),.25*sin(phase*2.74))
	for i in 2:
		var response := spring(left_tilt[i],left_rate[i],goal[i],24.,dt)
		left_tilt[i] = response.x
		left_rate[i] = response.y
	left_frame = Basis(Vector3.UP,left_tilt.x)*Basis(Vector3.RIGHT,left_tilt.y)
	left_frame = Basis.IDENTITY.slerp(left_frame,smoothstep(0.,menu.left.size.x,menu.left.position.x+menu.left.size.x))
	Kit.Plate.frames[menu.left.get_instance_id()] = left_frame
	apply_projection(menu.left,menu.pivot,left_frame)
	move_preview(dt)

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

# The face of the glass buttons, now of all the plain text on the panels: Open Sans SemiBold,
# which comes with the engine, kept sharp at any scale.
func glass_face() -> Font:
	var stock := ThemeDB.fallback_font as FontFile
	if not stock or stock.data.is_empty(): return ThemeDB.fallback_font
	var font := FontFile.new()
	font.data = stock.data
	font.multichannel_signed_distance_field = true
	font.msdf_size = 64
	return font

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
	var regular := UI.medium
	var bold := panel_font(700)
	hud.theme.default_font = regular
	card.theme = hud.theme
	info.theme = hud.theme
	footer.theme = hud.theme
	# The button atlas already renders at three times the logical size.
	var plain := ThemeDB.fallback_font
	for b in ink.buttons:
		b.add_theme_font_override("font",plain)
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
	add_child(open_floor)
	wheel.tooltip_text = "Напрям світла на склі та моделі в стилях «Ірис» та «Аніме»"
	# Write the backdrop into the opaque pass before glass reads the screen.
	var sky := Shader.new()
	sky.code = backdrop_mat.shader.code.replace("depth_draw_never,", "").replace("VERTEX.xy,-1.", "VERTEX.xy,-.99999")
	backdrop_mat.shader = sky
	get_window().title = "ModelViewer   /   Glass 04   /   3D"
	info.get_child(0).text = "MODEL VIEWER     /     04    3D"
	footer.text = "ЛКМ   Потягнути     Колесо   Глибина     Alt + ЛКМ   Орбіта     F   Центр     B   Сцена     C   Слідувати     M   Меню     P   Пози     Tab   Камера"
	header.tooltip_text = "ЛКМ — пересунути, ПКМ — обертати, R — демонстрація, T — нахил або скидання"
	card.get_parent().add_child(projection)
	card.set_meta("glass_panel",true)
	card.reparent(projection,false)
	var row := group(305)
	blur_label = caption(row,"Розмиття фону")
	blur_slider = scale_control(row,0.,1.,blur,set_blur)
	blur_slider.position.x = 14
	row.get_child(0).position.x = 12
	blur_label.position.x += 16
	blur_label.add_theme_color_override("font_color",Color("232936"))
	set_blur(blur)
	var modes := group(186)
	watch_button = tool(modes,"Звичайна","",Vector2(145,40),set_following.bind(false))
	watch_button.tooltip_text = "Камера лишається на місці й тільки трохи тягнеться за персонажем   C"
	follow_button = tool(modes,"Слідом","",Vector2(145,40),set_following.bind(true))
	follow_button.tooltip_text = "Камера йде разом із персонажем   C"
	follow_button.position.x = 157
	header.get_child(1).hide()
	# The tabs lie on the handle, so it takes the whole width around them.
	header.size.x = card.size.x
	var pages := group(14)
	pages.mouse_filter = Control.MOUSE_FILTER_IGNORE # what is not a tab is the handle
	camera_tab = tool(pages,"Камера","",Vector2(122,38),show_page.bind(false))
	camera_tab.position.x = 32
	poses_tab = tool(pages,"Пози","",Vector2(122,38),show_page.bind(true))
	poses_tab.position.x = 162
	poses_tab.tooltip_text = "Готові пози, а також пози й анімації з файлу моделі   P"
	card.add_child(poses)
	rows.append(poses)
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
	apply_scene()
	show_camera_mode()
	configure_text()
	ink.refresh()
	RenderingServer.frame_pre_draw.connect(sync_meshes)

# The panel uses the height it gets. In a low window its rows move closer.
func arrange():
	if rows.size()>5:
		var room_left := clampf((get_viewport().get_visible_rect().size.y-40.-436.)/76.,0.,1.)
		card.size.y = roundf(lerpf(436.,512.,room_left))
		var tight := [62,210,263,373,316,165]
		var loose := [70,245,308,445,371,184]
		for i in 6: rows[i].position.y = roundf(lerpf(tight[i],loose[i],room_left))
		for i in [1,2,4]: rows[i].get_child(2).position.y = roundf(lerpf(21.,27.,room_left))
		poses.position = Vector2(20,68)
		poses.size = Vector2(298,card.size.y-88.)
		poses.arrange()
		if bodies.size()>1:
			bodies[0].mesh.size = card.size+Vector2(248,234)
			bodies[lenses.find(slab)+1].mesh = Geometry.build(card.size+Vector2(menu.camera_edge.EXTRA,0),32.,21.,false)
	super()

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
	queue_settings()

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
	# Without walls there is no middle to go back to. It is wherever she stands.
	if not room_enabled: move_world(-balance.offset)
	balance.recenter()

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		if not event.alt_pressed and clips.current<0 and touch.grab(camera,event.position):
			touch.grab_offset = balance.offset
			turning = false
			if orbit: orbit.kill()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_LEFT|MOUSE_BUTTON_MASK_RIGHT):
		turning = false
		yaw_speed = 0.
		if orbit: orbit.kill()
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			yaw -= event.relative.x*.006
			pitch = clampf(pitch+event.relative.y*.006,-1.55,1.55)
		else: pan(event.relative)
		update_camera()
		return
	super(event)

# Moves the view sideways and up. What is beside her stays under the pointer, however
# far she has walked, and she never gets lost behind the edge of the picture.
func pan(by: Vector2):
	var depth := (camera.position-target-drift).dot(camera.basis.z)
	var pixel := 2.*depth*tan(deg_to_rad(camera.fov*.5))/get_viewport().get_visible_rect().size.y
	target += (camera.basis.y*by.y-camera.basis.x*by.x)*pixel
	target = Vector3(target.x,0.,target.z).limit_length(.9)+Vector3.UP*clampf(target.y,-.95,.85)

func _input(event: InputEvent):
	if event is InputEventKey and catalog.search.has_focus():
		if event.keycode == KEY_ESCAPE: catalog.search.release_focus()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_B:
		set_room(not room_enabled)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_C:
		set_following(not following)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_G and lighting.available():
		set_style((model_style+1)%menu.STYLE_NAMES.size())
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
		if event.keycode==KEY_P:
			# The same key opens the panel with the poses and closes it again.
			if opened and not posing: show_page(true)
			else:
				if not opened: show_page(true)
				toggle_panel()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F2:
			developer.toggle()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and developer.wanted:
			developer.dismiss()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and active_view != -1:
			if catalog.preview.wanted: catalog.preview.dismiss()
			else: route(-1)
			get_viewport().set_input_as_handled()
			return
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
	move_camera(dt)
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
	show_notice(dt)
	update_character(dt,clips.current>=0)
	clips.step(dt)
	poses.sync_time()
	lighting.update_light(lamp)
	room.update_view(camera,stage.position.y)
	open_floor.update_view(stage.position,yaw)
	var over_limb := clips.current<0 and touch.pick(camera,get_viewport().get_mouse_position()).x>=0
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
	Kit.Plate.frames[card.get_instance_id()] = frame
	Kit.Plate.lamp = lamp
	Kit.Plate.bend = refraction
	Kit.Plate.frost = blur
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
	sync_preview()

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
		if host!=surface and lens.finish==6:
			body.visible = false
			continue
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
	geometry.resize(12)
	states.resize(12)
	var panel_mat: ShaderMaterial = meshes[faces.find(base)+1].material_override
	panel_mat.set_shader_parameter("engraving",Vector4(edge.side,edge.direction,edge.heat,edge.EXTRA))
	panel_mat.set_shader_parameter("shapes",geometry)
	panel_mat.set_shader_parameter("states",states)

