extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path="user://shirt_test.json"
	app.settings_path="user://shirt_test.cfg"
	root.add_child(app)
	await create_timer(.35).timeout
	app.route(6)
	await create_timer(.4).timeout
	var e = app.creator
	var cloth = e.avatar.wardrobe
	var shirt = cloth.shirt
	e.reset()
	e.select_section("Одяг")
	e.change(3,"blouse")
	app.camera.fov=27
	for i in 6:
		var size = [-100,0,100,100,60,80][i]
		e.change(size,"shirt_length")
		e.change(size,"sleeve_length")
		e.change([0,3,1023,0,7,0][i],"fasteners")
		await create_timer(.38).timeout
		print("Cut ",size," rows ",cloth.parts[0].rows," sleeve ",cloth.parts[1].rows," buttons ",shirt.count)
		assert(absf(shirt.length/cloth.parts[0].rows-.012)<.0006)
		var pos: Vector3 = cloth.to_global(cloth.pose("UpperChest").origin)-Vector3.UP*.12
		var angle: float = [0.,0.,0.,1.28,2.8,.37][i]
		app.camera.look_at_from_position(pos+Vector3(0.,.09,2.40).rotated(Vector3.UP,angle),pos)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/shirt%d.png"%i)
	app.yaw=0.
	app.update_camera()
	await create_timer(.25).timeout
	for index in [0,2,2,0]:
		var pixel=app.camera.unproject_position(shirt.buttons[index].global_position)
		var click=InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=pixel
		click.pressed=true
		var before: int = e.values.fasteners
		app._unhandled_input(click)
		assert(e.values.fasteners==(before^(1<<index)))
		await create_timer(.18).timeout
	print("BUTTONS OK")
	e.change(1023,"fasteners")
	await create_timer(.32).timeout
	for id in [0,1]:
		var part = cloth.parts[id]
		var row := roundi(part.rows*.35)*2
		var index: int = row*cloth.STRIDE+cloth.U
		if id==1:
			for i in cloth.U:
				var candidate: int = row*cloth.STRIDE+i
				if cloth.to_global(part.vertices[candidate]).distance_to(app.camera.global_position)<cloth.to_global(part.vertices[index]).distance_to(app.camera.global_position):
					index=candidate
		var at = app.camera.unproject_position(cloth.to_global(part.vertices[index]))
		var click := InputEventMouseButton.new()
		click.button_index=MOUSE_BUTTON_LEFT
		click.position=at
		click.pressed=true
		app._unhandled_input(click)
		assert(cloth.held and cloth.picked==part and cloth.grip_fraction<.9)
		assert(e.values.fasteners==1023)
		cloth.drag(app.camera,at+Vector2(45,0))
		await create_timer(.2).timeout
		var pulled: Vector3 = cloth.pull
		assert(pulled.length()>.02)
		cloth.release()
		await create_timer(.17).timeout
		assert(cloth.pull.dot(pulled)<0.)
		await create_timer(.37).timeout
		assert(cloth.pull.length()<.001)
	print("SPRING AND GRIP OK")
	e.change(1,"proportions")
	e.wear_white_shirt()
	await create_timer(.5).timeout
	assert(e.values.sleeve_length==100 and e.values.top_color==4 and shirt.visible)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/white.png")
	var wrist := int(app.body.arms[0].z)
	var start: Vector3 = app.body.at(wrist)
	var pixel: Vector2 = app.camera.unproject_position(start)
	assert(app.body.grab(app.camera,pixel))
	var lag := 0.
	for frame in 22:
		app.body.pointer=pixel+Vector2(84,-128)*(frame+1)/22.
		await process_frame
		lag = maxf(lag,maxf(cloth.parts[1].lag.length(),cloth.parts[2].lag.length()))
	assert(lag>.0002 and lag<=.0261)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/shirt6.png")
	e.change(-100,"swing")
	assert(cloth.parts[1].lag==Vector3.ZERO and cloth.parts[2].lag==Vector3.ZERO)
	app.body.release()
	print("SHIRT OK")
	quit()
