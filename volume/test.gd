extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var app = preload("res://volume/glass.tscn").instantiate()
	app.history_path = "user://volume_test_%d.json" % OS.get_process_id()
	app.settings_path = "user://volume_test_%d.cfg" % OS.get_process_id()
	root.add_child(app)
	await create_timer(.4).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/closed04.png")
	app.auto_hide = false
	var hover := InputEventMouseMotion.new()
	for edge in [app.menu.launch,app.menu.camera_edge]:
		hover.position = edge.get_global_rect().get_center()
		root.push_input(hover,true)
	await create_timer(.72).timeout
	assert(app.menu.left.visible and app.card.visible)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/glass04.png")
	var start: Vector2 = app.card.position
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = app.card.get_global_transform()*Vector2(30,32)
	var offset := click.position-start
	click.pressed = true
	root.push_input(click,true)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(518,212)
	root.push_input(drag,true)
	click.position = drag.position
	click.pressed = false
	root.push_input(click,true)
	await create_timer(.16).timeout
	print("Drag ",app.card.position)
	assert(app.card.position.distance_to(drag.position-offset) < 2.)
	await create_timer(.28).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/over04.png")
	for v in [0.,1.]:
		app.blur_slider.value = v
		await create_timer(.28).timeout
		assert(absf(app.blur-v)<.002)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().get_region(Rect2(405,120,470,560)).save_png("res://.godot/frost%d.png"%int(v))
	app.blur_slider.value = .2
	click.position = app.wheel.get_global_transform()*(app.wheel.size*.5+Vector2(35,0))
	click.pressed = true
	root.push_input(click,true)
	click.pressed = false
	root.push_input(click,true)
	await create_timer(.3).timeout
	assert(absf(app.lamp-PI*.5)<.002)
	await create_timer(.18).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2(405,120,470,560)).save_png("res://.godot/lighting04.png")
	var key := InputEventKey.new()
	key.keycode = KEY_T
	key.pressed = true
	root.push_input(key,true)
	await create_timer(.45).timeout
	assert(app.angled and app.tilt < -.50)
	for y in [-150.,150.]:
		var mark: Vector3 = app.frame*Vector3(-app.card.size.x*.5,y,10.5)
		var point: Vector2 = app.menu.camera_edge.slab_center+Vector2(mark.x,-mark.y)
		var hit: Vector2 = app.menu.camera_edge.get_global_transform().affine_inverse()*point
		assert(absf(hit.x-app.menu.camera_edge.size.x*.5)<.1)
	assert(app.bodies.size() == app.lenses.size()+1)
	for body in app.bodies:
		assert(body.mesh != null)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2(405,120,470,560)).save_png("res://.godot/tilt.png")
	var side = app.rows[0].get_child(1)
	var side_mesh = app.bodies[app.lenses.find(side.get_child(0))+1]
	assert(side_mesh.material_override.get_shader_parameter("ink_origin").y>0.)
	var before: float = side_mesh.transform.basis.x.length()
	click.position = side.get_global_transform()*(side.size*.5)
	click.pressed = true
	root.push_input(click,true)
	await create_timer(.12).timeout
	await RenderingServer.frame_post_draw
	assert(side_mesh.transform.basis.x.length()<before*.99)
	root.get_texture().get_image().get_region(Rect2(405,120,470,560)).save_png("res://.godot/pressed04.png")
	click.pressed = false
	root.push_input(click,true)
	assert(app.turning and is_equal_approx(app.goal_yaw,PI*.5))
	click.button_index = MOUSE_BUTTON_RIGHT
	click.position = app.card.position+app.card.size*.5
	click.pressed = true
	root.push_input(click,true)
	drag.position = click.position+Vector2(150,-80)
	drag.relative = Vector2(150,-80)
	drag.button_mask = MOUSE_BUTTON_MASK_RIGHT
	root.push_input(drag,true)
	click.pressed = false
	root.push_input(click,true)
	click.button_index = MOUSE_BUTTON_LEFT
	await create_timer(.2).timeout
	assert(app.tilt>.2 and app.lean<-.1)
	key.keycode = KEY_R
	root.push_input(key,true)
	await create_timer(.5).timeout
	assert(app.showcase and app.lean>.2)
	root.push_input(key,true)
	app.angled = false
	app.toggle_panel()
	await create_timer(.08).timeout
	app.toggle_panel()
	await create_timer(.44).timeout
	assert(app.card.visible and app.card.position.is_equal_approx(app.rest))
	app.toggle_panel()
	await create_timer(.42).timeout
	print("Closed ",app.card.position,app.velocity,app.card.visible)
	assert(not app.card.visible)
	app.toggle_panel()
	await create_timer(.46).timeout
	assert(app.card.visible)
	click.position = app.card.position+Vector2(100,145)
	click.pressed = true
	root.push_input(click,true)
	click.pressed = false
	root.push_input(click,true)
	app.zoom.value = 1.4
	app.change_bend(1.8)
	await create_timer(.05).timeout
	app.change_bend(.6)
	await create_timer(.58).timeout
	assert(absf(app.refraction-.6)<.001)
	assert(absf(app.distance-4.05/1.4)<.001)
	assert(is_equal_approx(app.yaw,PI*.5))
	for i in [5,4,3,2,0]:
		var b = app.menu.home.get_child(i)
		click.position = b.get_global_transform()*(b.size*.5)
		click.pressed = true
		root.push_input(click,true)
		click.pressed = false
		root.push_input(click,true)
		await create_timer(.3).timeout
		assert(app.active_view == [1,-1,2,5,4,3][i])
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().get_region(Rect2(0,0,420,780)).save_png("res://.godot/menu%d.png"%i)
		key.keycode = KEY_ESCAPE
		root.push_input(key,true)
		await create_timer(.26).timeout
		assert(app.active_view == -1)
	root.size = Vector2i(800,560)
	await create_timer(.45).timeout
	assert(app.compact and not app.menu.left.visible and app.card.visible)
	key.keycode = KEY_M
	root.push_input(key,true)
	await create_timer(.55).timeout
	assert(app.menu.left.visible and not app.card.visible)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/compact04.png")
	hover.position = app.menu.camera_edge.get_global_rect().get_center()
	root.push_input(hover,true)
	await create_timer(.55).timeout
	assert(not app.menu.left.visible and app.card.visible)
	app.track_exit(app.menu.camera_edge,app.card,app.card.get_global_rect().get_center())
	assert(app.opened)
	app.track_exit(app.menu.camera_edge,app.card,Vector2(100,280))
	assert(not app.opened)
	await create_timer(.35).timeout
	app.set_hover_mode(false)
	app.hover_edges(app.menu.launch.get_global_rect().get_center())
	assert(not app.menu.visible_goal)
	app.menu.launch.pressed.emit()
	app.route(3)
	root.size = Vector2i(1920,1080)
	await create_timer(.5).timeout
	print("Auto ",root.size,root.get_visible_rect(),app.ui_scale)
	assert(app.menu.visible_goal and app.ui_scale>1.)
	app.set_scale_choice(150)
	await create_timer(.45).timeout
	print("150% ",root.size,root.get_visible_rect(),app.ui_scale)
	assert(absf(root.get_visible_rect().size.y-root.size.y/1.5)<1.)
	app.toggle_panel()
	await create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2(1250,140,670,800)).save_png("res://.godot/camera150.png")
	root.get_texture().get_image().save_png("res://.godot/scaled04.png")
	click.position = app.menu.more.get_global_transform_with_canvas()*(app.menu.more.size*.5)
	click.position = root.get_stretch_transform()*click.position
	click.pressed = true
	root.push_input(click,false)
	click.pressed = false
	root.push_input(click,false)
	await create_timer(.3).timeout
	assert(app.scale_choice==160)
	var next = preload("res://volume/glass.tscn").instantiate()
	next.history_path = app.history_path
	next.settings_path = app.settings_path
	app.queue_free()
	await process_frame
	root.add_child(next)
	await create_timer(.4).timeout
	assert(next.scale_choice==160 and not next.open_on_hover)
	assert(is_equal_approx(next.ui_scale,1.6))
	next.set_scale_choice(250)
	root.size = Vector2i(800,560)
	await create_timer(.25).timeout
	assert(root.get_visible_rect().size.y>=460.)
	DirAccess.remove_absolute(next.settings_path)
	if FileAccess.file_exists(next.history_path): DirAccess.remove_absolute(next.history_path)
	print("OK")
	quit()
