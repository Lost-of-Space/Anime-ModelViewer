extends SceneTree

# Drag in screen space with the camera following, then reverse at sprint speed.
# Optional test folder holds extra downloaded ZIPs, never changed by this test.
func _initialize():
	run.call_deferred()

func run():
	root.size = Vector2i(1280,800)
	var app = preload("res://living/glass.tscn").instantiate()
	var test := "user://reversal_%d"%OS.get_process_id()
	app.history_path = test+".json"
	app.settings_path = test+".cfg"
	root.add_child(app)
	app.downloads.config = test+".skins"
	await create_timer(.45).timeout
	if not await exercise(app,"builtin"):
		quit(1)
		return
	var folders := [app.catalog.store.folder]
	folders.append_array(OS.get_cmdline_user_args())
	for folder in folders:
		app.catalog.store.folder = folder
		for id in app.catalog.store.list_ids():
			var path: String = app.catalog.store.path(id)
			if not FileAccess.file_exists(path): continue
			var scan = preload("res://catalog/archive.gd").new()
			scan.read(path)
			app.downloads.variants[id] = scan.variants
			for item in scan.variants:
				app.downloads.show_model(id,item.path)
				await create_timer(.4).timeout
				assert(app.model.get_meta("catalog_id","")==id)
				if not await exercise(app,id):
					quit(1)
					return
	print("Reversals OK")
	quit()

func exercise(app,id):
	var b = app.body
	assert(b!=null and app.can_walk() and b.living and is_instance_valid(app.life))
	print(app.title.text," legs ",b.legs," face ",app.life.face.get_blend_shape_count() if app.life.face else 0)
	app.set_process(false)
	app.set_room(false)
	app.set_following(true)
	var start: Vector2 = app.camera.unproject_position(b.x[b.WL].lerp(b.x[b.TL],.25))
	assert(b.grab(app.camera,start))
	var stopped := false
	var reverse := false
	var backward := 0.
	var peak := 0.
	var false_run := 0.
	var slip := 0.
	var previous := [Vector3.INF,Vector3.INF]
	var strip: Image
	if DisplayServer.get_name()!="headless":
		strip = Image.create(1200,900,false,Image.FORMAT_RGB8)
	for i in 550:
		b.pointer = Vector2(1220 if i<195 else 55,325)
		if i==400: b.release()
		app.update_character(1./60.,false)
		app.lighting.update_light(app.lamp)
		app.open_floor.update_view(app.stage.position,app.yaw)
		assert(b.x[b.P].is_finite())
		var speed: float = b.track_speed.length()
		if i<195: peak = maxf(peak,speed)
		if i>=195 and i<400:
			if speed<.4: stopped = true
			if b.track_speed.x< -1.:
				assert(stopped)
				reverse = true
			backward = maxf(backward,-b.track_speed.dot(Vector3.BACK.rotated(Vector3.UP,b.yaw)))
		if speed<.6 and b.walking: false_run = maxf(false_run,b.gait)
		for k in 2:
			var foot = b.feet[k]
			var planted: bool = b.walking and not foot.air and foot.event>-.8 and foot.event<-.35
			var ankle: Vector3 = b.at(b.legs[k].z)
			if planted and previous[k].is_finite(): slip = maxf(slip,b.flat(ankle-previous[k]).length())
			previous[k] = ankle if planted else Vector3.INF
		if strip and i>=190 and i<250 and (i-190)%5==0:
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image().get_region(Rect2i(240,0,800,800))
			shot.resize(300,300,Image.INTERPOLATE_LANCZOS)
			shot.convert(Image.FORMAT_RGB8)
			var index := (i-190)/5
			strip.blit_rect(shot,Rect2i(0,0,300,300),Vector2i(index%4,index/4)*300)
			if index==11: strip.save_png("res://.godot/turn_%s.png"%id)
		if strip and i in [180,244,266,285,375,530]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/pivot_%s_%d.png"%[id,i])
	print("Peak %.2f stopped %s reversed %s backward %.3f slow gait %.3f midstance delta %.4f"%[peak,stopped,reverse,backward,false_run,slip])
	assert(peak>3.5 and reverse and backward<.45 and false_run<.35 and not b.walking)
	assert(slip<.1*b.unit)
	b.release()
	app.set_process(true)
	return true
