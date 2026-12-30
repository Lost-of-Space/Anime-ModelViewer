extends RefCounted

const Surface = preload("res://clear/surface.gd")
const UI = preload("res://style.gd")
const Kit = preload("res://controls/kit.gd")
const STYLE_NAMES = ["Оригінал","Ірис","Аніме","AnimeV2"]
const MARGIN := 24.
var pivot := Node2D.new()
var left := Control.new()
var home := Control.new()
var content := Control.new()
var library_bar := Control.new()
var catalog_entry: BaseButton
var preferences := Kit.Scroll.new()
var expressions := Kit.Scroll.new()
var scenes := Kit.Scroll.new()
var custom_page := Kit.Scroll.new()
var face_controls := Kit.column(12)
var face_note: Label
var expressions_list := {}
var settings := Kit.column(8)
var scale_text: Label
var less: BaseButton
var more: BaseButton
var auto_size: BaseButton
var hover_mode: BaseButton
var click_mode: BaseButton
var tilt: HSlider
var reaction: BaseButton
var hide_toggle: BaseButton
var card_colour: BaseButton
var entrance: Tween
var heading := Label.new()
var surfaces: Array[Control] = []
const Edge = preload("res://volume/edge.gd")
var launch := Edge.new(1.)
var camera_edge := Edge.new(-1.)
var back: BaseButton
var brand := Label.new()
var demo_toggle: BaseButton
var full_toggle: BaseButton
var room_card: BaseButton
var open_card: BaseButton
var visible_goal := false
var home_position := Vector2.ZERO
var speed := 0.

func glass(host: Control, kind: int):
	var face := Surface.new(host,kind)
	face.self_modulate.a = 0.
	surfaces.append(face)

# A row of the main menu is a solid body in the 3D scene like the buttons of the right
# panel, see make_meshes() in demo.gd. The control only takes the pointer.
func action(text: String, icon: String, handler: Callable, dark := false):
	var b := Button.new()
	home.add_child(b)
	b.size = Vector2(258,47)
	b.text = text
	b.icon = UI.icon(icon,Color.WHITE)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for key in ["normal","hover","pressed","focus","hover_pressed"]:
		b.add_theme_stylebox_override(key,UI.box(Color.TRANSPARENT,12,Color.TRANSPARENT,14))
	b.add_theme_constant_override("h_separation",16)
	b.add_theme_font_size_override("font_size",16)
	b.pressed.connect(handler)
	glass(b,2 if dark else 1)

func setup(layer: Control, app):
	layer.add_child(pivot)
	pivot.add_child(left)
	left.set_meta("glass_panel",true)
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
	back = app.button(left,"",app.route.bind(-1),"back")
	back.carved = true
	back.icon = UI.mark("back")
	back.size = Vector2(46,40)
	back.tooltip_text = "Назад   Esc"
	for group in [home,content,preferences,expressions,scenes,custom_page]: left.add_child(group)
	# The order is also the order of the pages in the tests, see layout() for the places.
	var labels := ["Персонажі","Імпорт моделі","Останні","Сцени","Міміка й рух","Налаштування"]
	var icons := ["cube","folder","clock","scene","face","settings"]
	var routes := [1,-1,2,5,4,3]
	if app.has_method("setup_customizer"):
		labels.insert(2,"Мій персонаж")
		icons.insert(2,"dress")
		routes.insert(2,6)
		app.setup_customizer(custom_page)
	for i in labels.size():
		var handler: Callable = app.choose.bind(0) if i==1 else app.route.bind(routes[i])
		action(labels[i],icons[i],handler,i==0)
	setup_faces(app)
	setup_scenes(app)

func setup_faces(app):
	var page := Kit.column(16)
	expressions.add_child(page)
	face_note = app.label_for(page,"Для цієї моделі немає профілю міміки. Обери Vivian у розділі «Персонажі».",15)
	face_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(face_controls)
	app.label_for(face_controls,"Вираз обличчя",14,UI.MUTED)
	var grid := Kit.grid(3,18)
	face_controls.add_child(grid)
	for key in app.Liveliness.PRESETS:
		var b = tile(grid,key,Kit.Pictures.face(key),app.express.bind(key))
		b.print_size = 14
		b.toggle_mode = true
		expressions_list[key] = b
	Kit.toggle(face_controls,"Рух у спокої",app.idle_enabled,app.toggle_idle)
	app.button(face_controls,"Підморгнути",app.wink,"face").centered = true
	app.label_for(face_controls,"Ракурс",14,UI.MUTED)
	var views := Kit.grid(2,16)
	face_controls.add_child(views)
	tile(views,"Обличчя зблизька",UI.icon("focus",Color.WHITE,26),app.portrait).print_size = 14
	tile(views,"Повернути ракурс",UI.icon("reset",Color.WHITE,26),app.reset_view).print_size = 14

func tile(parent: Control, caption: String, picture: Texture2D, handler: Callable) -> Kit.GlassButton:
	var b := Kit.GlassButton.new()
	b.text = caption
	b.tile = true
	b.icon = picture
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(handler)
	parent.add_child(b)
	return b

func setup_scenes(app):
	var list := Kit.column(14)
	scenes.add_child(list)
	var choice := ButtonGroup.new()
	room_card = preload("res://volume/scene_card.gd").new()
	room_card.setup("room","Кімната","Затишна кімната зі стінами й вікном")
	open_card = preload("res://volume/scene_card.gd").new()
	open_card.setup("open","Безкраїй простір","Жодних стін, веди куди завгодно")
	for card in [room_card,open_card]:
		card.button_group = choice
		list.add_child(card)
		card.pressed.connect(app.set_room.bind(card==room_card))
	show_scene(app.room_enabled)
	var hint: Label = app.label_for(list,"B   швидко змінює сцену",14,UI.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func show_scene(is_room: bool):
	room_card.set_pressed_no_signal(is_room)
	open_card.set_pressed_no_signal(not is_room)
	room_card.queue_redraw()
	open_card.queue_redraw()

func setup_library(app):
	# Above the empty page, or that one would take the mouse.
	app.catalog.move_to_front()
	content.add_child(library_bar)
	library_bar.mouse_filter = Control.MOUSE_FILTER_PASS
	catalog_entry = app.button(library_bar,"Каталог ZZZ",app.catalog.open,"cube",false,true)
	catalog_entry.centered = true
	app.library.visibility_changed.connect(func():
		library_bar.visible = app.library.visible
		layout_content(app))
	library_bar.hide()
	content.resized.connect(layout_content.bind(app))
	app.overlay.add_child(app.downloads.confirm)
	app.downloads.confirm.theme = app.hud.theme

func layout_content(app):
	library_bar.size = Vector2(content.size.x,46)
	catalog_entry.size = Vector2(content.size.x,42)
	var top := 66. if app.library.visible else 0.
	app.scroll.cover(Rect2(0,top,content.size.x,content.size.y-top))
	app.catalog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func layout(view: Vector2):
	left.size = Vector2(clampf(roundf(360.+(view.x-1200.)*.08),326.,420.),view.y-20.)
	back.position = Vector2(left.size.x-MARGIN-46.,30)
	heading.size.x = left.size.x-MARGIN*2.-56.
	var span := left.size.x-MARGIN*2.
	var area := Rect2(MARGIN,96,span,left.size.y-120.)
	for group in [home,content]:
		group.position = area.position
		group.size = area.size
	for page in [preferences,expressions,scenes,custom_page]: page.cover(area)
	for group in [home,content,preferences,expressions,scenes,custom_page]: group.set_meta("x",group.position.x)
	# The rows lie as close as in the first Glass 05, the last one at the bottom.
	var count := home.get_child_count()
	var tall := minf(47.,floorf((area.size.y-36.-5.*count)/(count+1.)))
	var pace := minf(68.,(area.size.y-36.-tall)/count)
	for k in count-1: place(k,Rect2(0,k*pace,span,tall))
	place(count-1,Rect2(0,area.size.y-tall,span,tall))

func place(index: int, area: Rect2):
	var b := home.get_child(index) as Control
	b.position = area.position
	b.size = area.size
	b.set_meta("x",area.position.x)

func reveal():
	if entrance: entrance.kill()
	entrance = home.create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	for i in home.get_child_count():
		var b := home.get_child(i) as Control
		var x: float = b.get_meta("x")
		entrance.tween_property(b,"position:x",x,.24).from(x-14.).set_delay(.014*i)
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
	for b in [less,more,auto_size,hover_mode,click_mode]: b.queue_redraw()

# A heading and air around it hold a group together, nothing is drawn behind it.
func chapter(app, caption: String) -> VBoxContainer:
	var title: Label = app.label_for(settings,caption,17)
	UI.bold(title)
	title.custom_minimum_size.y = 24 if settings.get_child_count()==1 else 44
	title.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	var rows := Kit.column(8)
	settings.add_child(rows)
	return rows

func setup_settings(app):
	preferences.add_child(settings)
	var look := chapter(app,"Вигляд")
	Kit.toggle(look,"Кільце під моделлю",app.stage.visible,func(on):
		app.stage.visible = on
		app.save_interface())
	card_colour = Kit.toggle(look,"Кольорове тло персонажів",app.Palette.values.cards>.5,app.set_card_colour)
	card_colour.tooltip_text = "Без нього картки в каталозі стають прозорим склом"
	if app.has_method("set_adult_options"):
		Kit.toggle(look,"18+   Деталі фігури",app.adult_options,app.set_adult_options)
	if app.has_method("set_responsive_turns"):
		var moves := chapter(app,"Рух за рукою")
		var turns := Kit.Segments.new()
		moves.add_child(turns)
		turns.add("Динамічний",app.set_responsive_turns.bind(true),"Розворот залежить від темпу й опори")
		turns.add("Класичний",app.set_responsive_turns.bind(false),"Попередній варіант руху")
		turns.exclusive()
		turns.select(0 if app.responsive_turns else 1)
	var panels := chapter(app,"Панелі")
	app.label_for(panels,"Відкривати",15)
	var modes := Kit.Segments.new()
	panels.add_child(modes)
	hover_mode = modes.add("Наведенням",app.set_hover_mode.bind(true))
	click_mode = modes.add("Клацанням",app.set_hover_mode.bind(false))
	modes.exclusive()
	hide_toggle = Kit.toggle(panels,"Ховати автоматично",app.auto_hide,func(on):
		app.auto_hide = on
		app.save_interface())
	Kit.toggle(panels,"Реакція на курсор",app.responsive,func(on):
		app.responsive = on
		app.save_interface())
	var degrees: Label = app.label_for(panels,"Нахил   %d°" % roundi(rad_to_deg(app.inset)),15)
	var angle := Kit.Scale.new()
	angle.max_value = 30
	angle.value = roundi(rad_to_deg(app.inset))
	angle.home = 13.
	panels.add_child(angle)
	angle.value_changed.connect(func(v):
		app.inset = deg_to_rad(v)
		app.queue_settings()
		app.angled = false
		app.showcase = false
		degrees.text = "Нахил   %d°" % v)
	tilt = angle
	reaction = panels.get_child(panels.get_child_count()-3)
	var window := chapter(app,"Вікно")
	scale_text = app.label_for(window,"",15)
	var scales := Kit.Segments.new()
	window.add_child(scales)
	less = scales.add("−",app.step_scale.bind(-1),"Менше")
	auto_size = scales.add("Авто",app.set_scale_choice.bind(0),"За розміром екрана")
	more = scales.add("+",app.step_scale.bind(1),"Більше")
	less.toggle_mode = false
	more.toggle_mode = false
	full_toggle = Kit.toggle(window,"На весь екран",false,func(on):
		app.fullscreen_preference = on
		app.save_interface()
		app.get_window().mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED)
	demo_toggle = Kit.toggle(window,"Демонстрація 3D",false,func(on):
		app.showcase = on
		app.angled = false
		app.phase = 0.)
	var workshop := chapter(app,"Розробник")
	app.button(workshop,"Вигляд інтерфейсу   ·   F2",func(): app.developer.toggle(),"sliders").centered = true
