extends Control

# A panel beside the catalogue: the whole character, the looks to choose from, and what
# one can do with the set of the chosen look.
const UI = preload("res://style.gd")
const Kit = preload("res://controls/kit.gd")
const Cell = preload("res://catalog/cell.gd")
const EDGE := 18.
var app
var store
var pictures
var person := []              # a row of people.gd
var which := 0
var id := ""                  # the set of the chosen look
var wanted := false           # it is open or opening
var shown := 0.
var speed := 0.
var place := Vector2.ZERO
var narrow := false           # no room beside the menu, it takes the page of the list
var art := TextureRect.new()
var mat := ShaderMaterial.new()
var title := Label.new()
var about := Label.new()
var caption := Label.new()
var version := Label.new()
var looks := Control.new()
var names: Array[Label] = []  # below the looks
var main: Kit.GlassButton
var folder: Kit.GlassButton
var close: Kit.GlassButton
var bar := Kit.Progress.new()
var words := Label.new()
var seen := 0.
var sharp := false

func setup(viewer, source, images):
	app = viewer
	store = source
	pictures = images
	hide()
	mat.shader = preload("res://catalog/cell.gdshader")
	art.material = mat
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mat.set_shader_parameter("ground",0.)
	mat.set_shader_parameter("radius",24.)
	mat.set_shader_parameter("bright",.5)
	mat.set_shader_parameter("deep",.52)
	add_child(art)
	for label in [title,about,version,caption,words]:
		add_child(label)
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_font_size_override("font_size",26 if label==title else (15 if label in [about,caption] else 14))
		label.add_theme_color_override("font_color",UI.INK if label==title else UI.MUTED)
	UI.bold(title)
	caption.text = "Образ"
	add_child(looks)
	folder = Kit.GlassButton.new()
	folder.text = "Показати в папці"
	folder.carved = true
	folder.pressed.connect(func(): app.downloads.reveal(id))
	add_child(folder)
	add_child(bar)
	main = app.button(self,"",act,"download",false,true)
	main.centered = true
	close = Kit.GlassButton.new()
	close.icon = UI.mark("close",18)
	close.carved = true
	close.pressed.connect(dismiss)
	add_child(close)
	close.tooltip_text = "Закрити   Esc"
	resized.connect(arrange)
	store.measured.connect(func(which_one): if wanted and which_one==id: refresh())
	store.finished.connect(func(ok, line):
		if wanted:
			refresh()
			if not ok: words.text = line)

func open(who: Array, look := 0):
	app.developer.away()
	if wanted and person==who:
		dismiss()
		return
	person = who
	wanted = true
	for child in looks.get_children():
		looks.remove_child(child)
		child.queue_free()
	names.clear()
	if who[1].size()>1:
		for i in who[1].size():
			var cell := Cell.new()
			cell.small = true
			cell.setup(who[1][i],who[1][i][1],"",FileAccess.file_exists(store.path(who[1][i][0])),pictures)
			cell.tooltip_text = who[1][i][1]
			cell.pressed.connect(choose.bind(i))
			looks.add_child(cell)
			var line := Label.new()
			line.text = who[1][i][1]
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			line.add_theme_font_size_override("font_size",13)
			line.mouse_filter = MOUSE_FILTER_IGNORE
			looks.add_child(line)
			names.append(line)
	choose(clampi(look,0,who[1].size()-1))
	show()
	app.place_preview()

func choose(index: int):
	which = index
	id = person[1][index][0]
	seen = 0.
	sharp = false
	mat.set_shader_parameter("art",0.)
	art.texture = preload("res://catalog/blank.gd").texture()
	for i in names.size():
		cells()[i].picked = i==index
		names[i].add_theme_color_override("font_color",UI.INK if i==index else UI.MUTED)
		if i==index: UI.bold(names[i])
		else: names[i].remove_theme_font_override("font")
	refresh()

func cells() -> Array:
	return looks.get_children().filter(func(child): return child is Cell)

func dismiss():
	wanted = false

func saved() -> bool:
	return FileAccess.file_exists(store.path(id))

func refresh():
	if not store.packs.has(id): return
	var pack: Dictionary = store.packs[id]
	title.text = person[0]
	title.tooltip_text = pack.title
	about.text = "Zenless Zone Zero"
	var bytes: int = store.size(id)
	version.text = "Версія "+pack.version+("  ·  "+store.megabytes(bytes) if bytes else "")
	store.ask_size(id)
	words.text = ""
	var here := saved()
	folder.visible = here
	bar.hide()
	main.icon = UI.icon("play" if here else "download",Color.WHITE)
	main.text = "Відкрити в сцені" if here else "Завантажити"
	main.disabled = false
	main.queue_redraw()
	for cell in cells():
		var now := FileAccess.file_exists(store.path(cell.look[0]))
		if now!=cell.saved:
			cell.saved = now
			cell.tick = UI.mark("check",Cell.TICK) if now else null
			cell.queue_redraw()
	arrange()

func act():
	if saved(): app.downloads.show_model(id)
	elif store.active==id: store.stop()
	elif not store.busy():
		store.download(id)
		refresh()

func arrange():
	if person.is_empty(): return
	var many := names.size()
	var wide := size.x>=500.
	var column: Rect2             # for everything that is not the picture
	var tile := Vector2(96.,124.)
	if wide:
		var part := roundf((size.x-EDGE*3.)*.632)
		art.position = Vector2(EDGE,EDGE)
		art.size = Vector2(part,size.y-EDGE*2.)
		column = Rect2(EDGE*2.+part,EDGE,size.x-EDGE*3.-part,size.y-EDGE*2.)
	else:
		tile = Vector2(60.,72.)
		var below := 62.+(tile.y+32. if many else 0.)+98.
		art.position = Vector2(EDGE,EDGE)
		art.size = Vector2(size.x-EDGE*2.,maxf(60.,size.y-EDGE*2.-below-10.))
		column = Rect2(EDGE,EDGE+art.size.y+10.,size.x-EDGE*2.,below)
	close.size = Vector2(38,38)
	# Beside the picture, or beside the name when the picture takes the whole width.
	close.position = Vector2(size.x-EDGE-34.,EDGE-6. if wide else column.position.y-5.)
	var x := column.position.x
	var y := column.position.y+(34. if wide else 0.)
	title.position = Vector2(x,y)
	title.size = Vector2(column.size.x-(0. if wide else 44.),36)
	# A long name gets a smaller print instead of being cut.
	var most := 26
	while most>17 and title.get_theme_font("font").get_string_size(title.text,HORIZONTAL_ALIGNMENT_LEFT,-1,most).x>title.size.x-2.: most -= 1
	title.add_theme_font_size_override("font_size",most)
	about.position = Vector2(x,y+36.)
	about.size = Vector2(column.size.x if wide else 134.,20)
	version.position = Vector2(x,y+59.) if wide else Vector2(x+140.,y+36.)
	version.size = Vector2(column.size.x-(0. if wide else 140.),20)
	y += 94. if wide else 62.
	caption.visible = many>0 and wide
	looks.visible = many>0
	if wide:
		caption.position = Vector2(x,y+14.)
		caption.size = Vector2(column.size.x,20)
		y += 42.
		tile *= minf(1.,(column.size.x-10.)*.5/tile.x)
	var columns := 2 if wide else maxi(1,floori((column.size.x+10.)/(tile.x+10.)))
	# In a low window the looks get smaller before they reach the buttons.
	var lines := ceili(float(many)/columns)
	if wide and lines: tile *= clampf(((column.end.y-108.-y)/lines-32.)/tile.y,.4,1.)
	var shown_cells := cells()
	for i in many:
		var at := Vector2((i%columns)*(tile.x+10.),(i/columns)*(tile.y+32.))
		shown_cells[i].position = at
		shown_cells[i].size = tile
		names[i].position = at+Vector2(-4.,tile.y+4.)
		names[i].size = Vector2(tile.x+8.,18.)
	looks.position = Vector2(x,y)
	looks.size = Vector2(column.size.x,tile.y)
	var low := column.end.y
	main.position = Vector2(x,low-46.)
	main.size = Vector2(column.size.x,46)
	folder.position = Vector2(x,low-46.-42.)
	folder.size = Vector2(column.size.x,34)
	bar.position = Vector2(x,low-44.-22.)
	bar.size = Vector2(column.size.x,8)
	words.position = Vector2(x,low-44.-46.)
	words.size = Vector2(column.size.x,20)
	aim()

# From head to foot. The face stands in the middle or a little beside it, where the rest
# of the figure needs the room.
func aim():
	var look: Array = person[1][which]
	Cell.aim(mat,look)
	mat.set_shader_parameter("extent",art.size)
	if look[2]=="": return
	var slim := art.size.x/maxf(1.,art.size.y)
	var span := .93 if slim<1. else .62
	mat.set_shader_parameter("span",span)
	mat.set_shader_parameter("focus",Vector2(lerpf(look[3],.5,.35),look[4]))
	mat.set_shader_parameter("place",Vector2(.5,clampf(look[4]/span,.17,.30)))

func _process(dt: float):
	if not visible: return
	var look: Array = person[1][which]
	if not sharp:
		# The small one is usually here already and fills in until the sharp one comes.
		var picture: Texture2D = pictures.fetch(look,true)
		sharp = picture!=null
		if not picture: picture = pictures.fetch(look)
		if picture and art.texture!=picture:
			art.texture = picture
			if seen==0.: seen = .001
	if seen>0. and seen<1.: seen = minf(1.,seen+dt*4.5)
	mat.set_shader_parameter("art",seen)
	if store.active==id:
		var total: int = store.request.get_body_size()
		var amount: int = store.request.get_downloaded_bytes()
		bar.show()
		bar.value = 100.*amount/total if total>0 else 0.
		words.text = "%d МБ з %d"%[amount/1048576,total/1048576] if total>0 else "З’єднання…"
		main.text = "Скасувати"
		main.icon = null
		main.queue_redraw()
	elif store.busy() and not saved():
		main.disabled = true
		words.text = "Триває інше завантаження" if store.active!="" else "Оновлюється список"
		main.queue_redraw()
	elif main.disabled: refresh()
