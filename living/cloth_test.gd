extends "res://volume/interaction_test.gd"
# Glass 05: the dress and the hair have weight, lie on the body and come to rest.
var app
var b
var c
var deepest := 0.
var sudden := 0.
var last := PackedVector3Array()
var speed := PackedVector3Array()

func depth(i: int, part: int) -> float:
	var a: Vector3 = c.solid_a[part]
	var z: Vector3 = c.solid_b[part]
	var near := Geometry3D.get_closest_point_to_segment(c.shown[i],a,z)
	var r := lerpf(c.solid_r[part].x,c.solid_r[part].y,near.distance_to(a)/maxf(.0001,a.distance_to(z)))
	return (r-c.shown[i].distance_to(near))/c.scale_now

func watch(seconds: float, motion := Callable()):
	var t := 0.
	while t<seconds:
		if motion.is_valid(): motion.call(t)
		await process_frame
		var dt := root.get_process_delta_time()
		t += dt
		for i in c.count:
			assert(c.shown[i].is_finite())
			if c.free[i]==0: continue
			var parts: Array = {c.SKIRT:[c.THIGH_L,c.THIGH_R],c.TAIL:[c.WAIST,c.CHEST],c.SLEEVE:[c.WAIST,c.CHEST]}.get(c.kind[i],[])
			for part in parts: deepest = maxf(deepest,depth(i,part))

func fastest() -> float:
	var before: PackedVector3Array = c.shown.duplicate()
	var top := 0.
	for k in 20:
		await process_frame
		for i in c.count: top = maxf(top,c.shown[i].distance_to(before[i])/root.get_process_delta_time())
		before = c.shown.duplicate()
	return top

# How far a point is from the place it would have if she were a doll.
func stray(i: int) -> float:
	return c.shown[i].distance_to(c.goal[i])/c.scale_now

func run():
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://cloth_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://cloth_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.8).timeout
	b = app.body
	c = app.cloth
	assert(c!=null and c.sheets.size()==3 and c.tails.size()>=16)
	await watch(1.)
	var calm: float = await fastest()
	print("Cloth calm ",calm)
	assert(calm<.5)

	# Walking swings the hem and the hair.
	var hem: int = c.sheets[0][0]+10*15+7
	var lock: int = c.tails[7]
	# The bows on the heels stream behind a moving foot.
	var bow := -1
	for p in c.bows: bow = p.x if bow<0 or c.rest[p.x].y<c.rest[bow].y else bow
	var swing := [0.,0.,0.]
	var wrist: Vector2 = app.camera.unproject_position(b.x[b.WL])
	press(wrist,true)
	assert(b.held)
	await watch(2.6,func(t):
		pull(wrist+Vector2(minf(t*170.,300.),-20))
		swing[0] = maxf(swing[0],stray(hem))
		swing[1] = maxf(swing[1],stray(lock))
		swing[2] = maxf(swing[2],stray(bow)))
	press(wrist,false)
	print("Cloth walk: hem ",swing[0]," hair ",swing[1]," bow ",swing[2]," deepest ",deepest)
	assert(swing[0]>.25 and swing[1]>.3 and swing[2]>.5)
	assert(deepest<.2)

	# A raised leg takes the skirt along and never looks through it.
	app.reset_view()
	await watch(5.)
	var foot: Vector2 = app.camera.unproject_position(b.at(b.legs[0].z))
	press(foot,true)
	assert(b.held and b.held_foot==0)
	await watch(2.2,func(t): pull(foot+Vector2(minf(t*70.,60.),-minf(t*90.,110.))))
	var knee: Vector3 = b.at(b.legs[0].y)
	var front: int = c.sheets[0][0]+9*15+1
	print("Cloth leg: knee ",knee.y-b.at(b.legs[1].y).y," hem in front of the leg ",(c.shown[front]-b.at(b.legs[0].x)).dot(Vector3.BACK.rotated(Vector3.UP,b.yaw))," deepest ",deepest)
	assert(deepest<.2)
	press(foot,false)
	await watch(3.5)
	calm = await fastest()
	print("Cloth settles ",calm)
	assert(calm<.6)

	# In the studio nothing moves by itself.
	app.toggle_menu()
	app.route(0)
	await create_timer(.4).timeout
	assert(c.paused and c.fresh)
	app.toggle_menu()
	await create_timer(.4).timeout
	assert(not c.fresh)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Cloth OK")
	quit()
