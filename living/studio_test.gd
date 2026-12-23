extends "res://volume/interaction_test.gd"
# Glass 05 around the character: studio, view reset, depth, other models, frame time.

func wait(seconds: float): await create_timer(seconds).timeout

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://studio_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://studio_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await wait(.8)
	var b = app.body
	assert(b!=null)

	# The wheel moves a held hand away from or towards the viewer.
	var wrist: Vector2 = app.camera.unproject_position(b.x[b.WL])
	press(wrist,true)
	pull(wrist+Vector2(40,-30))
	await wait(.5)
	var near: float = b.x[b.WL].distance_to(app.camera.global_position)
	for i in 3: b.move_depth(-1.)
	await wait(.6)
	print("Studio depth ",near," -> ",b.x[b.WL].distance_to(app.camera.global_position))
	assert(b.x[b.WL].distance_to(app.camera.global_position)<near-.05)

	# Walk away, then F brings her home.
	pull(wrist+Vector2(330,-20))
	await wait(2.4)
	press(wrist,false)
	var far: float = b.offset.length()
	app.reset_view()
	await wait(6.)
	print("Studio home ",far," -> ",b.offset.length()," feet ",b.foot_center(0).distance_to(b.home_spot(0))," ",b.foot_center(1).distance_to(b.home_spot(1)))
	assert(far>.25 and b.offset.length()<.2)
	assert(b.foot_center(0).distance_to(b.home_spot(0))<.1 and b.foot_center(1).distance_to(b.home_spot(1))<.1)

	# Studio: she holds still, joints follow the sliders, the pose survives.
	app.toggle_menu()
	app.route(0)
	await wait(.4)
	assert(not b.active and not b.held)
	var arm: int = b.arms[0].x
	app.angles[arm] = Vector3(0,0,50)
	app.apply_joint(arm)
	await wait(.3)
	var posed: Vector3 = (b.at(b.arms[0].y)-b.at(arm)).normalized()
	app.toggle_menu()
	await wait(1.2)
	var alive: Vector3 = (b.x[b.EL]-b.x[b.SL]).normalized()
	print("Studio pose ",posed," alive ",alive)
	assert(b.active and b.custom[0] and posed.angle_to(alive)<.35)
	app.reset_pose()

	# Frame time with a walking, held character.
	wrist = app.camera.unproject_position(b.x[b.WR])
	press(wrist,true)
	pull(wrist+Vector2(-200,-20))
	var spent := 0.
	for i in 60:
		var t := Time.get_ticks_usec()
		b.step(app.camera,1./60.,app.origin,app.angles,false)
		spent += (Time.get_ticks_usec()-t)/1000.
	print("Studio body step ",spent/60.," ms")
	assert(spent/60.<8.)
	press(wrist,false)

	# A model without a human skeleton falls back to the simple controls, and back.
	app.demo()
	await wait(.6)
	assert(app.body==null or app.body.ready)
	print("Studio robot body ",app.body)
	app.open_vivian()
	await wait(.8)
	assert(app.body!=null and app.body.active)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Studio OK")
	quit()
