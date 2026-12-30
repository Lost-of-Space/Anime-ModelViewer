extends SceneTree
# Every glass control does its work with real mouse events.
var app

func _initialize():
	run.call_deferred()

func wait(seconds: float):
	await create_timer(seconds).timeout

func mouse(at: Vector2, button := MOUSE_BUTTON_LEFT, down := true, twice := false):
	var e := InputEventMouseButton.new()
	e.position = at
	e.button_index = button
	e.pressed = down
	e.double_click = twice
	e.factor = 1.
	root.push_input(e,true)
	if down and button in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]: mouse(at,button,false)

func move(at: Vector2, by := Vector2.ZERO, held := true):
	var e := InputEventMouseMotion.new()
	e.position = at
	e.relative = by
	if held: e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e,true)

func spot(c: Control, part := Vector2(.5,.5)) -> Vector2:
	return c.get_global_transform()*(c.size*part)

func click(c: Control, part := Vector2(.5,.5)):
	move(spot(c,part),Vector2.ZERO,false)
	mouse(spot(c,part))
	mouse(spot(c,part),MOUSE_BUTTON_LEFT,false)

# The part of a control one can see, in the space of its panel.
func seen(c: Control, panel: Control) -> Rect2:
	var back := panel.get_global_transform().affine_inverse()
	var area: Rect2 = back*c.get_global_transform()*Rect2(Vector2.ZERO,c.size)
	var above := c.get_parent()
	while above!=panel:
		if above is ScrollContainer: area = area.intersection(back*above.get_global_transform()*Rect2(Vector2.ZERO,above.size))
		above = above.get_parent()
	return area

func crowded(panel: Control, page: String) -> int:
	var found := []
	for c in panel.find_children("*","Control",true,false):
		if not c.is_visible_in_tree() or c.size.x<4.: continue
		var text: bool = c is Label and not c.text.is_empty()
		if not (c is BaseButton or c is Slider or c is LineEdit or text): continue
		var area := seen(c,panel)
		if area.size.x<2. or area.size.y<2.: continue
		found.append([c,area])
	var bad := 0
	for i in found.size():
		var a: Control = found[i][0]
		if not Rect2(Vector2.ZERO,panel.size).grow(1.).encloses(found[i][1]):
			print("OUTSIDE ",page," ",a.get("text")," ",found[i][1])
			bad += 1
		for j in range(i+1,found.size()):
			var b: Control = found[j][0]
			if a.is_ancestor_of(b) or b.is_ancestor_of(a): continue
			var common: Rect2 = found[i][1].intersection(found[j][1])
			if common.size.x>2. and common.size.y>2.:
				print("OVERLAP ",page," «",a.get("text"),"» «",b.get("text"),"» ",common)
				bad += 1
	return bad

func press(key: int):
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	root.push_input(e,true)

func pictured(fan) -> int:
	return fan.pictures.faces.size()

func start():
	app = preload("res://living/glass.tscn").instantiate()
	var id := OS.get_process_id()
	app.history_path = "user://controls_test_%d.json"%id
	app.settings_path = "user://controls_test_%d.cfg"%id
	root.add_child(app)
	app.open_on_hover = false
	await wait(.5)

func tidy():
	for f in [app.settings_path,app.history_path,app.settings_path+".avatar.cfg"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(f)
	quit()

func run():
	await start()
	root.size = Vector2i(1440,900)
	await wait(.2)
	if app.opened: app.toggle_panel()
	if not app.menu.visible_goal: app.toggle_menu()
	app.route(1)
	await wait(.7)
	# The stack of styles opens under a click. Pointing at a card only tries its style.
	var fan = app.style_fan
	app.set_style(2)
	await wait(1.5)
	assert(fan.visible and pictured(fan)==4)
	click(fan.cards[2])
	await wait(.7)
	assert(fan.opened and fan.open==1. and app.model_style==2)
	move(spot(fan.cards[1],Vector2(.3,.5)),Vector2.ZERO,false)
	await wait(.2)
	assert(fan.trying==1 and app.model_style==2 and app.lighting.look==1)
	move(Vector2(900,300),Vector2.ZERO,false)
	await wait(1.4)
	assert(not fan.opened and app.lighting.look==2)
	click(fan.cards[2])
	await wait(.7)
	click(fan.cards[3])
	assert(app.model_style==3 and app.lighting.look==3)
	move(Vector2(900,300),Vector2.ZERO,false)

	# The menu of the developer changes the look at once and keeps it.
	var Palette = app.Palette
	press(KEY_F2)
	await wait(.6)
	var menu = app.developer
	assert(menu.visible and menu.wanted and menu.position.x>app.menu.left.size.x)
	assert(crowded(menu,"developer")==0)
	menu.wear("Прозоре")
	assert(Palette.values.milk.a<.3 and Palette.worn()=="Прозоре")
	menu.pick("mint")
	menu.paint(.1,0)
	assert(absf(Palette.values.mint.h-.1)<.01 and Palette.worn()=="")
	for row in menu.rows:
		if row[2]=="Нахил": row[0].value = 20
	assert(is_equal_approx(app.inset,deg_to_rad(20.)))
	app.save_interface()
	var kept_look := ConfigFile.new()
	assert(kept_look.load(app.settings_path)==OK and kept_look.get_value("look","milk").is_equal_approx(Palette.values.milk))
	menu.wear("Концепт")
	# The colour of the cards is a choice of its own: kept in the settings, not touched by a look.
	assert(Palette.values.cards==1.)
	app.menu.card_colour.button_pressed = false
	menu.wear("Прозоре")
	assert(Palette.values.cards==0. and Palette.worn()=="Прозоре")
	app.save_interface()
	assert(kept_look.load(app.settings_path)==OK and kept_look.get_value("look","cards")==0.)
	app.menu.card_colour.button_pressed = true
	menu.wear("Концепт")
	app.menu.tilt.value = 13
	click(menu.close)
	await wait(.7)
	assert(not menu.visible and app.menu.visible_goal)

	# The list of the catalogue scrolls smoothly under the wheel, and by its bar.
	app.catalog.open()
	await wait(.3)
	var list = app.catalog.results
	for i in 3: mouse(spot(list),MOUSE_BUTTON_WHEEL_DOWN)
	await process_frame
	await process_frame
	var early: int = list.scroll_vertical
	await wait(.7)
	print("Wheel ",early," -> ",list.scroll_vertical)
	assert(early<list.scroll_vertical and list.stops.any(func(s): return absf(s-list.scroll_vertical)<2.))
	var bar: Vector2 = list.get_global_transform()*list.thumb().get_center()
	mouse(bar)
	move(bar+Vector2(0,120),Vector2(0,120))
	mouse(bar+Vector2(0,120),MOUSE_BUTTON_LEFT,false)
	await wait(.1)
	assert(list.scroll_vertical>900)
	# The rows that went over the edge do not lie in the way of what is above them.
	await wait(.6)
	click(app.catalog.kinds.cells[1])
	await wait(.2)
	assert(app.catalog.figures)
	click(app.catalog.kinds.cells[0])
	click(app.catalog.search)
	await process_frame
	assert(not app.catalog.figures and app.catalog.search.has_focus())
	app.catalog.search.release_focus()
	await wait(.4)

	# A tile opens the panel with the picture, Esc closes only that one.
	var tiles = list.get_child(0).get_children().filter(func(c): return seen(c,app.menu.left).size.y>100.)
	click(tiles[0])
	await wait(.6)
	var sheet = app.catalog.preview
	assert(sheet.wanted and sheet.id==tiles[0].look[0] and sheet.title.text!="" and tiles[0].picked)
	assert(sheet.position.x>app.menu.left.size.x and not sheet.main.text.is_empty())
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc,true)
	await wait(.7)
	assert(not sheet.visible and app.catalog.visible)
	click(tiles[1])
	await wait(.5)
	click(sheet.close)
	await wait(.7)
	assert(not sheet.visible and app.catalog.visible and app.menu.visible_goal)

	# Slider: drag, then back with a double click. The wheel turns the page, not the value.
	app.route(6)
	await wait(.5)
	var slider = app.creator.find_children("*","HSlider",true,false).filter(func(s): return s.is_visible_in_tree())[0]
	mouse(spot(slider))
	move(spot(slider,Vector2(.75,.5)),Vector2(60,0))
	mouse(spot(slider,Vector2(.75,.5)),MOUSE_BUTTON_LEFT,false)
	assert(slider.value>.4*slider.max_value)
	var kept: float = slider.value
	mouse(spot(slider),MOUSE_BUTTON_WHEEL_DOWN)
	assert(slider.value==kept)
	mouse(spot(slider),MOUSE_BUTTON_LEFT,true,true)
	mouse(spot(slider),MOUSE_BUTTON_LEFT,false)
	assert(slider.value==0.)

	# Every pose gets its picture, once.
	app.open_vivian(false)
	await wait(.5)
	app.toggle_menu()
	app.toggle_panel()
	app.show_page(true)
	var shot := [0]
	app.poses.pictures.taken.connect(func(_k,_p): shot[0] += 1)
	for i in 40:
		await wait(.25)
		if shot[0]==app.poses.ready_ones.size(): break
	await wait(.4)
	print("Pictures ",shot[0])
	assert(shot[0]==app.poses.ready_ones.size() and app.poses.ready_ones.values().all(func(b): return b.photo!=null))
	assert(app.poses.pictures.find_children("*","SubViewport",true,false).is_empty())
	app.toggle_panel()
	app.toggle_menu()

	# My character: beads, arrows in both directions, switches.
	app.route(6)
	await wait(.6)
	var editor = app.creator
	click(editor.controls.eyes.beads[3])
	assert(editor.values.eyes==3 and editor.controls.eyes.picked==3)
	click(editor.tabs["Одяг"])
	await wait(.3)
	click(editor.controls.blouse,Vector2(.95,.5))
	assert(editor.values.blouse==4)
	var arrow: float = (editor.controls.blouse.value_left()-10.)/editor.controls.blouse.size.x
	click(editor.controls.blouse,Vector2(arrow,.5))
	assert(editor.values.blouse==0)
	click(editor.controls.hide_top)
	assert(editor.values.hide_top==1 and not editor.controls.hide_top.button_pressed and not editor.controls.blouse.visible)
	click(editor.controls.hide_top)
	assert(editor.values.hide_top==0)
	var bad := 0
	for title in editor.tabs:
		editor.select_section(title)
		await wait(.06)
		bad += crowded(app.menu.left,"character "+title)
	assert(bad==0)

	# The question on the sheet: only the second button says yes.
	var said := [0]
	sheet = app.downloads.confirm
	for link in sheet.confirmed.get_connections(): sheet.confirmed.disconnect(link.callable)
	sheet.confirmed.connect(func(): said[0] += 1)
	sheet.dialog_text = "?"
	sheet.popup_centered()
	await wait(.2)
	click(sheet.no)
	assert(not sheet.visible and said[0]==0)
	sheet.popup_centered()
	await wait(.2)
	click(sheet.yes)
	assert(not sheet.visible and said[0]==1)
	print("Controls OK")
	tidy()
