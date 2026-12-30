extends Control

# The menu of the developer: everything the look of the interface depends on, in one
# small panel. What is changed here is seen at once, it is kept with the other settings.
const UI = preload("res://style.gd")
const Kit = preload("res://controls/kit.gd")
const Palette = preload("res://controls/palette.gd")
const EDGE := 20.
const TINTS := [["Панелі","milk"],["Акцент","mint"],["Кнопка","night"],["Світіння","halo"]]
var app
var place := Vector2.ZERO
var narrow := false
var wanted := false
var shown := 0.
var speed := 0.
var title := Label.new()
var close: Kit.GlassButton
var list := Kit.Scroll.new()
var column := Kit.column(8)
var sets := Kit.Segments.new()
var tints := Kit.Segments.new()
var tone := "milk"            # the colour the four sliders belong to
var hsv := [0.,0.,0.]         # kept here, a grey colour does not remember its hue
var rows := []                # [slider, label, caption, reads, unit]
var switches := []            # [button, the button of the settings it stands for]
var reset: Kit.GlassButton
var copy: Kit.GlassButton

func setup(viewer):
	app = viewer
	hide()
	add_child(title)
	title.text = "Меню розробника"
	title.add_theme_font_size_override("font_size",22)
	title.add_theme_color_override("font_color",UI.INK)
	UI.bold(title)
	close = Kit.GlassButton.new()
	close.icon = UI.mark("close",18)
	close.carved = true
	close.tooltip_text = "Закрити   Esc"
	close.pressed.connect(dismiss)
	add_child(close)
	add_child(list)
	list.add_child(column)
	part("Готові вигляди")
	column.add_child(sets)
	for key in Palette.SETS: sets.add(key,wear.bind(key))
	sets.exclusive()
	part("Колір")
	column.add_child(tints)
	for row in TINTS: tints.add(row[0],pick.bind(row[1]))
	tints.exclusive()
	tints.select(0)
	for i in 3: dial(["Відтінок","Насиченість","Яскравість"][i],0.,1.,360. if i==0 else 100.,"°" if i==0 else "%",func(): return hsv[i],paint.bind(i),NAN)
	dial("Щільність",0.,1.,100.,"%",func(): return Palette.values[tone].a,func(v):
		var c: Color = Palette.values[tone]
		change(tone,Color(c.r,c.g,c.b,v)),NAN)
	part("Скло")
	dial("Розмиття фону",0.,1.,100.,"%",func(): return app.blur_slider.value,func(v): app.blur_slider.value = v,app.CLEAR_BLUR)
	dial("Заломлення",0.,2.,100.,"%",func(): return app.bend_slider.value,func(v): app.bend_slider.value = v,1.)
	value_scale("Відблиски","shine",2.)
	value_scale("Райдужний край","rainbow",3.)
	same_as("Кольорове тло персонажів",app.menu.card_colour,func(on): app.menu.card_colour.button_pressed = on)
	part("Світло й глибина")
	dial("Напрям світла",-180.,180.,1.,"°",func(): return rad_to_deg(wrapf(app.lamp_goal,-PI,PI)),func(v):
		app.lamp_goal = deg_to_rad(v)
		app.queue_settings(),0.)
	value_scale("Тіні","shade",2.)
	value_scale("Висота кнопок","lift",1.3)
	value_scale("Глибина різьблення","carve",2.)
	part("Панелі")
	dial("Нахил",0.,30.,1.,"°",func(): return app.menu.tilt.value,func(v): app.menu.tilt.value = v,13.)
	same_as("Відкривати наведенням",app.menu.hover_mode,func(on): app.set_hover_mode(on))
	same_as("Ховати автоматично",app.menu.hide_toggle,func(on): app.menu.hide_toggle.button_pressed = on)
	same_as("Реакція на курсор",app.menu.reaction,func(on): app.menu.reaction.button_pressed = on)
	dial("Масштаб інтерфейсу",80.,250.,1.,"%",func(): return roundf(app.ui_scale*100.),func(_v): pass,NAN)
	var size_row: HSlider = rows.back()[0]
	size_row.step = 10.
	# Resizing under the pointer would drag the slider away from it.
	size_row.drag_ended.connect(func(_c): app.set_scale_choice(int(size_row.value)))
	reset = app.button(self,"Скинути",func():
		app.blur_slider.value = app.CLEAR_BLUR
		wear(Palette.SETS.keys()[0]),"reset")
	reset.tooltip_text = "Повернути прозорі панелі з розмиттям, стандартні кольори, світло й глибину"
	copy = app.button(self,"Копіювати",func():
		DisplayServer.clipboard_set(Palette.as_text())
		app.show_notice("Налаштування скопійовано"),"copy")
	copy.tooltip_text = "Скопіювати значення як текст"
	for b in [reset,copy]: b.centered = true
	resized.connect(arrange)
	pick("milk")

func part(caption: String):
	var label: Label = app.label_for(column,caption,16)
	UI.bold(label)
	label.custom_minimum_size.y = 24 if column.get_child_count()==1 else 38
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

# A slider with its name and value above it. `shows` turns the value into the unit.
func dial(caption: String, from: float, to: float, shows: float, unit: String, reads: Callable, writes: Callable, home: float):
	var box := Kit.column(0)
	box.set_meta("one_piece",true)
	column.add_child(box)
	var label: Label = app.label_for(box,caption,14)
	var slider := Kit.Scale.new()
	slider.min_value = from
	slider.max_value = to
	slider.step = 1./shows if shows>1. else 1.
	slider.resets = not is_nan(home)
	if slider.resets: slider.home = home
	box.add_child(slider)
	slider.value_changed.connect(func(v): writes.call(v))
	rows.append([slider,label,caption,reads,shows,unit])

func value_scale(caption: String, key: String, most: float):
	dial(caption,0.,most,100.,"%",func(): return Palette.values[key],change.bind(key,true),Palette.START[key])

func same_as(caption: String, other: BaseButton, writes: Callable):
	switches.append([Kit.toggle(column,caption,other.button_pressed,writes),other])

func change(a, b, turned := false):
	# From a slider the value comes first.
	if turned: Palette.change(b,a)
	else: Palette.change(a,b)
	app.queue_settings()

func wear(key: String):
	Palette.wear(key)
	app.queue_settings()
	pick(tone)

func pick(key: String):
	tone = key
	var c: Color = Palette.values[key]
	hsv = [c.h if c.s>.001 else hsv[0],c.s,c.v]

func paint(v: float, which: int):
	hsv[which] = v
	change(tone,Color.from_hsv(minf(hsv[0],.9999),hsv[1],hsv[2],Palette.values[tone].a))

func toggle():
	if wanted:
		dismiss()
		return
	wanted = true
	pick(tone)
	show()
	app.place_preview()

func dismiss():
	wanted = false

# At once, another panel needs the place.
func away():
	wanted = false
	shown = 0.
	speed = 0.
	hide()

func _process(_dt: float):
	if not visible: return
	for row in rows:
		var now: float = row[3].call()
		if not row[0].holding and not is_equal_approx(row[0].value,now): row[0].set_value_no_signal(now)
		var line := "%s   %d%s"%[row[2],roundi(row[0].value*row[4]),row[5]]
		if row[1].text!=line: row[1].text = line
	for pair in switches:
		if pair[0].button_pressed!=pair[1].button_pressed: pair[0].set_pressed_no_signal(pair[1].button_pressed)
	var which := Palette.SETS.keys().find(Palette.worn())
	for i in sets.cells.size(): sets.cells[i].set_pressed_no_signal(i==which)

func arrange():
	title.position = Vector2(EDGE+2.,EDGE-4.)
	title.size = Vector2(size.x-EDGE*2.-44.,32.)
	close.size = Vector2(38,38)
	close.position = Vector2(size.x-EDGE-36.,EDGE-8.)
	list.cover(Rect2(EDGE,EDGE+42.,size.x-EDGE*2.-14.,size.y-EDGE*2.-42.-56.))
	var half := floorf((size.x-EDGE*2.-10.)*.5)
	reset.position = Vector2(EDGE,size.y-EDGE-42.)
	copy.position = Vector2(EDGE+half+10.,size.y-EDGE-42.)
	for b in [reset,copy]: b.size = Vector2(half,42.)
