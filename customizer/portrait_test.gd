extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://portrait_test.json"
	app.settings_path = "user://portrait_test.cfg"
	root.add_child(app)
	await create_timer(.3).timeout
	app.route(6)
	await create_timer(.7).timeout
	var avatar = app.creator.avatar
	assert(app.lighting.rig == avatar.skeleton)
	print("styles ",avatar.skin_styles.size()," ",avatar.cloth_styles.size())
	app.creator.reset()
	app.camera.fov=24
	for style in [0,1,2,3,4]:
		app.set_style(mini(2,style))
		app.lamp_goal = 1.75 if style==3 else 0.
		app.lamp = app.lamp_goal
		if style==4:
			app.creator.change(2,"outfit")
			app.creator.change(1,"expression")
		await create_timer(.12).timeout
		var pos: Vector3 = avatar.skeleton.global_transform*avatar.skeleton.get_bone_global_pose(avatar.head_bone).origin + Vector3.UP*.044
		app.camera.look_at_from_position(pos+Vector3(.34 if style==4 else .06,.016,1.20),pos)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/look%d.png"%style)
		assert(app.lighting.enabled == (style!=0))
		if style==3: assert(avatar.skin_styles[1].get_shader_parameter("head_light").x<0.)
	assert(avatar.skin_styles.size()==2 and avatar.cloth_styles.size()==2)
	print("PORTRAIT OK")
	quit()
