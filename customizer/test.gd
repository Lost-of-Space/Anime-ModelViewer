extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://test_avatar.json"
	app.settings_path = "user://test_avatar.cfg"
	root.add_child(app)
	await create_timer(.3).timeout
	app.route(6)
	await create_timer(.45).timeout
	app.set_adult_options(true)
	var editor = app.creator
	var rig = editor.avatar.skeleton
	var cloth = editor.avatar.wardrobe
	editor.reset()
	assert(app.body and rig.get_bone_count()==59)
	for variant in 8:
		editor.reset()
		editor.change(variant%2,"blouse")
		editor.change(variant%4,"bottom")
		if variant in [3,4]:
			for key in editor.fields: editor.change(100 if variant==3 else -100,key)
		if variant>=5:
			editor.change(2,"blouse")
			editor.change(3,"bottom")
			editor.change((variant-6)*100,"bust_depth")
		for a in [0,90,180]:
			app.yaw = deg_to_rad(a)
			app.update_camera()
			await create_timer(.15).timeout
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/cloth%d-%d.png"%[variant,a])
	editor.reset()
	app.yaw = 0.
	app.update_camera()
	await create_timer(.3).timeout
	for id in [0,3]:
		var part = cloth.parts[id]
		var pixel = app.camera.unproject_position(cloth.to_global(part.vertices[cloth.V*cloth.STRIDE+cloth.U/2]))
		var event := InputEventMouseButton.new()
		event.position = pixel
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		app._unhandled_input(event)
		assert(cloth.held and cloth.picked==part)
		var drag := InputEventMouseMotion.new()
		drag.position = pixel+Vector2(17,-76)
		app._input(drag)
		await create_timer(.18).timeout
		assert(cloth.pull.y>.06)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/lift%d.png"%id)
		event.pressed = false
		app._input(event)
		await create_timer(.58).timeout
		assert(cloth.pull.length()<.002)
	for id in [1,4]:
		editor.change(2,"bottom")
		await create_timer(.06).timeout
		var part = cloth.parts[id]
		var pixel = app.camera.unproject_position(cloth.to_global(part.vertices[cloth.V*cloth.STRIDE+cloth.U/2]))
		assert(cloth.grab(app.camera,pixel))
		assert(cloth.picked==part)
		cloth.drag(app.camera,pixel+Vector2(0,-38))
		await create_timer(.18).timeout
		assert(cloth.pull.y>.04)
		cloth.release()
		await create_timer(.55).timeout
	editor.reset()
	var wrist := int(app.body.arms[0].z)
	var start: Vector3 = app.body.at(wrist)
	var pixel: Vector2 = app.camera.unproject_position(start)
	var wrist_click := InputEventMouseButton.new()
	wrist_click.position = pixel
	wrist_click.button_index = MOUSE_BUTTON_LEFT
	wrist_click.pressed = true
	app._unhandled_input(wrist_click)
	assert(app.body.held and not cloth.held)
	for frame in 24:
		app.body.pointer = pixel + Vector2(75,-105)*(frame+1)/24.
		await process_frame
	assert(app.body.at(wrist).y > start.y+.05)
	app.body.release()
	print("CLOTHING AND HAND OK")
	quit()
