extends ScrollContainer

# A page of rows with soft edges. Nothing is clipped while all the rows fit, shadows included.
const Plate = preload("res://controls/plate.gd")
const SIDE := 16.
const TOP := 8.
const LOW := 12.
const SOFT := 64.             # the longest soft edge
const SPARE := 7.             # what may stick out unnoticed
var gutter := 30.
var bead: Plate
var goal := -1.
var smooth := 0.
var speed := 0.
var grip := NAN
var near := 0.
var folded := []
var upper := 0.                # how far the soft edges reach into the page
var lower := 0.
var strips: RID
var stops := []               # where rows begin

func _init(right := 30.):
	gutter = right
	clip_contents = false
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	vertical_scroll_mode = SCROLL_MODE_SHOW_NEVER
	bead = Plate.new(self,false,7.)
	bead.paint(Color(1.,1.,1.,.55),true)
	bead.value("shadow",.4)
	var face := StyleBoxEmpty.new()
	face.content_margin_left = SIDE
	face.content_margin_right = right
	face.content_margin_top = TOP
	face.content_margin_bottom = LOW
	add_theme_stylebox_override("panel",face)
	strips = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(strips,get_canvas_item())
	RenderingServer.canvas_item_set_draw_index(strips,4000)
	RenderingServer.canvas_item_set_material(strips,edge_look().get_rid())
	# The bar lies over the soft edges.
	RenderingServer.canvas_item_set_draw_behind_parent(bead.item,false)
	RenderingServer.canvas_item_set_draw_index(bead.item,4001)

static var look: ShaderMaterial

static func edge_look() -> ShaderMaterial:
	if not look:
		look = ShaderMaterial.new()
		look.shader = preload("res://controls/edge.gdshader")
	return look

func _notification(what):
	if what==NOTIFICATION_PREDELETE and strips.is_valid(): RenderingServer.free_rid(strips)

# `area` is where the rows go. The container itself is larger.
func cover(area: Rect2):
	position = area.position-Vector2(SIDE,TOP)
	size = area.size+Vector2(SIDE+gutter,TOP+LOW)

func reach() -> float:
	var bar := get_v_scroll_bar()
	return maxf(0.,bar.max_value-bar.page)

func rail() -> Rect2:
	return Rect2(size.x-gutter*.5-7.,TOP+2.,6.,size.y-TOP-LOW-4.)

func thumb() -> Rect2:
	var line := rail()
	var bar := get_v_scroll_bar()
	var tall := clampf(line.size.y*bar.page/maxf(1.,bar.max_value),34.,line.size.y)
	var y := line.position.y+(line.size.y-tall)*scroll_vertical/maxf(1.,reach())
	return Rect2(line.position.x,y,line.size.x,tall)

func glide(to: float):
	if goal<0.:
		smooth = scroll_vertical
		speed = 0.
	goal = clampf(to,0.,reach())

# A row that is not there reports another place, so the way is measured from the layout.
@warning_ignore("native_method_override")
func ensure_control_visible(control: Control):
	var y := 0.
	var node := control
	while node!=self:
		y += node.position.y
		node = node.get_parent()
	goal = -1.
	var top := y+scroll_vertical-TOP
	var page := size.y-TOP-LOW
	var to := float(scroll_vertical)
	if top<to: to = top
	elif top+control.size.y>to+page: to = top+control.size.y-page
	else: return
	for stop in stops:
		if stop>=to-SPARE and stop<=top+1.:
			to = stop
			break
	scroll_vertical = ceili(to)

func _gui_input(event: InputEvent):
	if event is InputEventMouseButton:
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and reach()>0.:
			var way := -1. if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.
			glide(stop_near((goal if goal>=0. else float(scroll_vertical))+way*88.*maxf(event.factor,.2),way))
			accept_event()
		if event.button_index==MOUSE_BUTTON_LEFT:
			if not is_nan(grip) and not event.pressed: glide(stop_near(scroll_vertical))
			grip = NAN
			if event.pressed and reach()>0. and event.position.x>rail().position.x-7.:
				var at := thumb()
				if at.has_point(Vector2(at.get_center().x,event.position.y)): grip = event.position.y-at.position.y
				else:
					grip = at.size.y*.5
					drag(event.position.y)
				accept_event()
	if event is InputEventMouseMotion and not is_nan(grip):
		drag(event.position.y)
		accept_event()

func drag(y: float):
	var line := rail()
	goal = -1.
	scroll_vertical = roundi((y-grip-line.position.y)/maxf(1.,line.size.y-thumb().size.y)*reach())

func _process(dt: float):
	if not is_visible_in_tree():
		goal = -1.
		return
	if goal>=0.:
		# Someone else moved the page: that is where it stays.
		if absf(scroll_vertical-smooth)>1.5: goal = -1.
		else:
			var rate := 19.
			var error := smooth-goal
			var b := speed+rate*error
			var decay := exp(-rate*dt)
			smooth = goal+(error+b*dt)*decay
			speed = (speed-rate*b*dt)*decay
			if absf(smooth-goal)<.4 and absf(speed)<8.:
				scroll_vertical = roundi(goal)
				goal = -1.
			else:
				scroll_vertical = roundi(smooth)
				smooth = clampf(smooth,scroll_vertical-.5,scroll_vertical+.5)
	fold()
	bead.shown = reach()>1.
	if not bead.shown: return
	var mouse := get_local_mouse_position()
	var close := not is_nan(grip) or (mouse.x>rail().position.x-7. and Rect2(Vector2.ZERO,size).has_point(mouse))
	near = lerpf(near,float(close),1.-exp(-dt*16.))
	bead.place(thumb().grow(near*1.5))
	bead.hot = close
	bead.down = not is_nan(grip)

# Rows keep their size. One that goes over the edge dissolves there, a soft strip follows
# how much of it is left, so nothing jumps and there is nothing to wait for.
func fold():
	var state := [scroll_vertical,size,get_v_scroll_bar().max_value]
	for page in get_children():
		if page is Control: state.append_array([page.visible,page.size,page.get_child_count(),page.get_child(0).get_instance_id() if page.get_child_count() else 0])
	if state==folded: return
	folded = state
	stops.clear()
	upper = 0.
	lower = 0.
	for page in get_children():
		if page is Container and page.visible: turn_rows(page,page.position.y)
	# Shadows are cut only while a row lies over the edge.
	clip_contents = upper>0. or lower>0.
	RenderingServer.canvas_item_clear(strips)
	if upper>0.: strip(-20.,2.,2.+upper)
	if lower>0.: strip(size.y+20.,size.y-2.,size.y-2.-lower)

# The clean panel over the rows, whole from `out` to `edge` and nothing at `to`.
func strip(out: float, edge: float, to: float):
	for part in [[out,edge,1.],[edge,to,0.]]:
		var corners := PackedVector2Array([Vector2(-20.,part[0]),Vector2(size.x+20.,part[0]),Vector2(size.x+20.,part[1]),Vector2(-20.,part[1])])
		var fade := PackedVector2Array([Vector2(0.,1.),Vector2(1.,1.),Vector2(1.,part[2]),Vector2(0.,part[2])])
		RenderingServer.canvas_item_add_polygon(strips,corners,PackedColorArray([Color.WHITE]),fade)

func turn_rows(page: Container, y: float):
	if not page.sort_children.is_connected(forget): page.sort_children.connect(forget)
	# The page reaches far over the edges. It must not lie in the way of what is there.
	page.mouse_filter = MOUSE_FILTER_IGNORE
	for row in page.get_children():
		if not row is Control or not row.visible: continue
		var top: float = y+row.position.y
		if (row is GridContainer or row is VBoxContainer) and not row.has_meta("one_piece"):
			turn_rows(row,top)
			continue
		var stop := top+scroll_vertical-TOP
		if stops.is_empty() or absf(stops.back()-stop)>4.: stops.append(stop)
		var tall: float = maxf(1.,row.size.y)
		var above := TOP-top
		var below := top+tall-(size.y-LOW)
		var there := 1.
		if above>SPARE:
			var rest := tall-above
			there = smoothstep(2.,14.,rest)
			if there>0.: upper = maxf(upper,minf(minf(SOFT,above*1.5),rest+TOP))
		if below>SPARE:
			var rest := tall-below
			there = minf(there,smoothstep(2.,14.,rest))
			if there>0.: lower = maxf(lower,minf(minf(SOFT,below*1.5),rest+LOW))
		row.modulate.a = there
		# What cannot be seen cannot be hit either.
		var turn := Vector2.ONE*(1. if there>0. else .001)
		if row.has_method("roll_to"): row.roll_to(turn)
		else: row.scale = turn
		row.process_mode = PROCESS_MODE_INHERIT if there>0. else PROCESS_MODE_DISABLED

func forget():
	folded = []
	fold.call_deferred()

# The place for the page nearest to the wanted one. With a direction it is always
# another place than now.
func stop_near(to: float, way := 0.) -> float:
	var from := goal if goal>=0. else float(scroll_vertical)
	var best := clampf(to,0.,reach())
	var least := INF
	for stop in stops+[0.,reach()]:
		var place := clampf(stop,0.,reach())
		if way!=0. and (place-from)*way<6.: continue
		if absf(place-to)<least:
			least = absf(place-to)
			best = place
	return best
