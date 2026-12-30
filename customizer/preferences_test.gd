extends SceneTree

var profile := "user://preferences_test.cfg"

func _initialize():
	run.call_deferred()

func launch():
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://preferences_test.json"
	app.settings_path = profile
	root.add_child(app)
	await create_timer(.3).timeout
	if not app.menu.visible_goal: app.toggle_menu()
	app.route(6)
	await create_timer(.7).timeout
	return app

func run():
	ConfigFile.new().save(profile)
	ConfigFile.new().save(profile+".avatar.cfg")
	var app = await launch()
	var creator = app.creator
	assert(not creator.controls.has("seat_level"))
	app.bend_slider.value = 1.52
	app.blur_slider.value = .74
	app.lamp_goal = 1.27
	app.inset = deg_to_rad(19.)
	creator.change(2,"eyes")
	creator.change(3,"style_hair")
	creator.change(41,"head")
	creator.change(1,"proportions")
	creator.change(3,"blouse")
	creator.cycle("fasteners")
	assert(creator.values.fasteners==1023)
	creator.cycle("fasteners")
	assert(creator.values.fasteners==0)
	creator.change(129,"fasteners")
	creator.change(100,"shirt_length")
	creator.change(-52,"sleeve_length")
	creator.change(21,"ease")
	creator.change(2,"bottom")
	creator.change(38,"hem")
	creator.select_section("Одяг")
	creator.cycle("base_layer")
	creator.cycle("hide_top")
	creator.cycle("hide_bottom")
	assert(not creator.avatar.wardrobe.shirt.visible)
	for part in creator.avatar.wardrobe.parts: assert(not part.visible)
	app.set_adult_options(true)
	creator.change(32,"seat_level")
	creator.change(26,"bust_depth")
	creator.select_section("Голова")
	await create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/editor.png")
	creator.select_section("Одяг")
	for style in 3:
		app.set_style(style)
		await create_timer(.15).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/wardrobe%d.png"%style)
	app.queue_free()
	await process_frame
	app = await launch()
	creator = app.creator
	assert(is_equal_approx(app.blur_slider.value,.74))
	assert(is_equal_approx(app.bend_slider.value,1.52))
	assert(is_equal_approx(app.lamp_goal,1.27) and roundi(rad_to_deg(app.inset))==19)
	assert(app.adult_options and creator.values.seat_level==32)
	assert(creator.values.eyes==2 and creator.values.style_hair==3 and creator.values.head==41)
	assert(creator.values.proportions==1 and creator.avatar.face.mesh==creator.avatar.mature_face)
	assert(creator.values.blouse==3 and creator.values.bottom==2 and creator.values.hem==38)
	assert(creator.values.fasteners==129 and creator.values.shirt_length==100)
	assert(creator.values.sleeve_length==-52 and creator.values.ease==21)
	assert(creator.values.base_layer==1 and creator.values.hide_top and creator.values.hide_bottom)
	assert(creator.avatar.suit.get_shader_parameter("sport"))
	creator.cycle("hide_top")
	creator.cycle("hide_bottom")
	assert(creator.avatar.wardrobe.shirt.visible and creator.avatar.wardrobe.parts[3].visible)
	creator.select_section("Крій")
	assert(creator.controls.fasteners.visible and not creator.controls.hem.visible)
	var mesh = creator.avatar.form
	var idx = mesh.find_blend_shape_by_name("bust_depthPlus")
	assert(is_equal_approx(mesh.get_blend_shape_value(idx),.26))
	app.set_adult_options(false)
	assert(not creator.tabs.has("Груди") and mesh.get_blend_shape_value(idx)==0.)
	app.set_adult_options(true)
	assert(creator.values.bust_depth==26)
	creator.select_section("Сідниці")
	creator.reset_section()
	assert(creator.values.seat_level==0 and creator.values.bust_depth==26)
	app.blur_slider.value = .39
	creator.change(52,"waist")
	app.queue_free()
	await process_frame
	var check := ConfigFile.new()
	assert(check.load(profile)==OK and is_equal_approx(check.get_value("interface","blur"),.39))
	assert(check.load(profile+".avatar.cfg")==OK and check.get_value("BaseFem","waist")==52)
	print("PREFERENCES OK")
	quit()
