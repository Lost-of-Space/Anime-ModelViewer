extends "res://volume/room_test.gd"

func wait(seconds: float):
	await create_timer(seconds).timeout

func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://presence_%d.json"%OS.get_process_id()
	app.settings_path = "user://presence_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await wait(.8)
	var touch = app.touch
	var mind = app.presence
	var life = app.life
	var arm: Vector3i = touch.arms[0]
	assert(life.fingers.size()==28)
	var curl := func() -> float:
		var sum := 0.
		for f in life.fingers:
			if f.wrist==arm.z: sum += f.curl
		return sum
	var open: float = curl.call()

	# A slow hand is held and followed with the eyes, without alarm.
	var wrist: Vector2 = app.point(arm.z)
	press(wrist,true)
	assert(mind.startle<=.31)
	for i in 40:
		pull(wrist+Vector2(i*1.2,-i*.8))
		await process_frame
	await wait(.4)
	print("Presence gentle ",mind.focus," startle ",mind.startle," comfort ",mind.comfort," curl ",open," -> ",curl.call())
	assert(mind.focus=="contact" and life.look.x>.05)
	assert(mind.startle<.2 and mind.comfort>.05)
	assert(curl.call()>open*1.6)
	assert(app.balance.offset.is_zero_approx())

	# Taking the head must not snap the arm that is still on its way down.
	pull(wrist+Vector2(60,-150))
	await wait(.6)
	press(app.point(arm.z),false)
	await process_frame
	var before: Vector2 = app.point(arm.z)
	var face: Vector2 = app.camera.unproject_position(touch.world(touch.pos(touch.head))+Vector3.UP*.1)
	press(face,true)
	await process_frame
	assert(touch.chain.x==touch.head and touch.fades.size()==1)
	assert(app.point(arm.z).distance_to(before)<25. and before.distance_to(wrist)>60.)

	# Stroking the head closes her eyes. Settling the arm continues meanwhile.
	for i in 24:
		pull(face+Vector2(sin(i*.5)*22,-4))
		await wait(.08)
	var skin: MeshInstance3D = app.rig.get_node("Face")
	var smile: float = skin.get_blend_shape_value(skin.find_blend_shape_by_name("笑い"))
	print("Presence petting ",mind.petting," closed ",smile," fades ",touch.fades.size())
	assert(mind.petting>.7 and smile>.5 and touch.fades.is_empty())
	press(face,false)
	await wait(1.4)
	assert(mind.petting<.3)

	# A sudden pull startles her. It passes on its own.
	press(app.point(arm.z),true)
	await process_frame
	pull(app.point(arm.x)+Vector2(230,-60))
	var peak := 0.
	for i in 12:
		await process_frame
		peak = maxf(peak,mind.startle)
	press(Vector2(900,300),false)
	await wait(2.6)
	print("Presence startle ",peak," -> ",mind.startle)
	assert(peak>.6 and mind.startle==0.)

	# Left alone, she shifts her weight, but does not keep shuffling.
	var steps: int = app.balance.steps
	await wait(6.)
	print("Presence idle weight ",app.balance.weight.value.x," steps ",app.balance.steps-steps)
	assert(absf(app.balance.weight.value.x)>.3 and app.balance.steps-steps<=5)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Presence OK")
	quit()
