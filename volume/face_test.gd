extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://face_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://face_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.5).timeout
	var face: MeshInstance3D = app.rig.get_node("Face")
	assert(face.get_blend_shape_count()==39)
	assert(app.rig.get_meta("brow_shapes").size()==6)
	app.yaw = 0.
	app.pitch = 0.
	app.distance = .85
	app.zoom_goal = 4.05/.85
	app.target = app.touch.world(app.touch.pos(app.touch.head))+Vector3.UP*.11
	app.update_camera()
	var life = app.life
	life.next_blink = life.time+.15
	await create_timer(.25).timeout
	assert(face.get_blend_shape_value(face.find_blend_shape_by_name("まばたき"))>.65)
	app.toggle_idle(false)
	for key in life.PRESETS:
		app.express(key)
		await create_timer(.55).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().get_region(Rect2(340,130,520,520)).save_png("res://.godot/expression%d.png"%life.PRESETS.keys().find(key))
	app.express("Спокій")
	app.wink()
	await create_timer(.2).timeout
	assert(face.get_blend_shape_value(face.find_blend_shape_by_name("ウィンク"))>.95)
	app.toggle_idle(true)
	app.portrait()
	app.toggle_menu()
	app.route(4)
	await create_timer(.85).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/portrait.png")
	assert(app.rig.get_bone_pose_rotation(app.rig.find_bone("首")).is_equal_approx(Quaternion.IDENTITY))
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Face OK")
	quit()
