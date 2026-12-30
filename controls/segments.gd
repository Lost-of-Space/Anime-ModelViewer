extends Control

# A choice between names. Only the chosen one is a key of glass, the others are cut into the
# panel. A name gets the width it needs, and when they do not fit, they go on in the next line.
const Plate = preload("res://controls/plate.gd")
const UI = preload("res://style.gd")
const Engraving = preload("res://controls/engraving.gd")
const LINE := 38.
const GAP := 6.

class Cell extends BaseButton:
	var text := ""
	var fs := 14
	var plate: Plate
	var drawn := []
	var heat := 0.
	func _init(caption: String):
		text = caption
		toggle_mode = true
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		plate = Plate.new(self,false,10.)
		plate.ghost = true
		plate.veil = 0.
		plate.paint(Plate.MINT,true)
		plate.value("high",14.)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)
		button_down.connect(func(): plate.down = true)
		button_up.connect(func(): plate.down = false)
	func _process(dt: float):
		if not is_visible_in_tree(): return
		plate.chosen = button_pressed and toggle_mode
		plate.hot = is_hovered() and plate.chosen
		heat = lerpf(heat,float(is_hovered() and not disabled),1.-exp(-dt*18.))
		var sink := plate.sink()
		var now := [snappedf(plate.growth(),.0005),snappedf(sink.x,.05),snappedf(sink.y,.05),snappedf(heat,.02),snappedf(plate.veil,.02),snappedf(Plate.lamp,.02),disabled,Engraving.Palette.values.carve]
		if now!=drawn:
			drawn = now
			queue_redraw()
	func _draw():
		if drawn.is_empty(): return
		if has_focus() and not is_hovered() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and get_parent().keyed:
			var line := UI.box(Color.TRANSPARENT,int(size.y*.5)+1,Color(.13,.45,.47,.8))
			line.set_border_width_all(2)
			draw_style_box(line,Rect2(Vector2.ZERO,size).grow(1.))
		var font := get_theme_default_font()
		var big := fs if text.length()>1 else 20
		var low := size.y*.5+(font.get_ascent(big)-font.get_descent(big))*.5
		var wide := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,big).x
		Engraving.words(self,Vector2((size.x-wide)*.5,low),text,big,heat,(1.-drawn[4])*(.4 if disabled else 1.))
		if drawn[4]<=0.: return
		var pose := Transform2D(0.,Vector2.ONE*drawn[0],0.,size*.5*(1.-drawn[0])+Vector2(drawn[1],drawn[2]))
		UI.print_fine(self,pose,text,Vector2((size.x-wide)*.5,low),big,Color(UI.INK,drawn[4]))

var cells: Array[BaseButton] = []
var keyed := false
var arranged := 0.

func _init():
	mouse_filter = MOUSE_FILTER_PASS
	size_flags_horizontal = SIZE_EXPAND_FILL
	custom_minimum_size.y = LINE
	resized.connect(arrange)

func add(caption: String, chosen: Callable, tip := "") -> BaseButton:
	var cell := Cell.new(caption)
	cell.tooltip_text = tip
	cell.pressed.connect(chosen)
	add_child(cell)
	cells.append(cell)
	arranged = 0.
	return cell

# One of them always stays chosen.
func exclusive():
	var group := ButtonGroup.new()
	for cell in cells: cell.button_group = group

func select(which: int):
	for i in cells.size(): cells[i].set_pressed_no_signal(i==which)

func _ready():
	arrange()

func _input(event: InputEvent):
	if event is InputEventKey: keyed = true
	elif event is InputEventMouseButton: keyed = false

func _process(_dt: float):
	if arranged!=size.x and is_visible_in_tree(): arrange()

func arrange():
	if cells.is_empty() or size.x<20. or not is_inside_tree(): return
	arranged = size.x
	var font := get_theme_default_font()
	var fs := 14
	var wants := []
	# A little smaller print is better than a second line, unless there are many names.
	while true:
		wants = cells.map(func(c): return font.get_string_size(c.text,HORIZONTAL_ALIGNMENT_LEFT,-1,fs).x+20.)
		if wants.reduce(func(a,b): return a+b)+GAP*(cells.size()-1)<=size.x or fs<=(12 if cells.size()<6 else 14): break
		fs -= 1
	# As few lines as possible, with about the same number of names in each.
	var lines := []
	for count in range(1,cells.size()+1):
		lines = []
		var next := 0
		var fits := true
		for row in count:
			var share := ceili(float(cells.size()-next)/(count-row))
			lines.append(range(next,next+share))
			next += share
			fits = fits and lines.back().reduce(func(sum,i): return sum+wants[i],0.)+GAP*(share-1)<=size.x
		if fits: break
	for row in lines.size():
		var total := 0.
		for i in lines[row]: total += wants[i]
		var spare: float = (size.x-GAP*(lines[row].size()-1)-total)/lines[row].size()
		var x := 0.
		for i in lines[row]:
			var from := roundf(x)
			x += wants[i]+spare
			cells[i].fs = fs
			cells[i].position = Vector2(from,row*(LINE+GAP))
			cells[i].size = Vector2(roundf(x)-from,LINE)
			cells[i].queue_redraw()
			x += GAP
	custom_minimum_size.y = lines.size()*(LINE+GAP)-GAP
