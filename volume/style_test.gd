extends SceneTree

func _initialize():
	run.call_deferred()

func capture(file: String):
	await create_timer(.55).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2(300,0,600,780)).save_png("res://.godot/"+file+".png")

# Both drawn styles know the same materials and see the same lamp and scene.
func materials(app):
	var silver := 0
	for entry in app.lighting.surfaces:
		var soft: ShaderMaterial = entry[2]
		var drawn: ShaderMaterial = entry[3]
		if drawn.shader!=app.lighting.Anime: continue
		for key in ["kind","silver_count","sun_dir","above","side_left","sides_on_screen"]:
			assert(soft.get_shader_parameter(key)==drawn.get_shader_parameter(key),key)
		assert(soft.get_shader_parameter("sun_dir")!=null)
		if soft.get_shader_parameter("silver_count"): silver += 1
	assert(silver==3)

# Light on her face must not move with her eyelids or her mouth.
func steady(app):
	var skin: MeshInstance3D = app.rig.get_node("Face")
	var head: Vector3 = app.rig.global_transform*app.rig.get_bone_global_pose(app.rig.find_bone("頭")).origin
	var spot := Vector2i(app.camera.unproject_position(head+Vector3(0,.038,.08)))
	paused = true
	for style in [1,2]:
		app.set_style(style)
		var tones := []
		for key in ["","まばたき","ウィンク","びっくり"]:
			for name in ["まばたき","ウィンク","びっくり"]: skin.set_blend_shape_value(skin.find_blend_shape_by_name(name),1. if name==key else 0.)
			await process_frame
			await process_frame
			await RenderingServer.frame_post_draw
			var c := root.get_texture().get_image().get_pixelv(spot)
			tones.append(Vector3(c.r,c.g,c.b))
		var worst := 0.
		for tone in tones: worst = maxf(worst,(tone-tones[0]).length())
		print("Style ",style," cheek ",tones[0]," changes by ",worst)
		assert(tones[0].x>.75 and worst<.02)
	paused = false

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
	assert(app.model_style==3 and app.lighting.enabled)
	await capture("anime_v2")
	root.push_input(key,true)
	assert(app.model_style==0 and not app.lighting.enabled and app.rig.get_node("Body").get_surface_override_material(0)==null)
	await capture("original")
	root.push_input(key,true)
	app.portrait()
	await capture("iris_face")
	await steady(app)
	materials(app)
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
