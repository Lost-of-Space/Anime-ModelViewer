extends "res://controls/test.gd"
# Nothing overlaps or leaves the panel, on any page and at any size of the window.

func pages() -> int:
	var bad := 0
	if app.opened: app.toggle_panel()
	if not app.menu.visible_goal: app.toggle_menu()
	await wait(.45)
	for which in [-1,1,2,3,4,5,6]:
		app.route(which)
		await wait(.26)
		bad += crowded(app.menu.left,"page %d"%which)
		if which==1:
			app.catalog.open()
			await wait(.1)
			bad += crowded(app.menu.left,"catalogue")
			var sheet = app.catalog.preview
			var people: Array = app.catalog.people()
			# The one with most looks needs most room.
			people.sort_custom(func(a,b): return a[1].size()>b[1].size())
			sheet.open(people[0])
			await wait(.5)
			bad += crowded(sheet,"preview")
			if not Rect2(Vector2.ZERO,root.get_visible_rect().size).encloses(Rect2(sheet.position,sheet.size)):
				print("OUTSIDE the window ",sheet.position,sheet.size)
				bad += 1
			sheet.dismiss()
			await wait(.7)
			assert(not sheet.visible and app.menu.content.visible)
	app.route(-1)
	app.developer.toggle()
	await wait(.6)
	bad += crowded(app.developer,"developer")
	if not Rect2(Vector2.ZERO,root.get_visible_rect().size).encloses(Rect2(app.developer.position,app.developer.size)):
		print("OUTSIDE the window, developer ",app.developer.position,app.developer.size)
		bad += 1
	app.developer.away()
	if app.menu.visible_goal: app.toggle_menu()
	app.toggle_panel()
	for posing in [false,true]:
		app.show_page(posing)
		await wait(.3)
		bad += crowded(app.card,"poses" if posing else "camera")
	return bad

func run():
	await start()
	var bad := 0
	for view in [Vector2i(1440,900),Vector2i(800,560),Vector2i(640,470),Vector2i(1920,1000)]:
		root.size = view
		await wait(.2)
		var here: int = await pages()
		print("Crowded at ",view,": ",here)
		bad += here
	assert(bad==0)
	print("Layout OK")
	tidy()
