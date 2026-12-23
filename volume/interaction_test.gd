extends SceneTree

func _initialize():
	run.call_deferred()

func press(point: Vector2,down: bool,alt:=false):
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.alt_pressed = alt
	root.push_input(event,true)

func pull(point: Vector2):
	var event := InputEventMouseMotion.new()
	event.position = point
	event.relative = Vector2(10,5)
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://hand_test_%d.json" % OS.get_process_id()
	app.settings_path = "user://hand_test_%d.cfg" % OS.get_process_id()
	root.add_child(app)
	await create_timer(.55).timeout
	for sample in 2:
		if sample==1:
			app.demo()
			await create_timer(.2).timeout
		var rig: Skeleton3D = app.rig
		assert(app.touch.arms.size()==2)
		for arm in app.touch.arms:
			var wrist: Vector2 = app.point(arm.z)
			var target: Vector2 = app.point(arm.x)+(wrist-app.point(arm.x))*Vector2(.84,-.64)
			var yaw: float = app.yaw
			press(wrist,true)
			assert(app.touch.held)
			pull(target)
			await create_timer(.42).timeout
			print("Arm ",arm," ",wrist," -> ",app.point(arm.z)," goal ",target)
			assert(app.point(arm.z).distance_to(target)<6.)
			assert(app.yaw==yaw)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/hand%d.png"%arm.x)
			var zoom: float = app.distance
			var depth: float = app.touch.depth
			var wheel := InputEventMouseButton.new()
			wheel.position = target
			wheel.pressed = true
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP
			root.push_input(wheel,true)
			assert(app.touch.depth<depth and app.distance==zoom)
			pull(Vector2(10,10))
			await create_timer(.22).timeout
			assert(app.touch.pos(arm.x).distance_to(app.touch.pos(arm.z))<=app.touch.radius*1.001)
			press(target,false)
			assert(app.point(arm.z).distance_to(wrist)>20.)
			await create_timer(1.35).timeout
			# Vivian returns to a breathing pose, the robot to exactly where it was.
			assert(app.point(arm.z).distance_to(wrist)<(12. if sample==0 else .1))
			assert(not app.touch.held and app.touch.fades.is_empty())
			press(wrist,true,true)
			assert(not app.touch.held)
			press(wrist,false,true)
		var arm: Vector3i = app.touch.arms[0]
		app.angles[arm.y] = Vector3(12,5,-20)
		app.apply_joint(arm.y)
		var posed := rig.get_bone_pose_rotation(arm.y)
		var elbow: Vector2 = app.point(arm.y)
		press(elbow,true)
		await create_timer(.08).timeout
		assert(app.touch.held and rig.get_bone_pose_rotation(arm.y).is_equal_approx(posed))
		pull(elbow+Vector2(40,-60))
		await create_timer(.14).timeout
		app.touch.release()
		await create_timer(1.35).timeout
		assert(rig.get_bone_pose_rotation(arm.y).is_equal_approx(posed))
		var neck: int = app.touch.head
		var face: Vector2 = app.camera.unproject_position(app.touch.world(app.touch.pos(neck))+Vector3.UP*.096)
		var initial := rig.get_bone_pose_rotation(neck)
		press(face,true)
		pull(face+Vector2(90,-24))
		await create_timer(.2).timeout
		assert(rig.get_bone_pose_rotation(neck).angle_to(initial)>.1)
		press(face,false)
		await create_timer(1.35).timeout
		assert(rig.get_bone_pose_rotation(neck).is_equal_approx(initial))
	print("Interaction OK")
	if FileAccess.file_exists(app.history_path): DirAccess.remove_absolute(app.history_path)
	quit()
