extends "res://living/cloth_test.gd"

func run():
	app = preload("res://living/glass.tscn").instantiate()
	app.history_path = "user://fabric_%d.json"%OS.get_process_id()
	app.settings_path = "user://fabric_%d.cfg"%OS.get_process_id()
	root.add_child(app)
	await create_timer(.8).timeout
	b = app.body
	c = app.cloth
	var end := -1
	for i in c.tails:
		if c.bone[i]<0:
			end = i
			break
	assert(end>=0 and app.dynamics.links.size()>0)
	var walk_range := Vector4.ZERO
	var hem_index: int = c.sheets[0][0]+10*15+7
	var cuff_index: int = c.sheets[1][0]+3*6
	for key in ["Ходьба","Пробіжка","Біг",""]:
		app.show_pace(key)
		var low := Vector4.ONE*INF
		var high := -low
		var rear := 0.
		var peak := 0.
		var t := 0.
		var frames := 0
		while t<3.4:
			await process_frame
			t += root.get_process_delta_time()
			var soft := 0.
			for link in app.dynamics.links:
				soft = maxf(soft,link.shift.length())
			var hair: Vector3 = (c.shown[end]-c.shown[c.pin[end]]).rotated(Vector3.UP,-b.yaw)
			var sleeve: float = (c.shown[cuff_index]-c.goal[cuff_index]).length()
			var hem: float = (c.shown[hem_index]-b.x[b.P]).y
			var sample := Vector4(hair.y,hem,sleeve,soft)
			assert(sample.is_finite())
			peak = maxf(peak,soft)
			if t<1.7: continue
			frames += 1
			low = low.min(sample)
			high = high.max(sample)
			rear -= hair.z
		rear /= frames
		print("Fabric ",key," min ",low," max ",high," range ",high-low," rear ",rear," soft peak ",peak)
		var span := high-low
		assert(peak<.02 and high.z<.14)
		if key=="Ходьба": walk_range = span
		elif key.is_empty():
			assert(span.x<.06 and span.y<.03 and high.w<.004 and rear<.32)
		else:
			assert(span.x>walk_range.x*1.5 and rear>.3 and rear<.52) # an arc, not a flag: see VisualConcepts
			assert(span.y>walk_range.y*2. and span.y<.24)
			assert(span.z>walk_range.z and span.w>walk_range.w)
	for file in [app.history_path,app.settings_path]:
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	app.queue_free()
	await process_frame
	print("Fabric OK")
	quit()
