extends "res://living/poses_test.gd"
# Walking, jogging and running by themselves: the speed is kept, a knee bends twice in a
# stride and does nothing else, and she comes to rest without a last jerk.

func knee(k: int) -> float:
	var hip: Vector3 = b.at(b.legs[k].x)
	var joint: Vector3 = b.at(b.legs[k].y)
	return rad_to_deg((joint-hip).angle_to(b.at(b.legs[k].z)-joint))

func gait(key: String, seconds: float) -> Dictionary:
	app.show_pace(key)
	assert(app.pace_name()==key and not app.room_enabled and app.following)
	await watch(2.4)
	var turns := [0,0]
	var way := [0.,0.]
	var peak := [knee(0),knee(1)]
	var speeds := []
	var low := [180.]
	var high := [0.]
	var air := [0,0]
	await watch(seconds,func(_t):
		speeds.append(b.velocity.length())
		air[0] += int(b.feet[0].air and b.feet[1].air)
		air[1] += 1
		for k in 2:
			var now := knee(k)
			low[0] = minf(low[0],now)
			high[0] = maxf(high[0],now)
			if way[k]==0.:
				if absf(now-peak[k])>1.: way[k] = signf(now-peak[k])
			elif (now-peak[k])*way[k]>0.: peak[k] = now
			elif absf(now-peak[k])>1.:
				turns[k] += 1
				way[k] = -way[k]
				peak[k] = now)
	var strides: float = seconds/(2.*b.step_time()) # parts of a stride count too
	return {"speed":speeds.reduce(func(a,c): return a+c)/speeds.size(),"uneven":speeds.max()-speeds.min(),"turns":maxf(turns[0],turns[1])/strides,"air":air[0]/float(air[1]),"low":low[0],"high":high[0]}

func run():
	root.size = Vector2i(1280,800)
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://pace_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://pace_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	app.open_on_hover = false
	await wait(.5)
	b = app.body
	var bends := []
	var airs := []
	for key in app.PACES:
		var seen: Dictionary = await gait(key,3.)
		print("Pace ",key," ",seen)
		assert(absf(seen.speed-app.PACES[key])<.08*app.PACES[key])
		assert(seen.uneven<.35)
		assert(seen.turns<4.8)
		bends.append(seen.high)
		airs.append(seen.air)
	assert(bends[0]<bends[1]-25. and bends[0]<bends[2]-25.)
	# Walking a foot is always on the floor, running there are moments without one.
	assert(airs[0]==0. and airs[1]>.3 and airs[2]>.3)
	# From a run to a stand.
	app.show_pace("")
	assert(app.pace_name().is_empty())
	var late := [0.]
	await watch(3.4,func(t): if t>2.6: late[0] = maxf(late[0],b.velocity.length()))
	print("Pace stop ",late[0]," walking ",b.walking)
	assert(not b.walking and late[0]<.3)
	# A pose, the room and a step into the studio end the march.
	app.show_pace("Ходьба")
	await watch(1.)
	assert(b.walking)
	app.show_pose("Привітання")
	assert(b.marching==Vector3.ZERO)
	await watch(2.)
	app.show_pace("Пробіжка")
	assert(b.pose_name.is_empty())
	await watch(1.)
	app.set_room(true)
	assert(b.marching==Vector3.ZERO)
	await watch(1.)
	for file in [app.history_path,app.settings_path]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	print("Pace OK")
	quit()
