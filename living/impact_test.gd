extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	root.size = Vector2i(1280,800)
	var app = preload("res://living/glass.tscn").instantiate()
	var test := "user://impact_%d"%OS.get_process_id()
	app.history_path = test+".json"
	app.settings_path = test+".cfg"
	root.add_child(app)
	await create_timer(.45).timeout
	app.set_process(false)
	app.set_room(false)
	app.set_following(true)
	var samples := []
	for trial in [[60,45,.1],[60,410,1.2],[60,410,.4],[60,410,.1],[30,410,.1],[120,410,.1]]:
		app.open_vivian(false)
		app.move_menu(1./60.)
		var b = app.body
		app.update_character(1./60.,false)
		b.gestures.rng.seed = 43
		var start: Vector2 = app.camera.unproject_position(b.x[b.WL])
		assert(b.grab(app.camera,start))
		var dt: float = 1./trial[0]
		var kick := 0.
		var tilt := 0.
		var step := 0.
		var shoulder := 0.
		for i in int((trial[2]+.45)*trial[0]):
			b.pointer = start+Vector2(trial[1],0.)*minf(1.,dt*(i+1)/trial[2])
			app.update_character(dt,false)
			kick = maxf(kick,b.turn_plan.torso.length())
			var back: Vector3 = b.x[b.N]-b.x[b.P]
			tilt = maxf(tilt,rad_to_deg(atan2(back.x,back.y)))
			shoulder = maxf(shoulder,b.v[b.SL].x-b.v[b.P].x)
			if dt*i<.45: step = maxf(step,b.track_speed.length())
		print(trial," kick %.3f peak tilt %.2f early speed %.3f shoulder %.2f"%[kick,tilt,step,shoulder])
		samples.append([kick,tilt,step,shoulder])
		b.release()
	assert(samples[0][0]<.05 and samples[0][2]<.05)
	assert(samples[3][0]>samples[2][0] and samples[2][0]>samples[1][0])
	assert(samples[3][2]>samples[2][2] and samples[3][3]>samples[1][3])
	for i in [4,5]:
		assert(absf(samples[3][0]-samples[i][0])<.06)
		assert(absf(samples[3][2]-samples[i][2])<.2)
	app.open_vivian(false)
	app.move_menu(1./60.)
	var b = app.body
	app.update_character(1./60.,false)
	b.gestures.rng.seed = 88
	var launches := []
	var brakes := []
	for trial in 3:
		b.march(Vector3.RIGHT*4.3)
		for i in 145: app.update_character(1./60.,false)
		assert(b.track_speed.length()>4.)
		launches.append(b.gestures.last[1])
		b.march(Vector3.ZERO)
		for i in 155: app.update_character(1./60.,false)
		brakes.append(b.gestures.last[0])
		assert(b.gestures.pulses.is_empty() and not b.walking)
	print("Starts ",launches," stops ",brakes)
	for i in 3: assert(i in launches and i in brakes)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Impact OK")
	quit()
