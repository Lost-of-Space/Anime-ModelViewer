extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://proportions_test.json"
	app.settings_path = "user://proportions_test.cfg"
	root.add_child(app)
	await create_timer(.32).timeout
	app.route(6)
	await create_timer(.5).timeout
	var e = app.creator
	e.reset()
	var avatar = e.avatar
	var body = avatar.form.mesh
	var original = avatar.face.mesh
	var skin = avatar.face.skin
	var pose = avatar.skeleton.get_bone_pose_scale(avatar.head_bone)
	for k in 5:
		e.change(0 if k in [0,4] else 1,"proportions")
		if k==2: e.change(3,"expression")
		if k==3: e.change(0,"expression")
		await create_timer(.36).timeout
		if k<2:
			app.update_camera()
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://.godot/full%d.png"%k)
		assert(avatar.form.mesh==body and avatar.face.skin==skin)
		var mesh = avatar.face.mesh
		assert(mesh.get_blend_shape_count()==original.get_blend_shape_count())
		if k==1:
			assert(mesh!=original)
			for s in original.get_surface_count():
				var a = original.surface_get_arrays(s)
				var b = mesh.surface_get_arrays(s)
				for id in [Mesh.ARRAY_INDEX,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS,Mesh.ARRAY_TEX_UV]:
					assert(a[id]==b[id])
				assert(a[0].size()==b[0].size())
				for i in a[0].size():
					assert(b[0][i].is_finite() and absf(a[0][i].y-b[0][i].y)<.015)
				var indices: PackedInt32Array = a[Mesh.ARRAY_INDEX]
				for i in range(0,indices.size(),3):
					var u := indices[i]
					var v := indices[i+1]
					var w := indices[i+2]
					var before: Vector3 = (a[0][v]-a[0][u]).cross(a[0][w]-a[0][u])
					var after: Vector3 = (b[0][v]-b[0][u]).cross(b[0][w]-b[0][u])
					if before.length_squared()>1e-18:
						assert(before.dot(after)>0.)
		if k==4:
			assert(mesh==original and avatar.skeleton.get_bone_pose_scale(avatar.head_bone).is_equal_approx(pose))
		var p: Vector3 = avatar.face.global_transform*avatar.skeleton.get_bone_global_pose(avatar.head_bone).origin+Vector3.UP*.088
		app.camera.look_at_from_position(p+Vector3(0,0,.56),p)
		avatar.time=3.65 if k==3 else 0.
		avatar._process(0.)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/profile%d.png"%k)
	e.change(1,"proportions")
	e.change(3,"blouse")
	e.change(4,"top_color")
	e.change(100,"sleeve_length")
	app.update_camera()
	await create_timer(.45).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/full2.png")
	print("PROPORTIONS OK")
	quit()
