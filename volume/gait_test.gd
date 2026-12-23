extends "res://volume/room_test.gd"

func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://gait_%d.json"%OS.get_process_id()
	app.settings_path = "user://gait_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.8).timeout
	var body = app.balance
	var arm: Vector3i = app.touch.arms[0]
	var wrist: Vector2 = app.point(arm.z)
	press(wrist,true)
	var top: Vector2 = app.point(arm.x)
	top.y = 4.
	pull(top)
	await create_timer(.6).timeout
	print("Rise ",body.tip," height ",app.model.position.y-body.home.y)
	await shot("tiptoe")
	assert(body.tip>.55 and app.model.position.y>body.home.y+.025)
	press(top,false)
	await create_timer(.7).timeout
	assert(body.tip<.001)
	press(app.point(arm.z),true)
	for i in 16:
		pull(Vector2(900+18*i,300))
		await create_timer(.075).timeout
		if i==10: await shot("walking")
	print("Following ",body.offset," steps ",body.steps)
	assert(body.steps>=3 and body.offset.x>.65)
	pull(Vector2(64,312))
	await create_timer(.85).timeout
	await shot("turn")
	assert(body.velocity.x<-.5)
	press(Vector2(64,312),false)
	await create_timer(3.).timeout
	print("Stopped ",body.offset," speed ",body.velocity," phase ",body.progress)
	assert(body.velocity.is_zero_approx() and body.progress==1.)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Gait OK")
	quit()
