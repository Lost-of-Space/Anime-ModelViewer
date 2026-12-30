extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://catalog_test_%d.json" % OS.get_process_id()
	app.settings_path = "user://catalog_test_%d.cfg" % OS.get_process_id()
	root.add_child(app)
	await create_timer(.4).timeout
	app.auto_hide = false
	if not app.menu.visible_goal: app.toggle_menu()
	app.route(1)
	app.menu.catalog_entry.pressed.emit()
	var panel = app.catalog
	await create_timer(.9).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/catalog_screen.png")
	print(panel.count_label.text," ",panel.size," ",app.scroll.size)
	assert(panel.visible and not app.library.visible)
	assert(panel.rows.get_child_count() >= 55)
	panel.search.grab_focus()
	for key in [KEY_M,KEY_I,KEY_Y,KEY_A,KEY_B,KEY_I]:
		var event := InputEventKey.new()
		event.keycode = key
		event.unicode = key+32
		event.pressed = true
		root.push_input(event,true)
	await process_frame
	await process_frame
	print(panel.search.text, " ",panel.rows.get_child_count()," ",app.menu.visible_goal)
	assert(panel.search.text == "miyabi" and app.menu.visible_goal)
	assert(panel.rows.get_child_count() >= 1 and panel.rows.get_child_count()<5)
	panel.update_catalog()
	assert(panel.store.busy())
	panel.update_catalog()
	assert(not panel.store.busy())
	panel.local.button_pressed = true
	panel.rebuild()
	if FileAccess.file_exists(panel.store.path("25")):
		assert(panel.rows.get_child_count()>=1)
		assert(panel.store.valid_zip(panel.store.path("25")))
	app.route(-1)
	assert(app.library.visible and not panel.visible)
	print("Catalog test OK")
	quit()
