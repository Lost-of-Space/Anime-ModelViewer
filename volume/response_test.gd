extends "res://volume/room_test.gd"

func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://response_%d.json"%OS.get_process_id()
	app.settings_path = "user://response_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.8).timeout
	var b = app.balance
	var start: Vector2 = app.point(app.touch.chest)
	press(start,true)
	pull(start+Vector2(0,166))
	await create_timer(.55).timeout
	await shot("crouch")
	print("Knee bend ",b.hips.value)
	assert(b.hips.value.y<-.18 and b.offset.length()<.02)
	press(start,false)
	await create_timer(.85).timeout
	assert(b.hips.value.length()<.002)
	var wrist: Vector2 = app.point(app.touch.arms[0].z)
	press(wrist,true)
	pull(wrist+Vector2(100,-110))
	await create_timer(.3).timeout
	await shot("glance")
	assert(app.presence.focus=="contact" and app.life.look.x>.1)
	for i in 6:
		pull(Vector2(1150 if i%2==0 else 50,220 if i%3==0 else 510))
		var until := create_timer(.39)
		while until.time_left>0.:
			await process_frame
			assert(b.lean.length()<.5 and b.offset.is_finite())
			assert(b.position(app.touch.head).y>b.position(b.legs[0].x).y+.32)
	press(wrist,false)
	await create_timer(3.).timeout
	print("At rest ",b.lean," ",b.hips.value," ",b.progress)
	assert(b.hips.value.is_zero_approx() and b.lean.is_zero_approx() and b.progress==1.)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Response OK")
	quit()
