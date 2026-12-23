extends SceneTree

func _initialize():
	run.call_deferred()

func run():
	var studio = preload("res://main.tscn").instantiate()
	studio.history_path = "user://test_history_%d.json" % Time.get_ticks_usec()
	root.add_child(studio)
	var initial: Transform3D = studio.camera.transform
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.relative = Vector2(10,8)
	studio._unhandled_input(drag)
	assert(studio.camera.transform != initial)
	studio.home()
	assert(studio.camera.transform.is_equal_approx(initial))
	if FileAccess.file_exists("res://Models/Vivian/薇薇安.pmx"):
		assert(studio.title.text.begins_with("Vivian"))
		assert(studio.rig.get_bone_count() == 479)
		var head: int = studio.rig.find_bone("頭")
		assert(studio.bones.get_item_text(head) == "Голова")
		studio.sliders[1].value = 15
		var rotation = studio.rig.get_bone_pose_rotation(head)
		var temp := "user://vivian_pose_test.tmp"
		studio.save_pose(temp)
		studio.reset_pose()
		assert(studio.rig.get_bone_pose_rotation(head) != rotation)
		studio.load_pose(temp)
		assert(studio.rig.get_bone_pose_rotation(head) == rotation)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
		print("Vivian PASS")
		studio.demo()
	await process_frame
	await process_frame
	await process_frame
	assert(studio.bones.item_count == 15)
	var press := InputEventMouseButton.new()
	press.position = studio.tabs[1].get_global_rect().get_center()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	root.push_input(press,true)
	press.pressed = false
	root.push_input(press,true)
	assert(studio.library.visible)
	studio.tabs[0].grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	root.push_input(key,true)
	key.pressed = false
	root.push_input(key,true)
	assert(studio.panel.visible)
	await process_frame
	var scale_x: HSlider = studio.sliders[0]
	scale_x.value = 32
	press.position = scale_x.get_global_rect().get_center() + Vector2(22,0)
	press.double_click = true
	press.pressed = true
	root.push_input(press,true)
	press.pressed = false
	root.push_input(press,true)
	assert(scale_x.value == 0)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = studio.point(4)
	studio._unhandled_input(click)
	assert(studio.dragging == 4)
	studio._input(drag)
	assert(studio.angles[4].z != 0)
	click.pressed = false
	studio._input(click)
	studio.reset_pose()
	var view_before: Transform3D = studio.camera.transform
	studio.toggle_clean()
	assert(studio.camera.transform.is_equal_approx(view_before))
	assert(not studio.panel_bar.visible)
	studio.toggle_clean()
	studio.dial.turned.emit(1.2)
	assert(is_equal_approx(studio.yaw,1.2))
	studio.home()
	assert(abs(studio.model.position.y + 1.0) < 0.01)
	studio.select_bone(4)
	studio.sliders[0].value = 60
	assert(studio.rig.get_bone_pose_rotation(4) != Quaternion.IDENTITY)
	var path := "user://modelviewer_test.tmp"
	studio.save_pose(path)
	studio.reset_pose()
	studio.load_pose(path)
	assert(studio.angles[4].x == 60)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	assert(doc.append_from_scene(mesh,state) == OK)
	var glb := "user://modelviewer_test.glb"
	assert(doc.write_to_filesystem(state,glb) == OK)
	studio.open_model(ProjectSettings.globalize_path(glb))
	assert(studio.rig == null and studio.bones.disabled)
	var restored = preload("res://main.tscn").instantiate()
	restored.history_path = studio.history_path
	root.add_child(restored)
	assert(restored.title.text == glb.get_file() and restored.recent.count(ProjectSettings.globalize_path(glb)) == 1)
	restored.show_recent(true)
	assert(restored.recent_page.visible)
	restored.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(glb))
	var missing = preload("res://main.tscn").instantiate()
	missing.history_path = studio.history_path
	root.add_child(missing)
	assert(missing.model != null and missing.title.text != glb.get_file())
	missing.free()
	mesh.free()
	studio.demo()
	assert(studio.rig != null)
	var rig_state := GLTFState.new()
	# Export a weighted mesh so the GLB includes a skin and joints.
	var weighted := MeshInstance3D.new()
	var arrays := BoxMesh.new().get_mesh_arrays()
	var ids := PackedInt32Array()
	var weights := PackedFloat32Array()
	for vertex in arrays[Mesh.ARRAY_VERTEX]:
		ids.append_array([1 if vertex.y > 0 else 0,0,0,0])
		weights.append_array([1.0,0.0,0.0,0.0])
	arrays[Mesh.ARRAY_BONES] = ids
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	weighted.mesh = ArrayMesh.new()
	weighted.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	weighted.skin = studio.rig.create_skin_from_rest_transforms()
	studio.rig.add_child(weighted)
	weighted.skeleton = NodePath("..")
	await process_frame
	assert(doc.append_from_scene(studio.model,rig_state) == OK)
	assert(doc.write_to_filesystem(rig_state,glb) == OK)
	studio.open_model(ProjectSettings.globalize_path(glb))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(glb))
	print(studio.title.text," ",studio.status.text)
	assert(studio.title.text == glb.get_file() and studio.rig != null)
	print("PASS")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(studio.history_path))
	quit()
