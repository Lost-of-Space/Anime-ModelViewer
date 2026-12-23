extends SceneTree

func _initialize():
	run.call_deferred()

func capture(file: String):
	await create_timer(.55).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2(300,0,600,780)).save_png("res://.godot/"+file+".png")

func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://style_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://style_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await capture("iris")
	assert(app.lighting.enabled)
	var lowest := Vector3.UP
	var mesh = app.rig.get_node("Body").mesh
	for i in mesh.get_surface_count():
		for v in mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = app.rig.global_transform*v
			if p.y<lowest.y: lowest=p
	assert(absf(lowest.y-app.stage.position.y)<.002)
	app.pitch = .31
	app.update_camera()
	await capture("iris_angle")
	app.pitch = .1
	app.update_camera()
	var key := InputEventKey.new()
	key.keycode = KEY_G
	key.pressed = true
	root.push_input(key,true)
	assert(not app.lighting.enabled and app.rig.get_node("Body").get_surface_override_material(0)==null)
	await capture("original")
	root.push_input(key,true)
	app.portrait()
	await capture("iris_face")
	app.lamp_goal = 1.65
	await capture("iris_light")
	app.demo()
	await process_frame
	await process_frame
	assert(not app.lighting.enabled and app.lighting.original_lights[0].visible)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Style OK")
	quit()
