extends "res://volume/interaction_test.gd"
# Scenes and camera: the open floor has no end, the camera keeps her in the picture,
# moving the world back to the middle is not visible.

func wait(seconds: float): await create_timer(seconds).timeout

# A spot of the floor pattern to watch. The pattern repeats every 16 m, so half a
# period is kept on both sides: walking past its edge must not look like a jump.
var spot := Vector2.ZERO
func choose_spot(app):
	var o: Vector2 = app.open_floor.origin
	spot = Vector2(app.body.offset.x-o.x-8.,app.body.offset.z-o.y-8.)

# Where things are on the screen and relative to her, so a moved world must not matter.
func portrait_of(app) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in app.body.COUNT: result.append(app.camera.unproject_position(app.body.x[i]))
	for f in app.body.feet: result.append(app.camera.unproject_position(f.place))
	for i in range(0,app.cloth.count,9): result.append(app.camera.unproject_position(app.cloth.x[i]))
	var o: Vector2 = app.open_floor.origin+spot
	result.append(app.camera.unproject_position(Vector3(app.body.offset.x-fposmod(app.body.offset.x-o.x,16.),-1.,app.body.offset.z-fposmod(app.body.offset.z-o.y,16.))))
	return result

func apart(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var worst := 0.
	for i in a.size(): worst = maxf(worst,a[i].distance_to(b[i]))
	return worst

func on_screen(app, i: int) -> Vector2:
	return app.camera.unproject_position(app.body.x[i])/app.get_viewport().get_visible_rect().size

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://scene_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://scene_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	app.open_on_hover = false
	await wait(.8)
	var b = app.body

	# The menu page picks the scene and shows which one is on.
	app.toggle_menu()
	app.route(5)
	assert(app.menu.scenes.visible and app.menu.room_card.button_pressed)
	app.menu.open_card.pressed.emit()
	assert(not app.room.visible and app.open_floor.visible and app.menu.open_card.button_pressed)
	app.toggle_menu()
	await wait(.5)

	# Led by the hand with the cursor standing still she walks on and on.
	for follow in [false,true]:
		app.set_following(follow)
		app.reset_view()
		await wait(1.2)
		var travelled := 0.
		var before: Vector3 = b.offset
		var wrist: Vector2 = app.camera.unproject_position(b.x[b.WL])
		press(wrist,true)
		pull(wrist+Vector2(260 if follow else 400,-30))
		var widest := 0.
		var shake := 0.
		var last := Vector2.ZERO
		var glide := Vector2.ZERO
		var middle := 0.
		for i in 60*7:
			if i==60*5: middle = travelled
			await process_frame
			travelled += Vector2(b.offset.x-before.x,b.offset.z-before.z).length()
			before = b.offset
			widest = maxf(widest,absf(on_screen(app,b.C).x-.5))
			var eye := Vector2(app.drift.x,app.drift.z)
			if i>200: shake = maxf(shake,((eye-last)-glide).length())
			glide = eye-last
			last = eye
		print("Scene follow ",follow," travelled ",travelled," in the end ",travelled-middle," off centre ",widest," lag ",(b.offset-app.drift).length()," camera jerk ",shake)
		assert(b.held and travelled>2. and travelled-middle>.5 and widest<.42)
		assert((b.offset-app.drift).length()<(.75 if follow else 1.6) and shake<.012)
		# Mid step, hand in hand: carry the world a long way. The picture stays.
		if follow:
			choose_spot(app)
			var was := portrait_of(app)
			var moving: Vector3 = b.com_speed
			app.move_world(Vector3(-137.4,0.,61.7))
			print("Scene shift ",apart(was,portrait_of(app))," px")
			assert(apart(was,portrait_of(app))<.2)
			var rough := 0.
			for i in 30:
				was = portrait_of(app)
				await process_frame
				rough = maxf(rough,apart(was,portrait_of(app)))
			print("Scene after shift ",rough," px per frame, speed ",moving.length()," -> ",b.com_speed.length())
			assert(rough<40. and absf(moving.length()-b.com_speed.length())<.5 and b.held)
		press(wrist,false)
		await wait(1.)

	# Very far away she is brought back by herself.
	app.move_world(Vector3(60.,0.,0.)-b.offset)
	await wait(.3)
	print("Scene far ",b.offset.length())
	assert(b.offset.length()<10.)

	# F: the camera comes to her, she does not walk back to where she began.
	var paces: int = b.steps
	app.reset_view()
	await wait(2.5)
	print("Scene centre ",b.offset.length()," ",(b.offset-app.drift).length()," steps ",b.steps-paces)
	assert(b.offset.length()<.3 and (b.offset-app.drift).length()<.12)

	# The room is built around her.
	app.move_world(Vector3(7.,0.,-5.))
	app.set_room(true)
	assert(b.offset.length()<.01 and app.room.visible and not app.open_floor.visible)
	await wait(.5)
	var wrist: Vector2 = app.camera.unproject_position(b.x[b.WL])
	press(wrist,true)
	pull(wrist+Vector2(420,-30))
	await wait(4.)
	press(wrist,false)
	print("Scene room edge ",b.offset)
	assert(b.offset.x<b.ROOM.x+.4)

	# Both choices are remembered.
	var config := ConfigFile.new()
	assert(config.load(app.settings_path)==OK)
	assert(config.get_value("camera","follow") and config.get_value("scene","room"))
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Scene OK")
	quit()
