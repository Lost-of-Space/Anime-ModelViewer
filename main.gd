extends Node3D

const Robot = preload("res://robot.gd")
const Vivian = preload("res://vivian.gd")
const StudioButton = preload("res://studio_button.gd")
const AngleSlider = preload("res://angle_slider.gd")
var camera := Camera3D.new()
var model: Node3D
var rig: Skeleton3D
var origin: Array[Quaternion] = []
var angles: Array[Vector3] = []
var target := Vector3.ZERO
var distance := 3.4
var yaw := 0.25
var pitch := 0.1
var panel := VBoxContainer.new()
var title := Label.new()
var status := Label.new()
var bones := OptionButton.new()
var sliders: Array[HSlider] = []
var values: Array[Label] = []
var dialog := FileDialog.new()
var actions: Array[StudioButton] = []
var markers := Control.new()
var show_joints := StudioButton.new()
var presets := {}
var stage := MeshInstance3D.new()
var history_path := "user://recent_models.json"
var recent: Array[String] = []
var recent_page := VBoxContainer.new()
var panel_bar := Control.new()
var dock := Control.new()
var hints: Label
var tabs: Array[StudioButton] = []
var scroll := ScrollContainer.new()
var sidebar := 360.0
const LIMIT = 12
const VIVIAN_ID = "builtin:vivian"

func _ready():
	add_child(camera)
	camera.fov = 36
	camera.near = 0.01
	var env := Environment.new()
	var backdrop := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2,2)
	backdrop.mesh = quad
	backdrop.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camera.add_child(backdrop)
	backdrop.position.z = -1
	var background := ShaderMaterial.new()
	background.shader = preload("res://studio.gdshader")
	backdrop.material_override = background
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("c4d4ee")
	env.ambient_light_energy = 0.65
	camera.environment = env
	stage.mesh = PlaneMesh.new()
	stage.scale = Vector3.ONE * .77
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://stage.gdshader")
	stage.material_override = ground
	stage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stage)
	for rot in [Vector3(-42,35,0),Vector3(-20,-145,0)]:
		var light := DirectionalLight3D.new()
		add_child(light)
		light.rotation_degrees = rot
		light.light_energy = 1.25
	build_ui()
	get_window().min_size = Vector2i(620,460)
	get_viewport().size_changed.connect(layout)
	layout()
	get_window().files_dropped.connect(func(paths):
		if paths.size(): open_model(paths[0]))
	restore()

func restore():
	restore_history()

func restore_history():
	if FileAccess.file_exists(history_path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(history_path))
		if data is Array:
			for path in data:
				if path is String and path not in recent and (path == VIVIAN_ID or path.is_absolute_path()):
					recent.append(path)
					if recent.size() == LIMIT: break
	var skipped := false
	for path in recent.duplicate():
		if available(path): load_item(path)
		if model: break
		skipped = true
	if not model and FileAccess.file_exists(Vivian.PATH): open_vivian(recent.is_empty())
	if not model: demo()
	if skipped: status.text = "Останню модель не вдалося відкрити."

func available(path: String) -> bool:
	return FileAccess.file_exists(Vivian.PATH if path == VIVIAN_ID else path)

func remember(path: String):
	record_model(path)

func record_model(path: String):
	recent.erase(path)
	recent.push_front(path)
	if recent.size() > LIMIT: recent.pop_back()
	save_history()

func save_history():
	var file := FileAccess.open(history_path,FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify(recent)):
		status.text = "Не вдалося зберегти історію."

func load_item(path: String):
	if path == VIVIAN_ID: open_vivian()
	else: open_model(path)

var overlay := preload("res://overlay.gd").new()
var dial := preload("res://orbit_dial.gd").new()
var hud := Control.new()
var nav := VBoxContainer.new()
var library := VBoxContainer.new()
var identity := VBoxContainer.new()
var subtitle := Label.new()
var section := Label.new()
var page := 0
var slide: Tween
var handles: Array[int] = []
var hot := -1
var dragging := -1
var reveal_tween: Tween
var hover_tween: Tween
var highlight := 0.0:
	set(value):
		highlight = value
		markers.queue_redraw()
var clean := false
const NAMES = ["Поза","Моделі","Останні"]

func switch_page(index: int):
	page = index
	for i in tabs.size(): tabs[i].set_pressed_no_signal(i == index)
	library.visible = index == 1
	panel.visible = index == 0
	recent_page.visible = index == 2
	section.text = NAMES[index]
	scroll.scroll_vertical = 0
	if slide: slide.kill()
	slide = create_tween().set_parallel().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	slide.tween_property(scroll,"modulate:a",1.,0.22).from(0.1)
	slide.tween_property(scroll,"position:x",0.,0.25).from(24.)
	markers.queue_redraw()

func show_recent(enabled: bool):
	switch_page(2 if enabled else 0)
	if not enabled: return
	for child in recent_page.get_children():
		recent_page.remove_child(child)
		child.queue_free()
	button(recent_page,"Відкрити модель",choose.bind(0),"folder",false,true)
	if recent.is_empty():
		var note := label_for(recent_page,"Тут з’являться моделі, які ви відкриєте.",15,UI.MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for path in recent:
		var item := button(recent_page,"Vivian" if path == VIVIAN_ID else path.get_file(),load_item.bind(path),"cube")
		item.tooltip_text = "Zenless Zone Zero" if path == VIVIAN_ID else path
		item.disabled = not available(path)
		var detail := "Вбудована модель" if path == VIVIAN_ID else path.get_base_dir()
		var caption := label_for(recent_page,detail if not item.disabled else "Файл недоступний",13,UI.MUTED)
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

const UI = preload("res://style.gd")

func layout():
	var size := get_viewport().get_visible_rect().size
	var compact := size.x < 960
	var margin := 24. if compact else 50.
	var width := clampf(roundf(size.x*.245),248,350)
	var left := 48. if compact else 176.
	sidebar = width-left
	identity.position = Vector2(margin,22)
	identity.size.x = minf(size.x*.33,440.)
	title.add_theme_font_size_override("font_size",26 if compact else 38)
	subtitle.visible = not compact
	nav.position = Vector2(margin,roundf(size.y*.5)-82)
	for i in tabs.size():
		tabs[i].text = "" if compact else NAMES[i]
		tabs[i].custom_minimum_size = Vector2(left,46)
	nav.size = Vector2(left,0)
	panel_bar.size = Vector2(width,minf(416,size.y-148))
	panel_bar.position = Vector2(size.x-margin-width,roundf((size.y-panel_bar.size.y-60)*.5))
	hints.visible = size.x >= 1040
	dock.position = Vector2(margin,size.y-68)
	dock.size = Vector2(size.x-margin*2,40)
	status.visible = true
	update_camera()

func label_for(parent: Control, caption: String, size := 15, color := UI.INK) -> Label:
	var l := Label.new()
	l.text = caption
	l.add_theme_font_size_override("font_size",size)
	l.add_theme_color_override("font_color",color)
	parent.add_child(l)
	return l

func line(parent: Control, gap := 10) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",gap)
	parent.add_child(row)
	return row

func button(parent: Control, caption: String, callback: Callable, icon := "", pose := false, primary := false) -> StudioButton:
	var b := StudioButton.new()
	b.text = caption
	if icon: b.icon = UI.icon(icon,Color.WHITE)
	b.primary = primary
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(callback)
	parent.add_child(b)
	if pose: actions.append(b)
	return b

func build_ui():
	add_child(markers)
	markers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	markers.draw.connect(draw_joints)
	add_child(overlay)
	overlay.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.theme = Theme.new()
	hud.theme.default_font_size = 15
	hud.theme.set_color("font_color","Label",UI.INK)
	hud.add_child(identity)
	identity.add_theme_constant_override("separation",0)
	var brand := label_for(identity,"MODEL VIEWER",13,UI.INK)
	UI.bold(brand)
	identity.add_child(title)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	UI.bold(title)
	identity.add_child(subtitle)
	subtitle.add_theme_color_override("font_color",UI.MUTED)
	subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hud.add_child(nav)
	nav.add_theme_constant_override("separation",7)
	for i in 3:
		var action := show_recent.bind(true) if i == 2 else switch_page.bind(i)
		var tab := button(nav,NAMES[i],action,["pose","cube","clock"][i])
		tab.toggle_mode = true
		tab.tooltip_text = NAMES[i]+"   ["+str(i+1)+"]"
		tab.rail = true
		tabs.append(tab)
	hud.add_child(panel_bar)
	panel_bar.add_child(section)
	UI.bold(section)
	section.add_theme_font_size_override("font_size",18)
	var rule := ColorRect.new()
	panel_bar.add_child(rule)
	rule.color = Color("47577241")
	rule.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	rule.offset_top = 32
	rule.offset_bottom = 33
	rule.offset_right = -58
	panel_bar.add_child(dial)
	dial.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	dial.offset_left = -50
	dial.offset_top = -9
	dial.offset_bottom = 41
	dial.turned.connect(func(angle: float):
		yaw = angle
		update_camera())
	panel_bar.add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_top = 46
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	for group in [panel,library,recent_page]:
		scroll.add_child(group)
		group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		group.add_theme_constant_override("separation",11)
	button(library,"Імпорт моделі",choose.bind(0),"folder",false,true)
	label_for(library,"Вбудовані моделі",15,UI.MUTED)
	if FileAccess.file_exists(Vivian.PATH):
		presets["Vivian"] = button(library,"Vivian",open_vivian,"cube")
	presets["K-15"] = button(library,"Демо-робот",demo,"cube")
	for preset in presets.values(): preset.toggle_mode = true
	show_recent(false)
	panel.add_child(bones)
	UI.selector(bones)
	bones.add_theme_icon_override("arrow",UI.icon("down"))
	bones.fit_to_longest_item = false
	bones.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	bones.item_selected.connect(select_bone)
	var popup := bones.get_popup()
	popup.add_theme_stylebox_override("panel",UI.box(Color("ffffff"),4,Color.WHITE,12))
	popup.add_theme_stylebox_override("hover",UI.box(Color("e7e8eb"),3))
	popup.add_theme_color_override("font_color",UI.INK)
	popup.add_theme_color_override("font_hover_color",UI.INK)
	popup.add_theme_constant_override("v_separation",10)
	show_joints.text = "Суглоби"
	show_joints.tooltip_text = "Тягніть суглоб для обертання. Shift змінює вісь."
	show_joints.switch = true
	show_joints.toggle_mode = true
	show_joints.toggled.connect(func(_on): markers.queue_redraw())
	panel.add_child(show_joints)
	for i in 3:
		var row := line(panel,12)
		var axis := label_for(row,"XYZ"[i],16,UI.INK)
		axis.custom_minimum_size.x = 14
		var slider := new_slider()
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.min_value = -180
		slider.max_value = 180
		slider.value_changed.connect(change_angle.bind(i))
		row.add_child(slider)
		sliders.append(slider)
		var number := label_for(row,"")
		number.custom_minimum_size.x = 46
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		values.append(number)
	var pair := line(panel,6)
	button(pair,"Суглоб",reset_joint,"reset",true).tooltip_text = "Скинути суглоб"
	button(pair,"Вся поза",reset_pose,"reset",true).tooltip_text = "Скинути всю позу"
	button(panel,"Відкрити позу",choose.bind(2),"folder",true)
	button(panel,"Зберегти позу",choose.bind(1),"save",true,true)
	hud.add_child(dock)
	var tools := line(dock,12)
	tools.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for b in [button(tools,"Центр   F",home,"focus"),button(tools,"Огляд   H",toggle_clean,"mouse")]:
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.custom_minimum_size.x = 110
	hints = label_for(tools,"ЛКМ   Обертання     /     ПКМ   Зсув     /     Колесо   Масштаб",13,UI.MUTED)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.add_theme_font_size_override("font_size",14)
	tools.add_child(status)
	overlay.frame(panel_bar,18,6)
	overlay.frame(nav,5,6)
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true
	add_child(dialog)
	dialog.file_selected.connect(file_chosen)

func new_slider() -> HSlider:
	return AngleSlider.new()

var mode := 0

func choose(action: int):
	mode = action
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if mode == 1 else FileDialog.FILE_MODE_OPEN_FILE
	dialog.title = ["Відкрити модель","Зберегти позу","Відкрити позу"][mode]
	dialog.filters = PackedStringArray(["*.glb,*.gltf ; glTF"]) if mode == 0 else PackedStringArray(["*.json ; JSON"])
	dialog.current_file = "pose.json" if mode == 1 else ""
	dialog.popup_centered_ratio(0.7)

func file_chosen(path: String):
	match mode:
		0: open_model(path)
		1: save_pose(path)
		2: load_pose(path)

func demo():
	install(Robot.new(),"K-15   /   Демо")

func open_vivian(record := true):
	var scene := Vivian.new().build()
	if scene:
		install(scene,"Vivian   /   Zenless Zone Zero")
		for i in bones.item_count:
			bones.set_item_text(i,Vivian.display_name(rig.get_bone_name(i)))
		select_bone(rig.find_bone("頭"))
		if record: remember(VIVIAN_ID)
	else:
		if not model: demo()
		status.text = "Перевірте файли Vivian."

func open_model(path: String):
	show_recent(false)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if path.get_extension().to_lower() not in ["glb","gltf"] or doc.append_from_file(path,state) != OK:
		status.text = "Не вдалося прочитати GLB або glTF."
		return
	var scene := doc.generate_scene(state)
	if not scene is Node3D:
		if scene: scene.free()
		status.text = "Не вдалося створити сцену."
		return
	if install(scene,path.get_file()): remember(path)

var keep_library_open := false

func install(scene: Node3D, caption: String) -> bool:
	if not (keep_library_open and library.visible): show_recent(false)
	var holder := Node3D.new()
	add_child(holder)
	holder.add_child(scene)
	for player in holder.find_children("*","AnimationPlayer",true,false):
		player.active = false
	var bounds := AABB()
	for mesh in holder.find_children("*","MeshInstance3D",true,false):
		if mesh.mesh:
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			bounds = bounds.merge(box) if bounds.has_surface() else box
	# A person is as large as they are tall, however wide the wings are.
	var extent := bounds.size.y if scene.has_meta("catalog_pmx") else bounds.get_longest_axis_size()
	if extent <= 0 or not bounds.is_finite():
		holder.free()
		status.text = "У файлі немає видимої геометрії."
		return false
	if model: model.free()
	model = holder
	model.scale = Vector3.ONE * (2.0 / extent)
	model.position = -bounds.get_center() * model.scale
	stage.position.y = -bounds.size.y / extent - .004
	title.text = caption.get_slice("   /",0)
	title.tooltip_text = caption
	subtitle.text = caption.get_slice("   /",1)
	for key in presets:
		presets[key].set_pressed_no_signal(caption.begins_with(key+"   /"))
	rig = null
	for candidate in model.find_children("*","Skeleton3D",true,false):
		if candidate.get_bone_count() > 0 and (not rig or candidate.get_bone_count() > rig.get_bone_count()):
			rig = candidate
	hot = -1
	dragging = -1
	handles.clear()
	origin.clear()
	angles.clear()
	bones.clear()
	for b in actions: b.disabled = not rig
	for slider in sliders: slider.editable = rig != null
	bones.disabled = not rig
	show_joints.disabled = not rig
	if rig:
		for i in rig.get_bone_count():
			var key := rig.get_bone_name(i)
			if caption.begins_with("Vivian   /"):
				if key in ["頭","首","上半身","腰","左腕","右腕","左ひじ","右ひじ","左手首","右手首","左ひざ","右ひざ","左足","右足","左足首","右足首"]:
					handles.append(i)
			elif rig.get_bone_count() <= 80 or key.to_lower().contains("head") or key.to_lower().contains("hand"):
				handles.append(i)
			bones.add_item(rig.get_bone_name(i))
			origin.append(rig.get_bone_pose_rotation(i))
			angles.append(Vector3.ZERO)
		status.text = ""
	else:
		status.text = "Модель без скелета. Доступний огляд."
	show_joints.button_pressed = not handles.is_empty()
	select_bone(0)
	home()
	return true

func select_bone(index: int):
	if rig:
		bones.select(index)
	for i in 3:
		var value: float = angles[index][i] if rig else 0.0
		sliders[i].set_value_no_signal(value)
		values[i].text = "%d°" % value
	markers.queue_redraw()

func change_angle(value: float, axis: int):
	if not rig: return
	angles[bones.selected][axis] = value
	values[axis].text = "%d°" % value
	apply_joint(bones.selected)

func apply_joint(i: int):
	var delta := Quaternion.from_euler(angles[i] * PI / 180.0)
	rig.set_bone_pose_rotation(i,origin[i] * delta)
	markers.queue_redraw()

func reset_joint():
	angles[bones.selected] = Vector3.ZERO
	apply_joint(bones.selected)
	select_bone(bones.selected)

func reset_pose():
	angles.fill(Vector3.ZERO)
	for i in angles.size(): apply_joint(i)
	select_bone(bones.selected)

func save_pose(path: String):
	var data := {}
	for i in angles.size():
		var v := angles[i]
		data[rig.get_bone_name(i)] = [v.x,v.y,v.z]
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file and file.store_string(JSON.stringify(data,"  ")):
		status.text = "Позу збережено."
	else:
		status.text = "Помилка запису файлу."

func load_pose(path: String):
	status.text = "Некоректна поза або інший скелет."
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.size() != angles.size(): return
	var next: Array[Vector3] = []
	for i in angles.size():
		var a = data.get(rig.get_bone_name(i))
		if not a is Array or a.size() != 3: return
		for n in a:
			if typeof(n) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(n) or abs(n)>180: return
		next.append(Vector3(a[0],a[1],a[2]))
	angles = next
	for i in angles.size(): apply_joint(i)
	select_bone(bones.selected)
	status.text = "Позу завантажено."

func home():
	target = Vector3.ZERO
	yaw = 0.25
	pitch = 0.1
	distance = 4.05
	update_camera()

func update_camera():
	dial.angle = yaw
	var basis_cam := Basis.from_euler(Vector3(-pitch,yaw,0))
	var size := get_viewport().get_visible_rect().size
	var fit := size.y / maxf(1,minf(size.y - 144,size.x - (panel_bar.size.x + nav.size.x + 96.)))
	var depth := distance * fit * 0.9
	var unit := depth * tan(deg_to_rad(camera.fov/2)) / size.y
	camera.transform = Transform3D(basis_cam,target + basis_cam.z*depth + (basis_cam.x*sidebar - basis_cam.y*52.)*unit)
	markers.queue_redraw()

func point(i: int) -> Vector2:
	var pos := rig.global_transform * rig.get_bone_global_pose(i).origin
	return Vector2.INF if camera.is_position_behind(pos) else camera.unproject_position(pos)

func toggle_clean():
	clean = not clean
	nav.visible = not clean
	panel_bar.visible = not clean
	identity.visible = not clean
	dock.visible = not clean
	stage.visible = not clean
	if reveal_tween: reveal_tween.kill()
	hud.modulate.a = 1.
	if not clean:
		reveal_tween = create_tween()
		reveal_tween.tween_property(hud,"modulate:a",1.,.2).from(0.)
	layout()

func handles_visible() -> bool:
	return rig != null and not clean and page == 0 and show_joints.button_pressed

func draw_joints():
	if not handles_visible(): return
	for i in handles:
		var p := point(i)
		if not p.is_finite(): continue
		var focus := hot == i or dragging == i
		markers.draw_circle(p,4+3*highlight if focus else 4,UI.INK if focus else Color("161820ae"),true,-1,true)
		markers.draw_circle(p,5 if focus else 2.5,UI.INK if focus else Color("ffffffcf"),true,-1,true)
	var active := point(bones.selected)
	if active.is_finite() and (hot >= 0 or dragging >= 0):
		markers.draw_arc(active,11,0,TAU,48,UI.INK,2,true)
	if hot >= 0:
		var pos := point(hot)
		if pos.is_finite():
			var caption := bones.get_item_text(hot)
			var font := hud.get_theme_default_font()
			var width := font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
			markers.draw_rect(Rect2(pos+Vector2(16,-15),Vector2(width+18,28)),UI.INK)
			markers.draw_string(font,pos+Vector2(25,4),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)

func nearest(pos: Vector2) -> int:
	var index := -1
	var best := 13.
	if handles_visible():
		if point(bones.selected).distance_to(pos) < 8.: return bones.selected
		for i in handles:
			var d := point(i).distance_to(pos)
			if d < best:
				index = i
				best = d
	return index

func _input(event: InputEvent):
	handle_joint_drag(event)

func handle_joint_drag(event: InputEvent):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		dragging = -1
	if event is InputEventMouseMotion and dragging >= 0 and rig:
		var axis := 1 if event.shift_pressed else 2
		sliders[axis].value += event.relative.x*.65
		sliders[0].value -= event.relative.y*.65
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F: home()
			KEY_H: toggle_clean()
			KEY_ESCAPE:
				if clean: toggle_clean()
			KEY_1,KEY_2,KEY_3:
				if clean: toggle_clean()
				tabs[event.keycode-KEY_1].pressed.emit()
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: distance = maxf(0.12,distance/1.12)
			MOUSE_BUTTON_WHEEL_DOWN: distance = minf(30,distance*1.12)
			MOUSE_BUTTON_LEFT:
				dragging = nearest(event.position)
				if dragging >= 0: select_bone(dragging)
		update_camera()
	if event is InputEventMouseMotion:
		var next := nearest(event.position)
		if hot != next:
			hot = next
			if hover_tween: hover_tween.kill()
			hover_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			hover_tween.tween_property(self,"highlight",1.,.2).from(0.)
			markers.queue_redraw()
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			yaw -= event.relative.x*0.008
			pitch = clampf(pitch + event.relative.y*0.008,-1.55,1.55)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			var scale_factor := 2.0 * camera.position.distance_to(target) * tan(deg_to_rad(camera.fov/2)) / get_viewport().get_visible_rect().size.y
			target += (camera.basis.y*event.relative.y - camera.basis.x*event.relative.x)*scale_factor
		else: return
		update_camera()
