extends SceneTree
# Poses and animations of a real GLB: written to disk here, opened the way a user does it.
func _initialize(): run.call_deferred()

func turn(animation: Animation, bone: String, keys: Array):
	var t := animation.add_track(Animation.TYPE_ROTATION_3D)
	animation.track_set_path(t,"Rig:"+bone)
	for k in keys: animation.rotation_track_insert_key(t,k[0],Quaternion.from_euler(k[1]))

# One mesh with weights, or the file would hold loose parts instead of a skeleton.
func skin_robot(rig: Skeleton3D):
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for socket in rig.get_children():
		for piece in socket.get_children():
			var arrays: Array = piece.mesh.get_mesh_arrays()
			var place: Transform3D = rig.get_bone_global_pose(socket.bone_idx)*piece.transform
			for i in arrays[Mesh.ARRAY_INDEX]:
				tool.set_normal((place.basis.inverse().transposed()*arrays[Mesh.ARRAY_NORMAL][i]).normalized())
				tool.set_color(piece.material_override.albedo_color)
				tool.set_bones(PackedInt32Array([socket.bone_idx,0,0,0]))
				tool.set_weights(PackedFloat32Array([1.,0.,0.,0.]))
				tool.add_vertex(place*arrays[Mesh.ARRAY_VERTEX][i])
		rig.remove_child(socket)
		socket.free()
	tool.index()
	var body := MeshInstance3D.new()
	body.mesh = tool.commit()
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	body.mesh.surface_set_material(0,paint)
	body.skin = rig.create_skin_from_rest_transforms()
	rig.add_child(body)
	body.skeleton = NodePath("..")

func write_model(path: String):
	var holder := Node3D.new()
	root.add_child(holder)
	var rig = preload("res://robot.gd").new()
	rig.name = "Rig"
	holder.add_child(rig)
	skin_robot(rig)
	var player := AnimationPlayer.new()
	holder.add_child(player)
	var library := AnimationLibrary.new()
	var wave := Animation.new()
	wave.length = 1.6
	turn(wave,"Плече R",[[0.,Vector3(0,0,-2.4)],[1.6,Vector3(0,0,-2.4)]])
	turn(wave,"Лікоть R",[[0.,Vector3(0,0,-.5)],[.8,Vector3(0,0,.6)],[1.6,Vector3(0,0,-.5)]])
	library.add_animation("Armature|Wave_Hello",wave)
	var squat := Animation.new()
	squat.length = 2.
	for s in ["L","R"]:
		turn(squat,"Стегно "+s,[[0.,Vector3.ZERO],[1.,Vector3(-1.1,0,0)],[2.,Vector3.ZERO]])
		turn(squat,"Коліно "+s,[[0.,Vector3.ZERO],[1.,Vector3(1.7,0,0)],[2.,Vector3.ZERO]])
	var t := squat.add_track(Animation.TYPE_POSITION_3D)
	squat.track_set_path(t,"Rig:Таз")
	for k in [[0.,.88],[1.,.62],[2.,.88]]: squat.position_track_insert_key(t,k[0],Vector3.UP*k[1])
	library.add_animation("Armature|Squat|BaseLayer",squat)
	var up := Animation.new()
	up.length = .001
	for s in [["L",1.],["R",-1.]]: turn(up,"Плече "+s[0],[[0.,Vector3(0,0,2.7*s[1])]])
	library.add_animation("Arms_Up",up)
	# Some exporters write a pose as a second of standing still.
	var bow := Animation.new()
	bow.length = 1.
	turn(bow,"Тулуб",[[0.,Vector3(.7,0,0)],[1.,Vector3(.7,0,0)]])
	library.add_animation("Bow",bow)
	player.add_animation_library("",library)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	assert(doc.append_from_scene(holder,state)==OK)
	assert(doc.write_to_filesystem(state,path)==OK)
	holder.free()

func wait(seconds: float):
	await create_timer(seconds).timeout

func press(code: Key):
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	root.push_input(key,true)

func click(button: Control):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = button.get_global_transform()*(button.size*.5)
	event.global_position = event.position
	for down in [true,false]:
		event.pressed = down
		root.push_input(event.duplicate(),true)

func pose_of(app) -> Array:
	var list := []
	for i in app.rig.get_bone_count(): list.append(app.rig.get_bone_global_pose(i))
	return list

func run():
	var shots: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else ""
	var path := "user://clips_test_%d.glb"%OS.get_process_id()
	write_model(path)
	root.size = Vector2i(1280,800)
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://clips_test_%d.json"%OS.get_process_id()
	app.settings_path = "user://clips_test_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	app.open_on_hover = false
	await wait(.5)
	# The right panel has two pages. Vivian's file brings nothing, her page has the ready poses.
	assert(app.rig.has_meta("brow_shapes") and app.clips.clips.is_empty())
	press(KEY_P)
	await wait(.6)
	assert(app.opened and app.posing and app.poses.is_visible_in_tree() and not app.rows[0].visible)
	assert(app.poses.grid.is_visible_in_tree() and not app.poses.note.visible and not app.poses.controls.visible)
	click(app.camera_tab)
	await wait(.3)
	assert(app.opened and not app.posing and app.rows[0].is_visible_in_tree() and not app.poses.visible)
	click(app.poses_tab)
	await wait(.3)
	assert(app.posing and app.poses.is_visible_in_tree() and not app.rows[0].visible)
	press(KEY_P)
	await wait(.4)
	assert(not app.opened)
	app.open_model(ProjectSettings.globalize_path(path))
	await wait(.7)
	var names: Array = app.clips.clips.map(func(c): return [c.title,c.still])
	print("Clips ",names," body ",app.body!=null)
	assert(["Wave Hello",false] in names and ["Squat",false] in names and ["Arms Up",true] in names and ["Bow",true] in names and names.size()==4)
	var at := func(title): return names.find_custom(func(n): return n[0]==title)
	press(KEY_P)
	await wait(.6)
	assert(app.opened and app.posing and app.poses.chips.size()==4)
	await snap(shots,"open")
	var standing := pose_of(app)
	# A pose: the change is gradual and then holds still.
	await choose(app,at.call("Arms Up"))
	await wait(.8)
	assert(app.clips.chosen().title=="Arms Up" and not app.clips.playing and not app.poses.controls.visible)
	var shoulder := find(app.rig,"Плече L")
	var elbow := find(app.rig,"Лікоть L")
	assert(app.rig.get_bone_global_pose(elbow).origin.y>app.rig.get_bone_global_pose(shoulder).origin.y+.15)
	await snap(shots,"pose")
	# She belongs to the pose now, a drag on her turns the camera.
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_LEFT
	drag.position = app.camera.unproject_position(app.rig.global_transform*app.rig.get_bone_global_pose(find(app.rig,"Тулуб")).origin)
	for down in [true,false]:
		drag.pressed = down
		root.push_input(drag.duplicate(),true)
		assert(not app.touch.held)
	# An animation runs, loops, pauses and follows the ruler.
	await choose(app,at.call("Squat"))
	await wait(.6)
	assert(app.clips.playing and app.poses.controls.is_visible_in_tree())
	# The page lies still while the time runs.
	var places := places_of(app)
	for i in 30:
		await process_frame
		var now := places_of(app)
		for k in now.size(): assert(now[k].is_equal_approx(places[k]),"The page trembles")
	var hips := find(app.rig,"Таз")
	click(app.poses.start)
	assert(not app.clips.playing)
	app.poses.ruler.value = 1.
	await wait(.5)
	assert(absf(app.clips.time-1.)<.002 and app.rig.get_bone_global_pose(hips).origin.y<.65)
	await snap(shots,"animation")
	click(app.poses.start)
	await wait(1.5)
	assert(app.clips.playing and app.clips.time<.8)
	# Changing in the middle never jumps.
	var most := 0.
	await choose(app,at.call("Wave Hello"),false)
	var last := shown(app,elbow)
	click(app.poses.chips[at.call("Wave Hello")])
	for i in 30:
		await process_frame
		var now := shown(app,elbow)
		most = maxf(most,now.distance_to(last)/maxf(root.get_process_delta_time(),.004))
		last = now
	print("Clips fastest move while changing ",most," per second")
	assert(app.clips.chosen().title=="Wave Hello" and most<6.)
	# Letting go: every bone returns, position included, and she lives again.
	click(app.poses.finish)
	await wait(1.)
	assert(app.clips.current<0 and not app.poses.controls.visible)
	var worst := 0.
	var now := pose_of(app)
	for i in now.size(): worst = maxf(worst,now[i].origin.distance_to(standing[i].origin))
	print("Clips back to standing within ",worst)
	assert(worst<.06)
	# A ready pose and one from the file exclude each other.
	app.show_clip(at.call("Bow"))
	app.poses.list.scroll_vertical = 0
	await wait(.2)
	app.poses.list.ensure_control_visible(app.poses.ready_ones["Руки на поясі"])
	await wait(.35)
	click(app.poses.ready_ones["Руки на поясі"])
	assert(app.clips.current<0 and app.pose_name()=="Руки на поясі" and app.poses.ready_ones["Руки на поясі"].button_pressed)
	await wait(.6)
	app.show_clip(at.call("Bow"))
	assert(app.pose_name()=="" and app.poses.chips[at.call("Bow")].button_pressed and not app.poses.ready_ones["Руки на поясі"].button_pressed)
	# A pose replaces an animation.
	app.show_clip(at.call("Squat"))
	await wait(.5)
	assert(app.clips.current>=0)
	app.show_pose("Т-поза")
	await wait(.2)
	assert(app.pose_name()=="Т-поза" and app.clips.current<0)
	app.show_clip(at.call("Squat"))
	# Another model in the middle of an animation.
	app.open_vivian(false)
	await wait(.5)
	assert(app.clips.clips.is_empty() and app.poses.chips.is_empty() and app.poses.from_file.get_child_count()==0 and app.clips.current<0)
	assert(not app.poses.controls.visible and app.poses.ready_ones[""].button_pressed)
	for file in [path,app.history_path,app.settings_path]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	print("Clips OK")
	quit()

# Scrolls to a button the way a user has to, and presses it.
func choose(app, index: int, now := true):
	app.poses.list.ensure_control_visible(app.poses.chips[index])
	await process_frame
	await process_frame
	if now: click(app.poses.chips[index])

func places_of(app) -> Array:
	var list := [app.card.get_global_transform().origin]
	for c in app.poses.chips+[app.poses.start,app.poses.ruler,app.poses.clock,app.poses.again,app.poses.finish]:
		list.append(c.get_global_transform().origin)
		list.append(c.size)
	return list

func shown(app, bone: int) -> Vector3:
	var rig: Skeleton3D = app.rig
	var melt = app.clips.melts[0]
	if not melt.active or melt.shown.is_empty(): return rig.global_transform*rig.get_bone_global_pose(bone).origin
	var pose := Transform3D.IDENTITY
	while bone>=0:
		pose = melt.shown[bone]*pose
		bone = rig.get_bone_parent(bone)
	return rig.global_transform*pose.origin

func find(rig: Skeleton3D, title: String) -> int:
	for i in rig.get_bone_count():
		if rig.get_bone_name(i).replace("_"," ")==title: return i
	return -1

func snap(folder: String, title: String):
	if folder.is_empty(): return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(folder+"/clips_"+title+".png")
