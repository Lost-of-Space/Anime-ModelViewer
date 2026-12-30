extends SceneTree
func _initialize(): run.call_deferred()
func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path="user://top_test.json"
	app.settings_path="user://top_test.cfg"
	ConfigFile.new().save(app.settings_path+".avatar.cfg")
	root.add_child(app)
	await create_timer(.4).timeout
	app.route(6)
	var e=app.creator
	e.change(4,"blouse")
	e.change(1,"base_layer")
	for i in 6:
		if i: app.switch_figure(i%5)
		await create_timer(.35).timeout
		assert(e.model_id==i%5)
		if i in [0,5]:
			assert(e.avatar.knot.visible and e.avatar.knot.mesh)
			if i==5: e.change(60,"torso")
			await create_timer(.15).timeout
		else:
			assert(e.guest_top.visible)
			e.guest_style(1)
			assert(not e.guest_top.visible)
			e.guest_style(1)
			var original = e.guest_top.mesh
			e.guest_style(3)
			assert(original!=e.guest_top.mesh)
			e.guest_style(3)
			e.guest_style(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/top%d.png"%i)
		app.yaw=1.35
		app.update_camera()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/side%d.png"%i)
		app.yaw=0.
		app.update_camera()
		print("figure ",i)
	print("TOP OK")
	quit()
