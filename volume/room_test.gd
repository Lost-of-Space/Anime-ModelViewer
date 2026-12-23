extends "res://volume/interaction_test.gd"

func shot(name: String):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/"+name+".png")

func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://room_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://room_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.8).timeout
	await shot("room")
	assert(app.balance.legs.size()==2)
	assert(not app.room.groups[3].visible and app.room.groups[1].visible)
	var arm: Vector3i = app.touch.arms[0]
	var wrist: Vector2 = app.point(arm.z)
	press(wrist,true)
	pull(app.point(arm.x)+Vector2(308,32))
	await create_timer(.18).timeout
	await shot("lean")
	print("Lean ",app.balance.lean," ",app.balance.offset)
	assert(app.balance.lean.x>.08 and app.balance.offset.is_zero_approx())
	await create_timer(.25).timeout
	await shot("stride")
	print("Stride ",app.balance.offset," ",app.balance.progress)
	assert(app.balance.progress<1. and app.life.strength>.4)
	await create_timer(.65).timeout
	press(wrist,false)
	await create_timer(1.7).timeout
	print("Settled ",app.balance.offset)
	assert(app.balance.offset.x>.15 and app.balance.lean.is_zero_approx())
	await shot("stepped")
	app.reset_view()
	await create_timer(2.4).timeout
	assert(app.balance.offset.length()<.015)
	var chest: Vector2 = app.point(app.touch.chest)
	press(chest,true)
	assert(app.touch.chain.x==app.touch.chest)
	for i in 10: app.touch.move_depth(-1.)
	await create_timer(.95).timeout
	press(chest,false)
	await create_timer(.65).timeout
	print("Forward ",app.balance.offset)
	assert(app.balance.offset.z>.15)
	await shot("forward")
	app.yaw = PI*.5
	app.update_camera()
	await create_timer(.25).timeout
	assert(not app.room.groups[4].visible and app.room.groups[2].visible)
	await shot("room_side")
	app.set_room(false)
	assert(not app.room.visible)
	DirAccess.remove_absolute(app.settings_path)
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	print("Room OK")
	quit()
