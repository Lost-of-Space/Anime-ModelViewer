extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://hair_test.json"
	app.settings_path = "user://hair_test.cfg"
	root.add_child(app)
	await create_timer(.3).timeout
	app.route(6)
	await create_timer(.5).timeout
	var avatar = app.creator.avatar
	app.creator.reset()
	app.camera.fov=26
	for style in 4:
		app.creator.change(style,"style_hair")
		assert(avatar.hairstyle.piece.visible)
		for angle in [0,70,175]:
			await create_timer(.08).timeout
			var pos: Vector3 = avatar.hairstyle.global_position+Vector3.UP*.006
			app.camera.look_at_from_position(pos+Vector3(0,.025,1.69).rotated(Vector3.UP,deg_to_rad(angle)),pos)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/hair%d_%d.png"%[style,angle])
		for size in [-100,100]:
			app.creator.change(size,"head")
			app.creator.change(size,"tips")
			avatar.skeleton.set_bone_pose_rotation(avatar.head_bone,Quaternion(Vector3.UP,.44*signf(size)))
			await create_timer(.09).timeout
			var pose = avatar.skeleton.get_bone_global_pose(avatar.head_bone)
			assert(avatar.hairstyle.transform.is_equal_approx(pose))
		app.creator.reset()
	app.creator.change(4,"style_hair")
	assert(not avatar.hairstyle.piece.visible)
	app.creator.reset()
	print("HAIR OK")
	quit()
