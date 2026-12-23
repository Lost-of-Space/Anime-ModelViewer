extends "res://volume/interaction_test.gd"
# Glass 05: legs move without jerks. Time runs in equal steps, so the result does
# not depend on the speed of the computer.

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://walk_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://walk_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.6).timeout
	app.set_process(false)
	var b = app.body
	var dt := 1./60.
	for gesture in ["lead","back","circle"]:
		b.active = false
		b.recenter()
		b.returning = false
		b.offset = Vector3.ZERO
		for i in 60: b.step(app.camera,dt,app.origin,app.angles,false)
		var start: Vector2 = app.camera.unproject_position(b.x[b.WL])
		assert(b.grab(app.camera,start))
		var spots := []
		var speeds := []
		var worst := 0.
		var hips := 0.
		var strayed := 0.
		var late := 0
		var single := 0
		for i in 760:
			var t := i*dt
			if i==200: b.release()
			if i==380: app.reset_view()
			if b.held: b.pointer = start+({"lead":Vector2(minf(t*160.,330.),-20),"back":Vector2(-minf(t*150.,300.),-30),"circle":Vector2(cos(t*1.4)-1.,-sin(t*1.4)*.4)*170.}[gesture] as Vector2)
			b.step(app.camera,dt,app.origin,app.angles,false)
			var now := [b.x[b.P],b.at(b.legs[0].z),b.at(b.legs[1].z)]
			var fast := []
			if spots.size():
				for k in 3: fast.append((now[k]-spots[k])/dt)
				if speeds.size():
					hips = maxf(hips,(fast[0]-speeds[0]).length())
					for k in [1,2]: worst = maxf(worst,(fast[k]-speeds[k]).length())
			spots = now
			speeds = fast
			# The hips pass over the standing foot, they do not run away from it.
			if b.walking and b.swinging>=0 and b.velocity.length()>.25:
				single += 1
				if (b.foot_center(1-b.swinging)-b.flat(b.at(b.pelvis))).dot(b.velocity.normalized())<-3.*b.unit: late += 1
			strayed = maxf(strayed,(b.poise()-(b.foot_center(0)+b.foot_center(1))*.5).length())
		print("Walk ",gesture,": sudden change of ankle ",worst," hips ",hips," lean over feet ",strayed," hips ahead of the foot ",100*late/maxi(single,1),"%"," steps ",b.steps," rest ",b.velocity.length())
		assert(worst<2.6 and hips<.5 and strayed<.6)
		assert(late<single*.15)
		assert(not b.walking and b.velocity.length()<.25)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Walk OK")
	quit()
