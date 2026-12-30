extends "res://living/poses_test.gd"
# How it feels: her speed answers to the hand, a crouch keeps the skirt in order, the view
# moves as far as the pointer, and a pose changes her face.

func pace(pixels: float, seconds: float) -> Array: # speed at one third of the time and in the end
	app.reset_view()
	app.set_room(false)
	await watch(1.)
	var wrist: Vector2 = app.camera.unproject_position(b.x[b.WL].lerp(b.x[b.TL],.3))
	lead(wrist,true)
	assert(b.held)
	var seen := [[],[]]
	await watch(seconds,func(t):
		# The hand keeps its distance from her, as when somebody walks in front.
		var at: Vector2 = app.camera.unproject_position(b.x[b.WL].lerp(b.x[b.TL],.3))
		drag_to(at+Vector2(pixels*minf(1.,t*2.),0.))
		if t>seconds*.25 and t<seconds*.4: seen[0].append(b.velocity.length())
		if t>seconds*.8: seen[1].append(b.velocity.length()))
	lead(wrist,false)
	await watch(2.2)
	return seen.map(func(list): return list.reduce(func(a,c): return a+c)/list.size())

func pull_down(particle: int) -> float: # how abruptly the skirt changes its mind
	app.reset_view()
	await watch(1.2)
	var from: Vector2 = app.camera.unproject_position(b.x[particle])
	lead(from,true)
	assert(b.held)
	var cloth = app.cloth
	var memory := [PackedVector3Array(),PackedVector3Array()] # places and speeds a frame ago
	var worst := [0.]
	await watch(3.4,func(t):
		drag_to(from+Vector2(15.*sin(t*2.),minf(t*170.,260.)))
		var now: PackedVector3Array = cloth.shown.slice(0,165) # the skirt comes first
		var dt := maxf(.004,root.get_process_delta_time())
		var speed := PackedVector3Array()
		if memory[0].size():
			for i in now.size(): speed.append((now[i]-memory[0][i])/dt)
		if memory[1].size() and t>1.3:
			for i in now.size(): worst[0] = maxf(worst[0],speed[i].distance_to(memory[1][i]))
		memory[0] = now
		memory[1] = speed)
	print("Crouch ",b.crouch/b.unit)
	assert(b.crouch>1.2*b.unit)
	lead(from,false)
	await watch(1.)
	return worst[0]

func drag_view(by: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = Vector2(640,60)
	event.relative = by
	event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	app._unhandled_input(event)

func shapes() -> Dictionary: return app.life.weights.duplicate()

func apart(a: Dictionary, c: Dictionary) -> float:
	var sum := 0.
	for key in c: sum += absf(c[key]-a.get(key,0.))
	return sum

func run():
	root.size = Vector2i(1280,800)
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://feel_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://feel_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	app.open_on_hover = false
	await wait(.5)
	b = app.body
	# A light pull is a stroll, a strong one makes her hurry, and she gets faster in time.
	var light: Array = await pace(45.,4.5)
	var strong: Array = await pace(190.,6.)
	print("Feel speed: light %.2f %.2f, strong %.2f %.2f"%(light+strong))
	assert(light[1]>.15 and strong[1]>light[1]*1.6 and strong[1]>strong[0]*1.25)
	# The view follows the pointer, also after she has gone somewhere else.
	print("Feel went ",b.offset)
	assert(b.offset.length()>2.)
	await watch(1.)
	var before: Vector2 = app.camera.unproject_position(app.target+app.drift)
	var mark: Vector3 = app.target+app.drift
	for i in 10: drag_view(Vector2(6.,-4.))
	var moved: Vector2 = app.camera.unproject_position(mark)-before
	print("Feel view moved ",moved," by a drag of (60, -40)")
	assert(moved.distance_to(Vector2(60.,-40.))<4.)
	for i in 200: drag_view(Vector2(40.,0.))
	assert(Vector2(app.target.x,app.target.z).length()<=.901)
	# Pulled down by a shoulder or by the head: the skirt lies still.
	app.set_room(true)
	for part in [b.WL,b.H]:
		var worst: float = await pull_down(part)
		print("Feel skirt in a crouch, sudden change ",worst)
		assert(worst<1.5)
	# Every pose has a face. It leaves with the pose, and a chosen one is stronger.
	app.reset_view()
	app.show_pose("")
	await watch(2.)
	var calm := shapes()
	for key in ["Задума","Перемога","Потягнутися"]:
		app.show_pose(key)
		await watch(2.4)
		print("Feel face of '",key,"' ",apart(calm,shapes()))
		assert(apart(calm,shapes())>.9)
	app.express("Смуток")
	await watch(1.2)
	assert(app.life.weights["悲しむ"]>.6 and app.life.weights.get("え",0.)<.05)
	app.show_pose("Привітання")
	await watch(1.2)
	assert(app.life.expression=="Спокій" and app.life.weights["悲しむ"]<.1 and app.life.weights["ワ２"]>.5)
	app.show_pose("")
	await watch(1.6)
	print("Feel face afterwards ",apart(calm,shapes()))
	assert(apart(calm,shapes())<.8)
	for file in [app.history_path,app.settings_path]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	print("Feel OK")
	quit()
