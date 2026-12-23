extends "res://volume/interaction_test.gd"
# Glass 05: joints bend the way joints bend, and she frees an arm that is led behind her.
var app
var b

func pull_to(point: Vector3):
	b.hand = point
	b.moved = true
	b.pointer = app.camera.unproject_position(point)
	b.depth = (point-app.camera.global_position).dot(-app.camera.global_basis.z)

func watch(seconds: float, motion := Callable()):
	var t := 0.
	while t<seconds:
		if motion.is_valid(): motion.call(t)
		await process_frame
		t += root.get_process_delta_time()

# Degrees the drawn upper arm points behind the chest.
func behind(k: int) -> float:
	var arm: Vector3 = b.at(b.arms[k].y)-b.at(b.arms[k].x)
	return rad_to_deg(asin(clampf(-(Basis(b.turn_of(b.chest)).transposed()*arm.normalized()).z,-1.,1.)))

func wrist_bend(k: int) -> float:
	return rad_to_deg((b.x[b.TL+k]-b.x[b.WL+k]).angle_to(b.x[b.WL+k]-b.x[b.EL+k]))

func stretch(k: int) -> float:
	return b.x[b.SL+k].distance_to(b.x[b.WL+k])/(b.links[8+k*3][2]+b.links[9+k*3][2])

func take(k: int) -> Vector3:
	var at := spot(b.x[b.WL+k])
	press(at,true)
	assert(b.held and b.grip.side==k)
	return b.hand

func spot(point: Vector3) -> Vector2:
	return app.camera.unproject_position(point)

func home():
	press(Vector2(900,300),false)
	app.reset_view()
	await watch(4.5)

func run():
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://arm_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://arm_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(1.).timeout
	b = app.body
	for k in 2:
		var side := 1. if k==0 else -1.
		# Led away behind her back she turns after the hand.
		var start: Vector3 = take(k)
		var bend := [0.]
		await watch(3.6,func(t):
			pull_to(start+Vector3(-side*minf(t*.8,1.1),.1,-minf(t*.6,.8)))
			bend[0] = maxf(bend[0],wrist_bend(k)))
		var still := behind(k)
		print("Arm %d led behind: upper arm %.0f degrees back, turned %.0f, wrist %.0f"%[k,still,rad_to_deg(b.yaw),bend[0]])
		assert(still<36. and absf(b.yaw)>.7)
		assert(bend[0]<65.)
		await home()
	# Led along, the arm reaches out to the one who leads.
	var from: Vector3 = take(0)
	var reach := [0.,0]
	await watch(3.,func(t):
		pull_to(from+Vector3(minf(t*.6,1.5),.1,0.))
		if t>1.2:
			reach[0] += stretch(0)
			reach[1] += 1)
	print("Arm stretched while led ",reach[0]/reach[1])
	assert(reach[0]/reach[1]>.86)
	await home()
	# A push moves her, it does not make her wobble.
	var chest: Vector3 = b.x[b.C]
	press(spot(chest),true)
	assert(b.held and b.grip.side<0)
	var held: Vector3 = b.hand
	var lean := [0.]
	var measure := func():
		var back: Vector3 = Basis(Vector3.UP,-b.yaw)*(b.x[b.N]-b.x[b.P])
		lean[0] = maxf(lean[0],absf(rad_to_deg(atan2(back.x,back.y))))
	await watch(1.,func(t):
		pull_to(held+Vector3(sin(t*16.)*.2,0.,0.))
		measure.call())
	press(Vector2(900,300),false)
	await watch(2.,func(_t): measure.call())
	print("Arm shaken, back leans ",lean[0])
	assert(lean[0]<4.)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Arm OK")
	quit()
