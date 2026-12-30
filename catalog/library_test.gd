extends SceneTree

# Integration smoke test with a private copy of the Robin bundle.
func _initialize():
	run.call_deferred()

func viewer(folder: String):
	var app = preload("res://living/glass.tscn").instantiate()
	app.history_path = folder+"/history.json"
	app.settings_path = folder+"/settings.cfg"
	app.catalog.store.folder = folder
	root.add_child(app)
	app.auto_hide = false
	return app

func run():
	var folder := "user://library-test-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var src := "user://ZZZ/Robin + костюм - 76.zip"
	if OS.get_cmdline_user_args().size(): src = OS.get_cmdline_user_args()[0].path_join(src.get_file())
	if not FileAccess.file_exists(src):
		print("Skip library integration test: Robin bundle unavailable")
		quit()
		return
	var dest := folder+"/"+src.get_file()
	var err := DirAccess.make_dir_absolute(folder)
	if err!=OK or DirAccess.copy_absolute(src,dest)!=OK:
		quit(1)
		return
	var app = viewer(folder)
	await create_timer(.6).timeout
	app.toggle_menu()
	app.route(1)
	var lib = app.downloads
	while not lib.variants.has("76"): await process_frame
	assert(lib.variants["76"].size()==2)
	var selector = lib.cards["76"][1].get_child(0)
	selector.select(1)
	selector.item_selected.emit(1)
	await create_timer(.4).timeout
	assert(app.model.get_meta("catalog_id","")=="76")
	assert(app.library.visible and app.menu.library_bar.visible)
	for i in [0,1,2]:
		app.set_style(i)
		await process_frame
		assert(app.lighting.rig==app.rig and app.lighting.enabled==(i>0))
		var shader = app.rig.get_child(0).get_surface_override_material(0)
		if i==0: assert(shader==null)
		else: assert(shader.shader==(app.lighting.Iris if i==1 else app.lighting.Anime))
	var count = app.rig.get_bone_count()
	app.queue_free()
	await process_frame
	await process_frame
	app = viewer(folder)
	await create_timer(.5).timeout
	assert(app.model.get_meta("catalog_id","")=="76" and app.rig.get_bone_count()==count)
	app.toggle_menu()
	app.route(1)
	lib = app.downloads
	lib.ask("76")
	lib.confirm.hide()
	assert(FileAccess.file_exists(dest))
	if lib.store.path("76")!=dest:
		quit(1)
		return
	lib.confirm.confirmed.emit()
	await process_frame
	assert(not FileAccess.file_exists(dest) and FileAccess.file_exists(src))
	assert(not lib.cards.has("76") and not app.recent.has(dest))
	print("Library restore, skin selection and trash test passed")
	quit()
