extends VBoxContainer

const Portrait = preload("res://catalog/portrait.gd")
const Banners = preload("res://catalog/banners.gd")
const Archive = preload("res://catalog/archive.gd")
const Reader = preload("res://catalog/pmx.gd")
const UI = preload("res://style.gd")
var app
var store
var variants := {}
var chosen := ConfigFile.new()
var config: String
var cards := {}
var images := {}
var queue := []
var fetching := ""
var http := HTTPRequest.new()
var confirm := preload("res://controls/sheet.gd").new()
var removing := ""
var worker := Thread.new()
var scanning := ""
var jobs := []

func setup(viewer, source):
	app = viewer
	store = source
	config = store.folder+"/skins.cfg"
	chosen.load(config)
	add_theme_constant_override("separation",10)
	add_child(http)
	http.use_threads = true
	http.body_size_limit = 8388608
	http.timeout = 16.
	http.max_redirects = 0
	http.request_completed.connect(received)
	confirm.title = "Видалити набір?"
	confirm.ok_button_text = "У кошик"
	confirm.cancel_button_text = "Скасувати"
	confirm.confirmed.connect(remove_pack)
	store.finished.connect(func(_ok,_msg):
		if app.library.is_visible_in_tree(): rebuild())
	set_process(false)

func rebuild():
	for child in get_children():
		if child is Portrait:
			remove_child(child)
			child.queue_free()
	cards.clear()
	queue.clear()
	jobs.clear()
	for id in store.list_ids():
		if not FileAccess.file_exists(store.path(id)): continue
		var active: bool = app.model!=null and app.model.get_meta("catalog_id","")==id
		var tile = make_card(id,store.packs[id].title.trim_suffix(" + костюм"),active,open_card.bind(id),ask.bind(id))
		var actions = tile.actions
		if variants.has(id): controls(id)
		else:
			hint(actions,"Завантаження…")
			if scanning!=id: jobs.append(id)
	if app.presets.has("Vivian"):
		var active: bool = app.rig!=null and app.rig.has_meta("brow_shapes")
		var builtin = make_card("builtin","Vivian",active,app.open_vivian,Callable())
		hint(builtin.actions,"Відкрити  →")
	visible = not cards.is_empty()
	if scanning=="" and not jobs.is_empty(): next_scan()
	if fetching=="": next_image()

func make_card(id, caption, active, open, remove):
	var tile := Portrait.new()
	add_child(tile)
	tile.setup(id,caption,active,open,remove)
	tile.tooltip_text = "Відкрити · "+caption
	cards[id] = [tile,tile.actions]
	var key: String = "38" if id=="builtin" else id
	if images.has(key): tile.picture(images[key])
	elif Banners.URL.has(key) and fetching!=key and key not in queue: queue.append(key)
	return tile

func open_card(id):
	if not variants.has(id): return
	if variants[id].is_empty(): reveal(id)
	else: show_model(id)

func hint(actions, caption):
	var text = app.label_for(actions,caption,14,Color("e5f3ff"))
	text.mouse_filter = MOUSE_FILTER_IGNORE

func mark_current():
	var current: String = app.model.get_meta("catalog_id","")
	if app.rig and app.rig.has_meta("brow_shapes"): current = "builtin"
	for id in cards: cards[id][0].mark(id==current)

func next_scan():
	if jobs.is_empty(): return
	scanning = jobs.pop_front()
	var path: String = store.path(scanning)
	worker.start(func():
		var reader := Archive.new()
		reader.read(path)
		return reader.variants)
	set_process(true)

func _process(_dt):
	if worker.is_alive(): return
	set_process(false)
	variants[scanning] = worker.wait_to_finish()
	if cards.has(scanning): controls(scanning)
	scanning = ""
	next_scan()

func _exit_tree():
	if worker.is_started(): worker.wait_to_finish()

func controls(id):
	var actions = cards[id][1]
	for child in actions.get_children():
		actions.remove_child(child)
		child.queue_free()
	var options: Array = variants[id]
	if options.size()>1:
		var skins := OptionButton.new()
		skins.custom_minimum_size.y = 31
		skins.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		skins.add_theme_font_size_override("font_size",13)
		for state in ["normal","pressed","hover","focus","hover_pressed"]:
			var tint := Color("ffffff26") if state=="normal" else Color("ffffff50")
			skins.add_theme_stylebox_override(state,UI.box(tint,12,Color("ffffff77"),9))
			skins.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",Color.WHITE)
		skins.fit_to_longest_item = false
		actions.add_child(skins)
		for i in options.size():
			var caption := "Базовий костюм" if i==0 and not options[i].skin else "Варіант %d"%(i+1)
			if options[i].skin: caption = "Альтернативний" if options.size()==2 and i==1 else "Костюм %d"%(i+1)
			skins.add_item(caption)
			skins.set_item_tooltip(i,options[i].path.get_file())
			if options[i].path==chosen.get_value("skins",id,""): skins.select(i)
		skins.item_selected.connect(func(i): show_model(id,options[i].path))
	else:
		hint(actions,"Показати ZIP  →" if options.is_empty() else "Відкрити  →")

func reveal(id):
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(store.path(id)))

func ask(id):
	removing = id
	confirm.dialog_text = "Перемістити «"+store.packs[id].title+"» у кошик?\nЗ архівом буде видалено всі його костюми."
	confirm.popup_centered()

func remove_pack():
	var id := removing
	if not cards.has(id): return
	var path: String = store.path(id)
	if OS.move_to_trash(ProjectSettings.globalize_path(path))!=OK:
		app.status.text = "Не вдалося перемістити архів у кошик"
		return
	if app.model and app.model.get_meta("catalog_id","")==id:
		app.open_vivian()
	app.recent.erase(path)
	app.save_history()
	if chosen.has_section_key("skins",id):
		chosen.erase_section_key("skins",id)
		chosen.save(config)
	variants.erase(id)
	rebuild()

func show_model(id: String, selected := ""):
	var path: String = store.path(id)
	if not variants.has(id):
		var scan := Archive.new()
		scan.read(path)
		variants[id] = scan.variants
	if variants[id].is_empty():
		app.status.text = "У наборі не знайдено моделі PMX"
		return
	if selected=="": selected = chosen.get_value("skins",id,variants[id][0].path)
	var reader := Archive.new()
	reader.read(path,selected)
	var scene := Reader.new().parse(reader.files,selected.split("|")[-1])
	if not scene:
		app.status.text = "Не вдалося відкрити PMX"
		if cards.has(id): controls(id)
		return
	if app.install(scene,store.packs[id].title.trim_suffix(" + костюм")+"   /   Zenless Zone Zero"):
		app.model.set_meta("catalog_id",id)
		chosen.set_value("skins",id,selected)
		chosen.save(config)
		app.remember(path)

func next_image():
	while not queue.is_empty():
		var id: String = queue.pop_front()
		var file := "user://ZZZ/banner-"+id+".png"
		if FileAccess.file_exists(file) and display(id,FileAccess.get_file_as_bytes(file)): continue
		if http.request(Banners.URL[id],store.HEADERS)==OK:
			fetching = id
			return

func display(id, data) -> bool:
	var img := Image.new()
	if img.load_png_from_buffer(data)!=OK: return false
	img.generate_mipmaps()
	images[id] = ImageTexture.create_from_image(img)
	if cards.has(id): cards[id][0].picture(images[id])
	if id=="38" and cards.has("builtin"): cards["builtin"][0].picture(images[id])
	return true

func received(result,code,_headers,data):
	if result==HTTPRequest.RESULT_SUCCESS and code==200 and display(fetching,data):
		var f := FileAccess.open("user://ZZZ/banner-"+fetching+".png",FileAccess.WRITE)
		if f: f.store_buffer(data)
	fetching = ""
	next_image()
