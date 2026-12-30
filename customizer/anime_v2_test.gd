extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path="user://v2_test.json"
	app.settings_path="user://v2_test.cfg"
	ConfigFile.new().save(app.settings_path+".avatar.cfg")
	root.add_child(app)
	await create_timer(.4).timeout
	app.route(6)
	app.creator.change(4,"blouse")
	for id in range(5):
		if id: app.switch_figure(id)
		await create_timer(.25).timeout
		assert(app.lighting.available())
		for style in [1,2,3,0]:
			app.set_style(style)
			await create_timer(.09).timeout
			assert(app.model_style==style and app.lighting.enabled==(style!=0))
			if style==3:
				assert(app.lighting.surfaces.size()>0)
				for entry in app.lighting.surfaces: assert(entry[0].get_surface_override_material(entry[1])==entry[4])
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/v2%d%d.png"%[id,style])
		print("figure ",id)
	app.set_style(2)
	var key := InputEventKey.new()
	key.keycode=KEY_G
	key.pressed=true
	root.push_input(key,true)
	assert(app.model_style==3)
	app.route(3)
	if not app.menu.visible_goal: app.toggle_menu()
	await create_timer(.55).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/v2settings.png")
	app.queue_free()
	await process_frame
	var cfg=ConfigFile.new()
	assert(cfg.load("user://v2_test.cfg")==OK and cfg.get_value("character","style")==3)
	print("ANIME V2 OK")
	quit()
