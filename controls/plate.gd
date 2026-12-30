extends Node

# The glass body of a control. It draws right behind its host and is not a control
# itself, so containers and the order of children know nothing about it.
const Shade = preload("res://controls/glass.gdshader")
const PAD := 44.               # room for the shadow
const MINT := Color(-1.,-1.,-1.,1.)  # the accent colour of controls/palette.gd
const CLEAR := Color(1.,1.,1.,0.)
# Shared by all the pieces. The viewer keeps them current.
static var lamp := 0.
static var bend := 1.
static var frost := .2
static var frames := {}       # instance id of a panel -> its tilt
var host: Control
var item: RID
var mat := ShaderMaterial.new()
var groove := false
var whole := true             # covers the host, or only the part given to place()
var part := Rect2()
var corner := -1.             # -1 makes round ends
var depth := 11.
var tint := CLEAR
var tint_now := CLEAR
var hot := false
var down := false
var heat := 0.
var push := 0.
var panel := 0
var turned := 0.               # a piece can lie at an angle, see lay()
var told := []                # what the shader knows, to say only what is new
var shown := true:
	set(value):
		shown = value
		if item.is_valid(): RenderingServer.canvas_item_set_visible(item,value)

func _init(owner_control: Control, cut := false, thick := 11., round_by := -1.):
	host = owner_control
	groove = cut
	depth = thick
	corner = round_by
	mat.shader = Shade
	mat.set_shader_parameter("groove",cut)
	mat.set_shader_parameter("depth",thick)
	item = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(item,host.get_canvas_item())
	RenderingServer.canvas_item_set_draw_behind_parent(item,true)
	RenderingServer.canvas_item_set_material(item,mat.get_rid())
	var layer: int = host.get_meta("glass_plates",0)
	host.set_meta("glass_plates",layer+1)
	RenderingServer.canvas_item_set_draw_index(item,layer)
	host.add_child(self,false,Node.INTERNAL_MODE_BACK)
	host.resized.connect(shape)
	shape()

func _notification(what):
	if what==NOTIFICATION_PREDELETE and item.is_valid(): RenderingServer.free_rid(item)

func _enter_tree():
	var above := host.get_parent()
	panel = 0
	while above:
		if above.has_meta("glass_panel"):
			panel = above.get_instance_id()
			break
		above = above.get_parent()

func place(area: Rect2):
	if not whole and part==area: return
	whole = false
	part = area
	shape()

func shape():
	var area := Rect2(Vector2.ZERO,host.size) if whole else part
	RenderingServer.canvas_item_clear(item)
	if area.size.x<1. or area.size.y<1.: return
	RenderingServer.canvas_item_add_rect(item,area.grow(PAD),Color.WHITE)
	var least := minf(area.size.x,area.size.y)*.5
	mat.set_shader_parameter("center",area.get_center())
	mat.set_shader_parameter("half_size",area.size*.5)
	mat.set_shader_parameter("radius",least if corner<0. else minf(corner,least))

# A rounded bar from one point of the host to another.
func lay(a: Vector2, b: Vector2, thick: float):
	turned = -(b-a).angle()
	RenderingServer.canvas_item_set_transform(item,Transform2D(-turned,(a+b)*.5))
	var span := Vector2(a.distance_to(b)+thick,thick)
	place(Rect2(-span*.5,span))

# How much the piece has grown or given in. What is printed on it moves the same way.
func growth() -> float:
	return 1.+.018*heat-.038*push

# The print lies inside the glass, a little below its face.
func sink() -> Vector2:
	var tilt: Basis = frames.get(panel,Basis.IDENTITY)
	return Vector2(tilt.x.z,-tilt.y.z)/maxf(.3,tilt.z.z)*depth*.4

func value(key: String, amount: float):
	mat.set_shader_parameter(key,amount)

# Shows only under the pointer or when it is chosen, see `ghost`.
var ghost := false
var chosen := false
var veil := 1.

# The colour comes in gradually unless it has to be there at once.
func paint(color: Color, now := false):
	if color.a==0.: color = Color(tint_now,0.)
	tint = color
	if now:
		tint_now = color
		mat.set_shader_parameter("tint",color)

func _process(dt: float):
	if not shown or not host.is_visible_in_tree(): return
	var pace := 1.-exp(-dt*20.)
	heat = lerpf(heat,float(hot),pace)
	push = lerpf(push,float(down),1.-exp(-dt*(46. if down else 24.)))
	if not tint_now.is_equal_approx(tint):
		if tint_now.a<.01: tint_now = Color(tint,tint_now.a)
		tint_now = tint_now.lerp(tint,pace)
		mat.set_shader_parameter("tint",tint_now)
	if ghost:
		var goal := maxf(float(hot),float(chosen))
		veil = goal if absf(veil-goal)<.01 else lerpf(veil,goal,pace)
		RenderingServer.canvas_item_set_visible(item,veil>0.)
		mat.set_shader_parameter("veil",veil)
		if veil<=0.: return
	var view := host.get_viewport()
	var state := [snappedf(heat,.002),snappedf(push,.002),lamp,bend,frost,frames.get(panel,Basis.IDENTITY),turned,view.get_mouse_position(),view.get_visible_rect().size]
	if state==told: return
	told = state
	mat.set_shader_parameter("heat",heat)
	mat.set_shader_parameter("push",push)
	mat.set_shader_parameter("lamp",lamp)
	mat.set_shader_parameter("bend",bend)
	mat.set_shader_parameter("frost",frost)
	mat.set_shader_parameter("orientation",frames.get(panel,Basis.IDENTITY)*Basis(Vector3.BACK,turned))
	mat.set_shader_parameter("cursor",view.get_mouse_position())
	mat.set_shader_parameter("viewport",view.get_visible_rect().size)
