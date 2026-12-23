extends SceneTree
func _initialize():
	run.call_deferred()
func run():
	var app = preload("res://prism/glass.tscn").instantiate()
	root.add_child(app)
	await create_timer(.72).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/glass02.png")
	var start: Vector2 = app.card.position
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = start + Vector2(52,32)
	click.pressed = true
	root.push_input(click,true)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(518,212)
	root.push_input(drag,true)
	click.position = drag.position
	click.pressed = false
	root.push_input(click,true)
	print("Drag ",app.card.position)
	assert(app.card.position.distance_to(Vector2(466,180)) < 2.)
	await create_timer(.28).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/over02.png")
	click.position = app.wheel.get_global_rect().get_center()+Vector2(35,0)
	click.pressed = true
	root.push_input(click,true)
	click.pressed = false
	root.push_input(click,true)
	assert(is_equal_approx(app.lamp,PI*.5))
	await create_timer(.18).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().get_region(Rect2(405,120,470,560)).save_png("res://.godot/lighting.png")
	app.toggle_panel()
	await create_timer(.08).timeout
	app.toggle_panel()
	await create_timer(.44).timeout
	assert(app.card.visible and app.card.position.is_equal_approx(app.rest))
	app.toggle_panel()
	await create_timer(.42).timeout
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
	await create_timer(.58).timeout
	assert(is_equal_approx(app.yaw,PI*.5))
	print("OK")
	quit()
