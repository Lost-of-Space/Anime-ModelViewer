extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	root.size = Vector2i(1280,800)
	var app = preload("res://living/glass.tscn").instantiate()
	var test := "user://turn_%d"%OS.get_process_id()
	app.history_path = test+".json"
	app.settings_path = test+".cfg"
	root.add_child(app)
	await create_timer(.45).timeout
	app.set_process(false)
	app.set_room(false)
	app.set_following(true)
	var samples := []
	for trial in [[1.22,3,true],[4.3,3,true],[1.22,108,true],[4.3,3,false],[4.3,108,true]]:
		app.set_responsive_turns(trial[2])
		app.open_vivian(false)
		app.move_menu(1./60.)
		var b = app.body
		var dt := 1./60.
		app.update_character(dt,false)
		b.march(Vector3.RIGHT*trial[0])
		for i in 185: app.update_character(dt,false)
		var start: Vector2 = app.camera.unproject_position(b.x[b.WL])
		assert(b.grab(app.camera,start))
		b.march(Vector3.ZERO)
		var entry: float = b.track_speed.length()
		var distance := 0.
		var max_rate := 0.
		var load := 0.
		var time := -1.
		var stop := -1.
		var response := 0.
		var near_rest := 0.
		var exit_angle := -1.
		var braking_angle := -1.
		var initial_yaw: float = b.yaw
		for i in 275:
			b.pointer = start.lerp(Vector2(48,315),minf(1.,float(i+1)/trial[1]))
			app.update_character(dt,false)
			var angle := rad_to_deg(absf(angle_difference(initial_yaw,b.yaw)))
			if b.track_speed.length()<.25 and exit_angle<0.: near_rest += dt
			if b.track_speed.x<-.45 and exit_angle<0.: exit_angle = angle
			if b.track_speed.x<entry*.35 and braking_angle<0.: braking_angle = angle
			if b.track_speed.x>0.: distance += b.track_speed.x*dt
			if stop<0. and b.track_speed.x<.22: stop = i*dt
			if sin(b.yaw)<-sin(.95) and time<0.: time = i*dt
			max_rate = maxf(max_rate,absf(b.yaw_speed))
			load = maxf(load,b.turn_plan.load)
			response = maxf(response,b.turn_plan.urgency)
		print("entry %.2f sweep %d adaptive %s stop %.2fs travel %.2f turn %.2fs peak yaw %.2f load %.2f response %.2f"%[entry,trial[1],trial[2],stop,distance,time,max_rate,load,response])
		assert(time>0. and stop>=0. and b.track_speed.x<-.6)
		print("near rest %.3f braking angle %.1f exit angle %.1f"%[near_rest,braking_angle,exit_angle])
		samples.append([distance,max_rate,load,time,near_rest,braking_angle,exit_angle])
		b.release()
	assert(samples[1][0]>samples[0][0]+.25 and samples[1][2]>samples[0][2])
	assert(samples[0][1]>samples[2][1]+.3)
	assert(samples[1][3]<samples[3][3])
	assert(samples[1][1]>samples[4][1] and samples[1][3]<samples[4][3])
	# A quick change of course starts before stopping and the next stride
	# starts while there is still some rotation left.
	for result in samples.slice(0,2):
		assert(result[4]<.16 and result[5]>10. and result[6]>0. and result[6]<145.)
	app.open_vivian(false)
	app.move_menu(1./60.)
	var body = app.body
	app.update_character(1./60.,false)
	assert(body.grab(app.camera,app.camera.unproject_position(body.x[body.WL])))
	var direction := 1.
	# Keep the wrist held. Vary the foot in contact and duration of the run.
	for frames in [193,126,148,104,177,131]:
		var pause := 0.
		var going := false
		var incoming: float = body.track_speed.length()
		var start: Vector2 = body.pointer
		for i in frames:
			body.pointer = start.lerp(Vector2(640.+560.*direction,330.),minf(1.,(i+1.)/6.))
			app.update_character(1./60.,false)
			if body.track_speed.x*direction>.5: going = true
			if not going and body.track_speed.length()<.25: pause += 1./60.
		print("continuous drag entry %.2f exit %.2f pause %.2f"%[incoming,body.track_speed.x,pause])
		assert(going and body.track_speed.x*direction>1.)
		if incoming>1.: assert(pause<.2)
		direction *= -1.
	body.release()
	app.set_responsive_turns(false)
	var saved := ConfigFile.new()
	assert(saved.load(app.settings_path)==OK and saved.get_value("character","responsive_turns")==false)
	print("Turn comparison OK")
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	quit()
