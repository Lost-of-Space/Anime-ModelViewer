extends "res://living/clips_test.gd"
# Ready poses: she takes them by herself, stays alive in them and can still be led.
var app
var b
var fastest := 0.
var before := []

func watch(seconds: float, move := Callable()):
	var t := 0.
	before = []
	while t<seconds:
		await process_frame
		var dt: float = root.get_process_delta_time()
		t += dt
		if move.is_valid(): move.call(t)
		var hands := [b.x[b.WL]-b.x[b.P],b.x[b.WR]-b.x[b.P]]
		if before.size():
			for k in 2: fastest = maxf(fastest,hands[k].distance_to(before[k])/maxf(dt,.004))
		before = hands

func inside_body() -> float: # centimetres of an arm inside the torso or head
	var worst := 0.
	for k in 2:
		for s in [[b.EL+k,b.WL+k,.5],[b.EL+k,b.WL+k,1.],[b.WL+k,b.TL+k,.6],[b.WL+k,b.TL+k,1.]]:
			var p: Vector3 = b.x[s[0]].lerp(b.x[s[1]],s[2])
			for w in b.solids(): worst = maxf(worst,w[2]-p.distance_to(Geometry3D.get_closest_point_to_segment(p,w[0],w[1])))
	return worst*80.

# How far a wrist is from its place, in units of the body.
func miss(k: int) -> float:
	var wanted: Dictionary = b.Poses.arm(b.pose,k)
	if wanted.is_empty() or wanted.has("sway"): return 0.
	var place: Vector3 = b.x[b.SL+k]+b.trunk_frame()*b.targets[k]
	return b.x[b.WL+k].distance_to(place)/b.unit

func lead(point: Vector2, down: bool):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	event.pressed = down
	root.push_input(event,true)

func drag_to(point: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = point
	event.global_position = point
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func run():
	root.size = Vector2i(1280,800)
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://poses_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://poses_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	app.open_on_hover = false
	await wait(.5)
	b = app.body
	press(KEY_P)
	await watch(.8)
	assert(app.poses.ready_ones[""].button_pressed)
	# One after another, straight from the last pose into the next.
	for key in b.Poses.LIST:
		fastest = 0.
		app.poses.list.ensure_control_visible(app.poses.ready_ones[key])
		await wait(.35)
		click(app.poses.ready_ones[key])
		assert(b.pose_name==key and app.poses.ready_ones[key].button_pressed)
		await watch(3.1)
		# A timed reach can still be lifting the wrist at 3.1 s. Keep
		# tracking peak speed, then sample jitter after the reach settles.
		for i in b.acts.size():
			if b.acts[i]<=0.: continue
			var beat: Dictionary = b.pose.beats[i]
			if b.Poses.arm(beat,0).has("wrist"):
				await watch(maxf(0.,b.beats[i]+beat.last-b.pose_age)+.3)
		var rate := fastest
		var off := maxf(miss(0),miss(1))
		# At rest she breathes, nothing shivers: the path of a hand stays short.
		var path := 0.
		var turns := 0
		var was := Vector3.ZERO
		var point: Vector3 = b.x[b.WL]
		for i in 60:
			await process_frame
			var step: Vector3 = b.x[b.WL]-point
			point = b.x[b.WL]
			path += step.length()
			if step.length()>.0004 and step.dot(was)<0.: turns += 1
			was = step
		var deep := inside_body()
		print("%s: off %.2f, fastest %.2f, path at rest %.4f, turns %d, inside %.2f cm, away %.2f"%[key,off,rate,path,turns,deep,b.offset.length()])
		assert(off<1.3 and rate<3.2 and path<.12 and turns<4 and deep<.8 and b.offset.length()<.3 and not b.held)
	# Pressing the same one again sets her free, and the arms come down.
	app.poses.list.ensure_control_visible(app.poses.ready_ones["Т-поза"])
	await wait(.35)
	click(app.poses.ready_ones["Т-поза"])
	await watch(1.8)
	assert(b.pose_name=="" and app.poses.ready_ones[""].button_pressed)
	print("Poses let go: hands ",b.x[b.WL].y-b.x[b.P].y," ",b.x[b.WR].y-b.x[b.P].y)
	for k in 2: assert(b.hold[k]==0. and b.x[b.WL+k].y<b.x[b.P].y+.08)
	# Behind the back and free again: around the body, not through it.
	var deepest := 0.
	for next in ["Задума","Реверанс",""]:
		app.show_pose("Руки за спиною")
		await watch(2.2)
		fastest = 0.
		app.show_pose(next)
		await watch(1.8,func(_t): deepest = maxf(deepest,inside_body()))
		print("Poses from behind the back to '",next,"' ",deepest," cm inside, fastest ",fastest)
		assert(deepest<1.2 and fastest<4. and maxf(miss(0),miss(1))<.8)
	# Her hand is taken in the middle of a pose. The other one stays on the hip, and when
	# she is let go the first one returns.
	app.show_pose("Руки на поясі")
	await watch(3.)
	var other := miss(0)
	var wrist: Vector2 = app.camera.unproject_position(b.x[b.WR].lerp(b.x[b.TR],.3))
	lead(wrist,true)
	assert(b.held and b.grip.side==1)
	fastest = 0.
	await watch(2.6,func(t): drag_to(wrist+Vector2(-minf(t*150.,300.),-20.)))
	print("Poses led ",b.offset," steps ",b.steps," taken ",miss(1)," other ",other," -> ",miss(0)," fastest ",fastest)
	assert(b.steps>=2 and b.offset.x<-.2 and miss(1)>2. and miss(0)<1.4 and b.hold[1]==0.)
	lead(wrist+Vector2(-300,-20),false)
	await watch(4.2)
	print("Poses after leading ",miss(0)," ",miss(1)," speed ",b.velocity.length())
	assert(not b.held and miss(0)<.6 and miss(1)<.6 and b.velocity.length()<.2)
	for file in [app.history_path,app.settings_path]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	print("Poses OK")
	quit()
