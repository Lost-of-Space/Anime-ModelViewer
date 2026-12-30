extends Control

# The second page of the right panel: ready poses, and whatever poses and animations
# the model file brought along.
const UI = preload("res://style.gd")
const Kit = preload("res://controls/kit.gd")
const Card = preload("res://volume/pose_card.gd")
const Poses = preload("res://living/poses.gd")
var app
var clips
var list := Kit.Scroll.new(22.)
var grid := Kit.grid(2,10)
var note: Label
var gaits := VBoxContainer.new()
var paces := {}             # name of a gait -> button
var from_file := VBoxContainer.new()
var ready_ones := {}        # name of a pose -> button, "" lets her stand freely
var chips: Array[BaseButton] = []
var controls := VBoxContainer.new()
var start: BaseButton
var ruler: HSlider
var clock: Label
var again: BaseButton
var finish: BaseButton
var icons := {}
var rest: BaseButton        # she stands, no gait is chosen
var pictures := preload("res://volume/pose_pictures.gd").new()

func setup(host):
	app = host
	clips = app.clips
	mouse_filter = MOUSE_FILTER_PASS
	pictures.app = host
	add_child(pictures)
	for key in ["play","pause"]: icons[key] = UI.icon(key,Color.WHITE)
	add_child(list)
	var column := Kit.column(10)
	list.add_child(column)
	note = app.label_for(column,"Готові пози працюють для моделей із людським скелетом.",15,UI.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(gaits)
	gaits.add_theme_constant_override("separation",8)
	app.label_for(gaits,"Хода",14,UI.MUTED)
	var row := Kit.Segments.new()
	gaits.add_child(row)
	rest = row.add("Стоїть",app.show_pace.bind(""))
	for key in app.PACES:
		paces[key] = row.add(key,choose_pace.bind(key),"%.1f м/с. Повторне натискання зупиняє."%app.PACES[key])
	column.add_child(grid)
	for key in [""]+Poses.LIST.keys():
		var b := Card.new()
		b.show_pose(key,"Вільна" if key.is_empty() else key,pictures)
		b.pressed.connect(choose_pose.bind(key))
		grid.add_child(b)
		ready_ones[key] = b
	column.add_child(from_file)
	from_file.add_theme_constant_override("separation",8)
	add_child(controls)
	controls.add_theme_constant_override("separation",6)
	var top: HBoxContainer = app.line(controls,8)
	start = app.button(top,"",toggle_time,"play")
	start.size_flags_horizontal = SIZE_SHRINK_BEGIN
	start.custom_minimum_size.x = 46
	ruler = Kit.Scale.new()
	ruler.resets = false
	top.add_child(ruler)
	ruler.tooltip_text = "Час анімації"
	ruler.size_flags_horizontal = SIZE_EXPAND_FILL
	ruler.size_flags_vertical = SIZE_SHRINK_CENTER
	ruler.step = .001
	ruler.value_changed.connect(func(t):
		clips.playing = false
		clips.seek(t))
	clock = app.label_for(top,"",14,UI.MUTED)
	clock.custom_minimum_size.x = 76
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock.size_flags_vertical = SIZE_SHRINK_CENTER
	var low: HBoxContainer = app.line(controls,8)
	again = app.button(low,"По колу",func(): clips.loop = again.button_pressed)
	again.toggle_mode = true
	again.set_pressed_no_signal(clips.loop)
	finish = app.button(low,"Зупинити",func(): app.show_clip(-1))
	for b in [again,finish]: b.centered = true

func _process(dt: float):
	if app and grid.is_visible_in_tree(): pictures.want(ready_ones.keys(),dt)

# The buttons for what the new model has.
func fill():
	for child in from_file.get_children():
		from_file.remove_child(child)
		child.queue_free()
	chips.clear()
	chips.resize(clips.clips.size())
	for still in [true,false]:
		var members := range(clips.clips.size()).filter(func(i): return clips.clips[i].still==still)
		if members.is_empty(): continue
		app.label_for(from_file,"Пози з файлу" if still else "Анімації з файлу",14,UI.MUTED)
		for i in members:
			var clip = clips.clips[i]
			var chip = app.button(from_file,clip.title,choose_clip.bind(i))
			chip.toggle_mode = true
			chip.tooltip_text = String(clip.key) if still else "%s   ·   %.1f с"%[clip.key,clip.length]
			chips[i] = chip
	list.scroll_vertical = 0
	refresh()

func choose_pose(key: String):
	app.show_pose("" if key==app.pose_name() else key)

func choose_pace(key: String):
	app.show_pace("" if key==app.pace_name() else key)

func choose_clip(index: int):
	app.show_clip(-1 if index==clips.current else index)

func toggle_time():
	clips.toggle()
	sync_time()

func refresh():
	var able: bool = app.can_pose()
	note.visible = not able
	grid.visible = able
	gaits.visible = app.can_walk()
	var pace: String = app.pace_name()
	for key in paces: paces[key].set_pressed_no_signal(key==pace)
	rest.set_pressed_no_signal(pace.is_empty() and clips.current<0)
	for b in paces.values()+[rest]: b.queue_redraw()
	for key in ready_ones: ready_ones[key].set_pressed_no_signal(clips.current<0 and pace.is_empty() and key==app.pose_name())
	for i in chips.size(): chips[i].set_pressed_no_signal(i==clips.current)
	var clip = clips.chosen()
	controls.visible = clip!=null and not clip.still
	if controls.visible: ruler.max_value = clip.length
	arrange()
	sync_time()

func sync_time():
	var clip = clips.chosen()
	if clip==null or clip.still or not is_visible_in_tree(): return
	var icon = icons.pause if clips.playing else icons.play
	if start.icon!=icon:
		start.icon = icon
		start.tooltip_text = "Пауза" if clips.playing else "Відтворити"
		start.queue_redraw()
	if ruler.value==clips.time: return
	ruler.set_value_no_signal(clips.time)
	ruler.queue_redraw()
	clock.text = "%.1f / %.1f с"%[clips.time,clip.length]

func arrange():
	var low := 88. if controls.visible else 0.
	# The page reaches a little below its rows, that part must not touch the player.
	var top := 76. if gaits.visible else 0.
	gaits.size = Vector2(size.x,68.)
	var tall := size.y-top-low-(12. if controls.visible else 0.)
	list.cover(Rect2(0.,top,size.x,tall))
	# Two by two on a page.
	var count := maxi(1,roundi((tall+10.)/170.))
	for b in ready_ones.values(): b.custom_minimum_size.y = floorf((tall+10.)/count-10.)
	controls.position = Vector2(0.,size.y-low+6.)
	controls.size = Vector2(size.x,low-6.)
