extends "res://volume/interaction_test.gd"
# Glass 05: she is one solid body that is held, not a picture that is peeled off.

var app
var b
var deepest := 0.
var fastest := 0.
var tallest := 0.
var slid := 0.
var before: PackedVector3Array
var planted := [Vector3.ZERO,Vector3.ZERO]

func inside_body() -> float: # centimetres of arm inside the torso or head
	var worst := 0.
	for k in 2:
		for s in [[b.EL+k,b.WL+k,.5],[b.EL+k,b.WL+k,1.],[b.WL+k,b.TL+k,.6],[b.WL+k,b.TL+k,1.]]:
			var p: Vector3 = b.x[s[0]].lerp(b.x[s[1]],s[2])
			for w in b.solids(): worst = maxf(worst,w[2]-p.distance_to(Geometry3D.get_closest_point_to_segment(p,w[0],w[1])))
	return worst*80.

func watch(seconds: float, move := Callable()):
	var t := 0.
	while t<seconds:
		await process_frame
		var dt: float = root.get_process_delta_time()
		t += dt
		if move.is_valid(): move.call(t)
		deepest = maxf(deepest,inside_body())
		for i in b.COUNT:
			assert(b.x[i].is_finite())
			if before.size(): fastest = maxf(fastest,b.x[i].distance_to(before[i])/maxf(dt,.004))
		before = b.x.duplicate()
		tallest = maxf(tallest,rad_to_deg((b.x[b.N]-b.x[b.P]).angle_to(Vector3.UP)))
		for k in 2:
			var foot = b.feet[k]
			if foot.lift<=0. and b.swinging!=k and b.held_foot!=k and planted[k]!=Vector3.INF: slid = maxf(slid,foot.place.distance_to(planted[k]))
			planted[k] = foot.place if foot.lift<=0. and b.swinging!=k and b.held_foot!=k else Vector3.INF

func spot(p: Vector3) -> Vector2: return app.camera.unproject_position(p)

func rest():
	press(Vector2(900,300),false)
	await watch(1.6)
	app.reset_view()
	for i in 24:
		await watch(.5)
		if i>2 and not b.walking and b.swinging<0 and b.foot_center(0).distance_to(b.home_spot(0))+b.foot_center(1).distance_to(b.home_spot(1))<.06: break

func run():
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://touch_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://touch_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.5).timeout
	b = app.body
	assert(b!=null and app.touch==b and app.balance==b)
	planted = [b.feet[0].place,b.feet[1].place]
	await watch(1.)
	assert(b.offset.length()<.03 and b.steps==0)

	# Everything that looks like her can be touched.
	var parts := {"hand":b.x[b.WL].lerp(b.x[b.TL],.5),"forearm":b.x[b.EL].lerp(b.x[b.WL],.5),"head":b.x[b.H]+Vector3.UP*.06,"chest":b.x[b.C],"shin":b.at(b.legs[0].y).lerp(b.at(b.legs[0].z),.5),"foot":b.at(b.legs[1].z)}
	for key in parts:
		assert(not b.find(app.camera,spot(parts[key])).is_empty(),"Cannot touch "+key)

	# A light pull moves the arm. It does not make her walk.
	var wrist := spot(b.x[b.WL])
	press(wrist,true)
	assert(b.held)
	await watch(1.2,func(t): pull(wrist+Vector2(minf(t*60.,45.),-minf(t*60.,40.))))
	print("Touch light ",b.offset," steps ",b.steps)
	assert(b.offset.length()<.06 and b.steps==0)
	await rest()

	# Led by the hand she comes along on her own feet and stays where she was left.
	wrist = spot(b.x[b.WL])
	press(wrist,true)
	await watch(3.,func(t): pull(wrist+Vector2(minf(t*160.,330.),-20)))
	var led: Vector3 = b.offset
	var heading: float = b.yaw
	press(Vector2(900,300),false)
	await watch(1.8)
	print("Touch led ",led," left at ",b.offset," steps ",b.steps," speed ",b.velocity.length())
	assert(led.x>.3 and b.steps>=3 and b.offset.x>.3)
	assert(b.velocity.length()<.4 and not b.walking)
	await watch(3.)
	print("Touch settled ",b.velocity.length()," facing ",b.yaw)
	assert(b.velocity.length()<.12 and absf(angle_difference(heading,b.yaw))<.5 and b.offset.x>.3)
	await rest()
	print("Touch home, feet off by ",b.foot_center(0).distance_to(b.home_spot(0))," ",b.foot_center(1).distance_to(b.home_spot(1))," hips ",b.offset.length()," weight ",b.weight)
	assert(b.foot_center(0).distance_to(b.home_spot(0))<.1 and b.foot_center(1).distance_to(b.home_spot(1))<.1)

	# The arm goes around the body, never through it.
	wrist = spot(b.x[b.WL])
	press(wrist,true)
	deepest = 0.
	await watch(2.4,func(t): pull(wrist+Vector2(-minf(t*150.,230.),-70-20*sin(t*3))))
	print("Touch across ",deepest,"cm, wrist ",b.x[b.WL]-b.x[b.C])
	assert((b.x[b.WL]-b.x[b.C]).rotated(Vector3.UP,-b.yaw).z>.05)
	await rest()

	# Head and foot answer the hand, and she keeps her feet.
	var face := spot(b.x[b.H]+Vector3.UP*.06)
	press(face,true)
	assert(b.zone==b.Zone.HEAD)
	await watch(1.2,func(t): pull(face+Vector2(sin(t*4)*40,-4)))
	await rest()
	var ankle := spot(b.at(b.legs[0].z))
	press(ankle,true)
	assert(b.held_foot==0)
	await watch(1.2,func(t): pull(ankle+Vector2(minf(t*90.,60.),-minf(t*90.,60.))))
	print("Touch foot lift ",b.feet[0].lift)
	assert(b.feet[0].lift>.04)
	await rest()
	assert(absf(angle_difference(b.yaw,0.))<.3)
	assert(b.feet[0].lift<=0. and b.feet[1].lift<=0.)

	print("Touch inside ",deepest,"cm tilt ",tallest," speed ",fastest," slide ",slid)
	assert(deepest<.6 and tallest<30. and slid<.004)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Touch OK")
	quit()
