extends VBoxContainer

const UI = preload("res://style.gd")
const Kit = preload("res://controls/kit.gd")
const Cell = preload("res://catalog/cell.gd")
var store := preload("res://catalog/store.gd").new()
var pictures := preload("res://catalog/pictures.gd").new()
var preview := preload("res://catalog/preview.gd").new()
var app
var search := LineEdit.new()
var rows := Kit.grid(2)
var results := Kit.Scroll.new()
var well := Control.new()
var info: Label
var count_label: Label
var refresh: BaseButton
var progress := Kit.Progress.new()
var local: BaseButton
var kinds := Kit.Segments.new()
var figures := false
const People = preload("res://catalog/people.gd")

func setup(viewer):
	app = viewer
	visible = false
	add_theme_constant_override("separation",12)
	app.menu.content.add_child(self)
	if not store.get_parent(): add_child(store)
	add_child(pictures)
	pictures.setup(store)
	preview.setup(app,store,pictures)
	var top = app.line(self,10)
	search.placeholder_text = "Ім’я або версія"
	search.clear_button_enabled = true
	search.size_flags_horizontal = SIZE_EXPAND_FILL
	Kit.Look.field(search)
	top.add_child(search)
	search.text_changed.connect(func(_s): rebuild())
	search.text_submitted.connect(func(_s): search.release_focus())
	refresh = app.button(top,"",update_catalog,"refresh")
	refresh.tooltip_text = "Оновити список"
	var files = app.button(top,"",show_folder,"folder")
	files.tooltip_text = "Відкрити теку із завантаженим"
	for b in [refresh,files]:
		b.size_flags_horizontal = SIZE_SHRINK_END
		b.custom_minimum_size.x = 44
	var filter := Kit.Segments.new()
	add_child(filter)
	filter.add("Усі",rebuild)
	local = filter.add("Завантажені",rebuild)
	filter.exclusive()
	filter.select(0)
	info = app.label_for(self,"",13,UI.MUTED)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.hide()
	progress.hide()
	add_child(progress)
	var line = app.line(self,10)
	count_label = app.label_for(line,"",13,UI.MUTED)
	count_label.size_flags_horizontal = SIZE_EXPAND_FILL
	count_label.size_flags_vertical = SIZE_SHRINK_CENTER
	line.add_child(kinds)
	kinds.size_flags_horizontal = SIZE_SHRINK_END
	kinds.custom_minimum_size.x = 172
	kinds.add("Портрет",choose_kind.bind(false),"Персонаж у рамці плитки")
	kinds.add("Фігура",choose_kind.bind(true),"Персонаж виходить за рамку")
	kinds.exclusive()
	# The list reaches past its place, there its bar is.
	add_child(well)
	well.size_flags_vertical = SIZE_EXPAND_FILL
	well.custom_minimum_size.y = 80
	well.mouse_filter = MOUSE_FILTER_IGNORE
	well.add_child(results)
	well.resized.connect(func():
		results.cover(Rect2(Vector2.ZERO,well.size))
		fit_rows())
	results.add_child(rows)
	store.changed.connect(update_status)
	store.finished.connect(done)

func open():
	app.library.hide()
	app.menu.heading.text = "Каталог ZZZ"
	show()
	rebuild()

func show_folder():
	OS.shell_open(ProjectSettings.globalize_path(store.folder))

func update_catalog():
	if store.busy(): store.stop()
	else: store.refresh()

func choose_kind(on: bool):
	show_figures(on)
	app.save_interface()

func show_figures(on: bool, now := false):
	figures = on
	kinds.select(int(on))
	for cell in rows.get_children():
		if cell is Cell:
			cell.figures = on
			if now: cell.raised = float(on)

# Whole rows fill the page.
func fit_rows():
	var gap := 10.
	var tall := well.size.y
	var count := maxi(1,roundi((tall+gap)/(194.+gap)))
	for cell in rows.get_children():
		if cell is Cell: cell.custom_minimum_size.y = floorf((tall+gap)/count-gap)

# The characters, and after them the sets nobody has sorted yet.
func people() -> Array:
	var all := People.LIST.duplicate()
	var sorted := {}
	for who in all:
		for look in who[1]: sorted[look[0]] = true
	for id in store.list_ids():
		if not sorted.has(id): all.append([store.packs[id].title,[[id,"","",0.,0.,0.,"7f8ca0"]]])
	all.sort_custom(func(a,b): return a[0].naturalnocasecmp_to(b[0])<0)
	return all

func rebuild():
	results.scroll_vertical = 0
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	var query := search.text.strip_edges().to_lower()
	for who in people():
		var looks: Array = who[1].filter(func(look): return store.packs.has(look[0]))
		if looks.is_empty(): continue
		var here := looks.filter(func(look): return FileAccess.file_exists(store.path(look[0])))
		if local.button_pressed and here.is_empty(): continue
		var names: String = who[0]
		for look in looks: names += " "+look[1]+" "+store.packs[look[0]].title+" "+store.packs[look[0]].version
		if query!="" and not names.to_lower().contains(query): continue
		var cell := Cell.new()
		cell.setup(looks[0],who[0],"%d %s"%[looks.size(),"образи" if looks.size()<5 else "образів"] if looks.size()>1 else "",not here.is_empty(),pictures)
		cell.figures = figures
		cell.raised = float(figures)
		cell.pressed.connect(preview.open.bind([who[0],looks]))
		rows.add_child(cell)
	fit_rows()
	count_label.text = "Персонажів: %d"%rows.get_child_count()
	if not rows.get_child_count(): app.label_for(rows,"Нічого не знайдено",14)

func update_status():
	refresh.tooltip_text = "Скасувати"
	info.show()
	progress.show()
	if store.current!="":
		info.text = "Перевірка Bilibili · ZZZ "+store.current
		progress.value = 100.*(store.Source.PAGES.size()-store.pending.size()-1)/store.Source.PAGES.size()
	else: progress.value = 0

func _process(_dt):
	for cell in rows.get_children():
		if cell is Cell: cell.picked = preview.wanted and cell.caption==preview.person[0]
	if store.active=="": return
	var total: int = store.request.get_body_size()
	var amount: int = store.request.get_downloaded_bytes()
	progress.value = 100.*amount/total if total>0 else 0.
	info.text = store.packs[store.active].title+" · "+("%d%%"%progress.value if total>0 else "%.1f МБ"%(amount/1048576.))

func done(ok: bool, message: String):
	refresh.tooltip_text = "Оновити список"
	progress.hide()
	info.text = message
	if visible:
		var offset := results.scroll_vertical
		rebuild()
		results.set_deferred("scroll_vertical",offset)
	if ok: get_tree().create_timer(4.).timeout.connect(func(): info.visible = store.busy())
