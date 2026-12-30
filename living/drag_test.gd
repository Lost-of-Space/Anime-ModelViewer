extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	root.size = Vector2i(1280,800)
	var app = preload("res://living/glass.tscn").instantiate()
	var test := "user://drag_%d"%OS.get_process_id()
	app.history_path = test+".json"
	app.settings_path = test+".cfg"
	root.add_child(app)
	await create_timer(.5).timeout
	app.set_process(false)
	app.set_process_input(false)
	app.set_process_unhandled_input(false)
	app.set_room(false)
	app.set_following(true)
	var recording := "record" in OS.get_cmdline_user_args()
	var b = app.body
	var dt := 1./30.
	app.update_character(dt,false)
	b.gestures.rng.seed = 42
	if recording:
		app.trace.draw.connect(func():
			if b.held:
				app.trace.draw_circle(b.pointer,9.,Color("282e46"),true,-1.,true)
				app.trace.draw_circle(b.pointer,6.,Color.WHITE,true,-1.,true))
		# Compare equal pulls at different speeds, then hold on for the turns.
		for duration in [36,3]:
			var origin: Vector2 = app.camera.unproject_position(b.x[b.WL])
			assert(b.grab(app.camera,origin))
			for i in duration+80:
				if i==duration+15: b.release()
				b.pointer = origin+Vector2(410.,0.)*minf(1.,(i+1.)/duration)
				await frame(app,dt)
		app.reset_view()
		for i in 100: await frame(app,dt)
	var start: Vector2 = app.camera.unproject_position(b.x[b.WL])
	assert(b.grab(app.camera,start))
	var total := 0.
	var behind := 0.
	var yaw: float = b.yaw
	var twist := 0.
	var close := 0.
	var spread := 0.
	var inclination := 0.
	var elbow_min := 1.
	var last := [-1,-1]
	var picks := [[],[]]
	var strip: Image
	if not recording and DisplayServer.get_name()!="headless": strip = Image.create(1440,960,false,Image.FORMAT_RGB8)
	# Short drags and fast reversals followed by one sustained pull.
	for segment in [[1,58,11],[-1,33,5],[1,24,5],[-1,29,6],[1,14,4],[-1,30,5],[1,34,7],[-1,30,5],[1,14,4],[-1,16,6],[1,95,6]]:
		var from: Vector2 = b.pointer
		var goal := Vector2(640.+segment[0]*570.,309.)
		var arc := 0.
		var wrong := 0.
		for i in segment[1]:
			b.pointer = from.lerp(goal,smoothstep(0.,float(segment[2]),i+1.))
			if recording: await frame(app,dt)
			else: app.update_character(dt,false)
			var change := absf(angle_difference(yaw,b.yaw))
			arc += change
			yaw = b.yaw
			var reach: Vector3 = b.x[b.WL]-b.x[b.SL]
			var upright: Vector3 = (b.turn_of(b.head)*b.rest_turn[b.head].inverse())*Vector3.UP
			if b.head_balance>.8:
				inclination = maxf(inclination,rad_to_deg(upright.angle_to(Vector3.UP)))
			if total>344:
				elbow_min = minf(elbow_min,reach.length()/(b.links[8][2]+b.links[9][2]))
			var vx: float = b.track_speed.x*segment[0]
			if vx>1. and reach.x*segment[0]<0.: wrong += dt
			var gap: float = b.flat(b.foot_center(0)-b.foot_center(1)).length()
			if gap<.1 and not b.feet[0].air and not b.feet[1].air: close += dt
			if b.walking and not b.feet[0].air and not b.feet[1].air:
				spread = maxf(spread,b.flat(b.x[b.P]-(b.foot_center(0)+b.foot_center(1))*.5).length())
			for k in 2:
				if last[k]!=b.gestures.last[k]:
					last[k] = b.gestures.last[k]
					picks[k].append(last[k])
			assert(b.gestures.arms[0]==0.)
			if strip and int(total) in [94,99,104,109,114,119,191,196,201,206,211,216,275,280,285,290,295,300,305,310,315,320,325,330]:
				app.lighting.update_light(app.lamp)
				app.open_floor.update_view(app.stage.position,app.yaw)
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image().get_region(Rect2i(240,0,800,800))
				shot.resize(240,240,Image.INTERPOLATE_LANCZOS)
				shot.convert(Image.FORMAT_RGB8)
				var cell := int(strip.get_meta("n",0))
				strip.blit_rect(shot,Rect2i(0,0,240,240),Vector2i(cell%6,cell/6)*240)
				strip.set_meta("n",cell+1)
			total += 1
		twist = maxf(twist,arc)
		behind += wrong
		print("drag %d arc %.0f wrist behind %.2f speed %.1f"%[total,rad_to_deg(arc),wrong,b.track_speed.x])
	if strip: strip.save_png("res://.godot/drag.png")
	print("Behind %.2f near %.2f spread %.2f arc %.1f actions "%[behind,close,spread,rad_to_deg(twist)],picks)
	var final_reach: float = (b.x[b.WL]-b.x[b.SL]).x
	var release_yaw: float = b.yaw
	var release_place: Vector3 = b.offset
	b.release()
	for i in 95:
		if recording: await frame(app,dt)
		else: app.update_character(dt,false)
	var drift := absf(angle_difference(release_yaw,b.yaw))
	print("Head incl. %.1f arm extension %.3f release drift %.1f travel %.2f end speed %.3f"%[inclination,elbow_min,rad_to_deg(drift),b.offset.x-release_place.x,b.velocity.length()])
	assert(inclination<24. and drift<.55 and not b.walking and b.velocity.length()<.25)
	assert(b.offset.x>release_place.x)
	assert(behind<1. and close<.15 and rad_to_deg(twist)<230.)
	assert(final_reach>.35)
	for actions in picks:
		assert(actions.size()>=3)
		for k in 3: assert(k in actions.slice(0,3))
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	quit()

func frame(app,dt):
	app.update_character(dt,false)
	app.lighting.update_light(app.lamp)
	app.open_floor.update_view(app.stage.position,app.yaw)
	await process_frame
