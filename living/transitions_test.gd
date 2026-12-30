extends "res://living/poses_test.gd"

# Compare frame deltas in the same reference frame, including abrupt reversals.
func run():
	root.size = Vector2i(1280,800)
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://transitions_%d.json"%OS.get_process_id()
	app.settings_path = "user://transitions_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await wait(.6)
	app.set_process(false)
	app.set_room(false)
	app.set_following(true)
	b = app.body
	var dt := 1./60.
	var previous := {}
	var velocity := {}
	var peaks := {}
	var frames := {}
	var drag_speed := 0.
	var lifted := 0.
	var dragging := false
	for i in 1050:
		match i:
			0: app.show_pace("Ходьба")
			121,389: app.show_pace("Пробіжка")
			243: app.show_pace("Біг")
			504: app.show_pace("Ходьба")
			594: app.show_pace("")
			715:
				var wrist: Vector2 = app.camera.unproject_position(b.x[b.WL])
				assert(b.grab(app.camera,wrist))
				dragging = true
			906: b.pointer = Vector2(55,320)
			968: b.release()
		if dragging and i<906: b.pointer = Vector2(1220,325)
		app.update_character(dt,false)
		if i>=715 and i<906: drag_speed = maxf(drag_speed,b.track_speed.length())
		if i>=280 and i<380: lifted = maxf(lifted,b.feet[0].lift)
		var parts := {"hip":b.x[b.P],"ankle":b.at(b.legs[0].z),"knee":b.at(b.legs[0].y),"hand":b.at(b.arms[0].z),"foot":b.at(b.legs[1].z)}
		for key in parts:
			var p: Vector3 = parts[key]
			assert(p.is_finite())
			if previous.has(key):
				var v: Vector3 = (p-previous[key])/dt
				var jump: float = v.distance_to(velocity.get(key,v))
				if jump>peaks.get(key,0.):
					peaks[key] = jump
					frames[key] = i
				velocity[key] = v
			previous[key] = p
		if i in [593,967,1049]:
			print(i," peak velocity deltas ",peaks," at ",frames)
			for key in ["ankle","foot","knee"]: assert(peaks[key]<3.)
			assert(peaks.hip<.6 and peaks.hand<2.5)
			peaks.clear()
			frames.clear()
	print("Drag speed ",drag_speed," lift ",lifted)
	assert(drag_speed>3.75 and lifted>.5)
	# Take and release a moving hand. Alternate rendering budgets, including
	# frames longer than a single solver step. Check each wrist in world space.
	app.show_pace("Біг")
	var worst := 0.
	var caught := false
	for i in 350:
		var h: float = [1./30.,1./60.,1./120.][i%3]
		if i>=112 and i<155 and not caught:
			for k in 2:
				var screen: Vector2 = app.camera.unproject_position(b.x[b.WL+k])
				var hit: Dictionary = b.find(app.camera,screen)
				if hit.is_empty() or hit.side!=k or hit.foot>=0: continue
				caught = b.grab(app.camera,screen)
				if caught: break
		if b.held: b.pointer.x -= h*160.
		if i==192: b.release()
		var old := [b.at(b.arms[0].z),b.at(b.arms[1].z)]
		app.update_character(h,false)
		for k in 2:
			worst = maxf(worst,old[k].distance_to(b.at(b.arms[k].z))/h)
	print("Mid-run handoff ",caught," peak wrist speed ",worst)
	assert(caught and worst<14. and b.velocity.length()>3.8)
	for file in [app.history_path,app.settings_path]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	print("Transitions OK")
	quit()
