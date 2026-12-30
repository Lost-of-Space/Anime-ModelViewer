extends VBoxContainer

const COLORS = {"outfit":["Колір основи",["Індиго","М'ята","Вишня","Графіт"]]}
const SCULPT_FIELDS = {"height":"Зріст","legs":"Довжина ніг","shoulders":"Плечі","arms":"Довжина рук","torso":"Об’єм торса","waist":"Талія","hips":"Таз","thighs":"Стегна","calves":"Литки","head":"Розмір голови"}
const BaseFem = preload("res://customizer/base_fem.gd")
const Shirt = preload("res://customizer/shirt.gd")
const Kit = preload("res://controls/kit.gd")
const Wardrobe = preload("res://customizer/wardrobe.gd")
const Hair = preload("res://customizer/hair.gd")
# The order in which the arrows go through the cuts. The saved numbers stay as they are.
const ORDER = {"blouse":[0,4,3,1],"bottom":[0,1,2]}
const TINTS = {"eyes":BaseFem.EYES,"dye":Hair.DYES,"top_color":Wardrobe.TOPS,"bottom_color":Wardrobe.BOTTOMS,"outfit":BaseFem.FABRIC}
var cfg := ConfigFile.new()
var fields: Dictionary
var colors: Dictionary
var options := VBoxContainer.new()
var avatar
var values := {}
var controls := {}
var captions := {}
var path: String
var timer := Timer.new()
var note: Label
const SECTIONS = {
	"Голова":["proportions","head","eyes","expression"],
	"Зачіска":["style_hair","dye","tips","hair","locks"],
	"Тулуб":["height","torso","waist","hips"],
	"Руки":["shoulders","arms","biceps"],
	"Ноги":["legs","thighs","calves"],
	"Одяг":["base_layer","hide_top","hide_bottom","blouse","bottom","top_color","bottom_color","outfit"],
	"Крій":["fasteners","shirt_length","sleeve_length","ease","swing","blouse_length","hem","flare"],
	"Груди":["bust_depth","bust_width","bust_level","bust_spacing","bust_curve"],
	"Сідниці":["seat_depth","seat_width","seat_level","seat_curve"]
}
const EXTRA = {
	"bust_width":"Ширина основи","bust_curve":"Повнота внизу / вгорі","seat_curve":"Повнота внизу / вгорі",
	"bust_depth":"Об’єм грудей","bust_level":"Висота грудей","bust_spacing":"Відстань між грудьми",
	"seat_depth":"Об’єм сідниць","seat_width":"Ширина сідниць","seat_level":"Висота сідниць"
}
var tabs := {}
var selected := "Голова"
var pending_save := false
var shirt_preset
const MODELS = ["Base Fem","Anime · 01","Anime · 02","Anime · 03","Anime · 04"]
var model_id := 0
var picker
var guest_menu := VBoxContainer.new()
var guest: Node3D
var guest_top
var guest_toggle
var guest_color
var guest_fit
const FITS = [0,65,-55]
var guest_pick := 0

func show_model(id: int):
	model_id=id
	picker.text=MODELS[id]
	options.visible=id==0
	guest_menu.visible=id!=0
	note.text="Статична модель без скелета" if id else "Зміни зберігаються автоматично"
	get_parent().scroll_vertical=0

func guest_style(action: int):
	if not is_instance_valid(guest_top): return
	var key := "figure%d"%model_id
	var palette := preload("res://customizer/wardrobe.gd").TOPS
	var color := int(cfg.get_value(key,"color",0))%palette.size()
	guest_top.visible=cfg.get_value(key,"visible",true)
	if action==1: guest_top.visible=not guest_top.visible
	if action==2: color=posmod(guest_pick,palette.size())
	guest_top.fabric.albedo_color=Color(palette[color])
	guest_top.sync_color()
	guest_toggle.set_pressed_no_signal(guest_top.visible)
	guest_color.visible=guest_top.visible
	guest_fit.visible=guest_top.visible
	var fit := posmod(int(cfg.get_value(key,"fit",0)),FITS.size())
	if action==3: fit=posmod(fit+guest_fit.way,FITS.size())
	if action==3 or (action==0 and fit!=0):
		guest_top.rebuild(null,null,FITS[fit])
	guest_fit.text=["Авто","Вільна","Приталена"][fit]
	cfg.set_value(key,"fit",fit)
	guest_color.pick(color,colors.top_color[1][color])
	cfg.set_value(key,"color",color)
	cfg.set_value(key,"visible",guest_top.visible)
	save()

func setup(app, file_path: String):
	path = file_path
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override("separation",12)
	cfg.load(path)
	model_id=clampi(int(cfg.get_value("editor","figure",0)),0,MODELS.size()-1)
	picker=Kit.Stepper.new("Модель")
	add_child(picker)
	picker.stepped.connect(func(way): app.switch_figure(posmod(model_id+way,MODELS.size())))
	add_child(guest_menu)
	guest_menu.add_theme_constant_override("separation",12)
	guest_toggle=Kit.toggle(guest_menu,"Топ",true,func(_on): guest_style(1))
	guest_color=Kit.Swatches.new("Колір",Wardrobe.TOPS,["Перлина","М'ята","Рожевий","Графіт","Білий"])
	guest_menu.add_child(guest_color)
	guest_color.chosen.connect(func(i):
		guest_pick=i
		guest_style(2))
	guest_fit=Kit.Stepper.new("Посадка")
	guest_menu.add_child(guest_fit)
	guest_fit.stepped.connect(func(_way): guest_style(3))
	add_child(options)
	options.add_theme_constant_override("separation",10)
	note = app.label_for(self,"Демо   /   Автозбереження",14)
	add_child(timer)
	timer.one_shot = true
	timer.timeout.connect(save)
	rebuild(app)
	show_model(model_id)

func section() -> String:
	return "BaseFem"

func rebuild(app):
	for child in options.get_children():
		options.remove_child(child)
		child.queue_free()
	controls.clear()
	captions.clear()
	tabs.clear()
	values.clear()
	fields = {"tips":"Довжина пасм","blouse_length":"Довжина блузки","hem":"Довжина низу","flare":"Ширина низу"}
	fields.merge({"shirt_length":"Довжина сорочки","sleeve_length":"Довжина рукавів","ease":"Вільність крою"})
	fields.merge(SCULPT_FIELDS)
	fields["biceps"] = "Об’єм рук"
	fields["swing"] = "Пружність тканини"
	if app.adult_options: fields.merge(EXTRA)
	colors = {
		"proportions":["Пропорції",["Стандартні","Дорослі"]],
		"base_layer":["Основа",["Комбінезон","Майка й шорти"]],
		"hide_top":["Верх",["Зняти","Одягнути"]],
		"hide_bottom":["Низ",["Зняти","Одягнути"]],
		"eyes":["Очі",["Аметист","Смарагд","Блакить","Бурштин","Карі","Сірі","Рубін"]],
		"style_hair":["Зачіска",["Хвіст із бантом","Каре","Хвилястий боб","Троянди","Без пасм"]],
		"dye":["Волосся",["Слива","Чорний","Каштан","Мед","Срібло","Рожевий"]],
		"expression":["Міміка",["Спокій","Усмішка","Радість","Подив","Злість","Сум"]],
		"blouse":["Крій верху",["Блузка з кантом","З оборкою","Без верху","Сорочка","Топ із вузлом"]],
		"fasteners":["Ґудзики",[]],
		"bottom":["Крій низу",["Плісе","Спідниця А-силуету","Штани","Без низу"]],
		"top_color":["Колір верху",["Перлина","М'ята","Рожевий","Графіт","Білий"]],
		"bottom_color":["Колір низу",["Індиго","Смарагд","Вишня","Графіт"]],
		"outfit":COLORS.outfit
	}
	note.text = "Зміни зберігаються автоматично"
	var row := Kit.Segments.new()
	options.add_child(row)
	var ordered := []
	for title in SECTIONS:
		var available := false
		for key in SECTIONS[title]:
			if key in colors or key in fields:
				ordered.append(key)
				available = true
		if not available: continue
		tabs[title] = row.add(title,select_section.bind(title))
	row.exclusive()
	shirt_preset = app.button(options,"Біла сорочка · довгий рукав",wear_white_shirt,"dress")
	shirt_preset.centered = true
	for key in ordered:
		if key in colors:
			controls[key] = make_choice(app,key)
			if key in ["blouse","bottom"]: controls[key].tooltip_text = "Тягни за край тканини лівою кнопкою миші"
			continue
		var slider := Kit.Scale.new()
		slider.min_value = -100
		slider.max_value = 100
		captions[key] = app.label_for(options,"",15)
		options.add_child(slider)
		slider.tooltip_text = "Подвійне клацання скидає параметр"
		controls[key] = slider
		slider.value_changed.connect(change.bind(key))
	for key in controls:
		var v = cfg.get_value(section(),key,0)
		values[key] = clampi(int(v),-100,100) if v is int else 0
		if key=="fasteners":
			values[key] = int(v)&Shirt.ALL if v is int else 0
			controls[key].tooltip_text = "Клацни окремий ґудзик на сорочці або перемкни всі тут"
		elif key in colors: values[key] = posmod(values[key],colors[key][1].size())
		refresh(key)
	# Migrate the old empty garment slots without changing saved cut IDs.
	for key in ["blouse","bottom"]:
		if values[key]==(2 if key=="blouse" else 3):
			values[key]=0
			var hide_key := "hide_top" if key=="blouse" else "hide_bottom"
			values[hide_key]=1
			refresh(key)
			refresh(hide_key)
	var pair = app.line(options,10)
	for b in [app.button(pair,"Цей розділ",reset_section,"reset"),app.button(pair,"Усе",reset,"reset")]: b.centered = true
	pair.get_child(0).tooltip_text = "Скинути розділ"
	pair.get_child(1).tooltip_text = "Скинути всі розділи"
	pair.get_child(1).size_flags_stretch_ratio = .6
	select_section(selected if selected in tabs else tabs.keys()[0])

# Colours are beads, clothes are switches, the rest is chosen with arrows.
func make_choice(app, key: String) -> Control:
	var caption: String = colors[key][0]
	if key in TINTS:
		var beads := Kit.Swatches.new(caption,TINTS[key],colors[key][1])
		options.add_child(beads)
		beads.chosen.connect(change.bind(key))
		return beads
	if key in ["hide_top","hide_bottom"]:
		return Kit.toggle(options,caption,true,func(on): change(0 if on else 1,key))
	if key=="fasteners":
		var b = app.button(options,"",cycle.bind(key))
		b.centered = true
		return b
	var stepper := Kit.Stepper.new(caption)
	options.add_child(stepper)
	stepper.stepped.connect(func(way): cycle(key,way))
	return stepper

func select_section(title: String):
	selected = title
	shirt_preset.visible = title=="Одяг"
	for key in tabs: tabs[key].set_pressed_no_signal(key==title)
	for key in controls:
		controls[key].visible = key in SECTIONS[title]
		if key in ["fasteners","shirt_length","sleeve_length","ease"]:
			controls[key].visible = title=="Крій" and (values.blouse==3 or (key=="ease" and values.blouse==4)) and not values.hide_top
		elif key=="blouse_length":
			controls[key].visible = title=="Крій" and values.blouse<2 and not values.hide_top
		elif key in ["hem","flare"]:
			controls[key].visible = title=="Крій" and values.bottom<2 and not values.hide_bottom
		elif key in ["blouse","top_color"]:
			controls[key].visible = title=="Одяг" and not values.hide_top
		elif key in ["bottom","bottom_color"]:
			controls[key].visible = title=="Одяг" and not values.hide_bottom
		if key in captions: captions[key].visible = controls[key].visible
	note.text = "ЛКМ за край тканини — потягнути" if title=="Одяг" else "Зміни зберігаються автоматично"
	if title=="Крій" and values.hide_top and (values.hide_bottom or values.bottom>=2):
		note.text = "Вибери блузку, сорочку чи спідницю в «Одяг»"
	get_parent().scroll_vertical = 0

func reset_section():
	for key in SECTIONS[selected]:
		if key in controls:
			values[key] = 0
			refresh(key)
	select_section(selected)
	apply_values()
	save()

func make_avatar() -> Node3D:
	var base := BaseFem.new()
	if not base.load_mesh():
		base.free()
		return null
	avatar = base
	return avatar

func is_current(holder) -> bool:
	return is_instance_valid(avatar) and avatar.get_parent() == holder

func apply_values():
	if is_instance_valid(avatar): avatar.adjust(values)

func has_open_buttons() -> bool:
	var count := Shirt.button_count(values.get("shirt_length",0))
	return (values.fasteners & ((1<<count)-1)) != 0

func refresh(key):
	if key in ["hide_top","hide_bottom"]:
		controls[key].set_pressed_no_signal(not values[key])
	elif key=="fasteners":
		controls[key].text = "Застебнути всі ґудзики" if has_open_buttons() else "Розстебнути всі ґудзики"
	elif key in fields:
		if key=="shirt_length" and values.has("fasteners"): refresh("fasteners")
		captions[key].text = "%s    %s" % [fields[key],"%+d" % values[key] if values[key] else "0"]
		controls[key].set_value_no_signal(values[key])
	elif key in TINTS: controls[key].pick(values[key],colors[key][1][values[key]])
	else: controls[key].text = colors[key][1][values[key]]

func change(value, key):
	values[key] = int(value)
	refresh(key)
	if key in ["blouse","bottom","hide_top","hide_bottom"]: select_section(selected)
	apply_values()
	pending_save = true
	timer.start(.3)

func wear_white_shirt():
	var preset := {"blouse":3,"hide_top":0,"top_color":4,"shirt_length":36,
		"sleeve_length":100,"ease":0,"fasteners":0,"swing":42}
	for key in preset:
		values[key] = preset[key]
		refresh(key)
	apply_values()
	select_section("Крій")
	save()

func cycle(key, way := 1):
	if key in ORDER:
		var order: Array = ORDER[key]
		change(order[posmod(maxi(0,order.find(values[key]))+way,order.size())],key)
		return
	if key=="fasteners":
		change(0 if has_open_buttons() else Shirt.ALL,key)
		return
	change(posmod(values[key]+way,colors[key][1].size()),key)

func reset():
	for key in controls:
		values[key] = 0
		refresh(key)
	select_section(selected)
	apply_values()
	save()

func save():
	pending_save = false
	timer.stop()
	cfg.set_value("editor","model","BaseFem")
	cfg.set_value("editor","figure",model_id)
	for key in values: cfg.set_value(section(),key,values[key])
	if cfg.save(path) != OK: note.text = "Не вдалося зберегти зміни"

func _exit_tree():
	if pending_save: save()
