extends Control

# Colours to choose from, each a bead of tinted glass.
signal chosen(index: int)
const Plate = preload("res://controls/plate.gd")
const UI = preload("res://style.gd")
const BEAD := 28.
var caption := ""
var text := "":
	set(value):
		text = value
		queue_redraw()
var beads: Array[BaseButton] = []
var plates := []
var picked := 0
var swell := []

func _init(title: String, tints: Array, names: Array):
	caption = title
	custom_minimum_size.y = 64
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_filter = MOUSE_FILTER_PASS
	for i in tints.size():
		var b := BaseButton.new()
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.tooltip_text = names[i]
		b.size = Vector2.ONE*(BEAD+8.)
		add_child(b)
		b.pressed.connect(func(): chosen.emit(i))
		b.focus_entered.connect(queue_redraw)
		b.focus_exited.connect(queue_redraw)
		var plate := Plate.new(b,false,13.)
		plate.paint(Color(Color(tints[i]),.86),true)
		plate.value("shadow",.5)
		beads.append(b)
		plates.append(plate)
		swell.append(0.)
	resized.connect(arrange)

func pick(index: int, title: String):
	picked = index
	text = title

func arrange():
	var step := minf(46.,(size.x-BEAD-8.)/maxf(1.,beads.size()-1.))
	for i in beads.size(): beads[i].position = Vector2(roundf(i*step),24.)
	queue_redraw()

func _process(dt: float):
	if not is_visible_in_tree(): return
	var moved := false
	for i in beads.size():
		var goal := 1. if i==picked else (.35 if beads[i].is_hovered() else 0.)
		if absf(swell[i]-goal)>.004:
			swell[i] = lerpf(swell[i],goal,1.-exp(-dt*18.))
			moved = true
		var wide: float = BEAD-6.+swell[i]*7.
		plates[i].place(Rect2(Vector2.ONE*((BEAD+8.-wide)*.5),Vector2.ONE*wide))
		plates[i].hot = beads[i].is_hovered()
		plates[i].down = beads[i].get_draw_mode()==BaseButton.DRAW_PRESSED
	if moved: queue_redraw()

func _draw():
	var font := get_theme_default_font()
	draw_string(font,Vector2(2.,15.),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,UI.MUTED)
	draw_string(font,Vector2(0.,15.),text,HORIZONTAL_ALIGNMENT_RIGHT,size.x-2.,14,UI.INK)
	for i in beads.size():
		var seen: float = smoothstep(.5,1.,swell[i])
		if beads[i].has_focus(): seen = maxf(seen,.5)
		if seen>.01: draw_arc(beads[i].position+beads[i].size*.5,(BEAD+7.)*.5+1.,0,TAU,48,Color(.12,.16,.22,.75*seen),1.6,true)
