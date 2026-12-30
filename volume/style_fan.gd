extends Control

# How the character is drawn: a small stack of cards in the corner of the scene. Under the
# pointer it opens like a fan, each card shows her face in its style. Pointing at a card
# tries the style on her, a click keeps it.
const UI = preload("res://style.gd")
const Tile = preload("res://catalog/cell.gdshader")
const CARD := Vector2(96,132)
const REACH := 292.           # from the hub of the fan to the lower edge of a card
const STEP := deg_to_rad(12.6)
const MARGIN := 18.
var app
var pictures
var cards: Array[Card] = []
var open := 0.
var opened := false
var held := false             # opened by a click, stays without the pointer for a while
var left_for := 0.            # seconds since the pointer went away
var stayed := 0.
var trying := -1              # the style she wears only while it is pointed at
var order := []
var unit := 1.                # the size of the cards depends on the window
var corner := Vector2(NAN,NAN)

class Card extends Control:
	var title := ""
	var art := TextureRect.new()
	var mat := ShaderMaterial.new()
	var glow := 0.
	var heat := 0.
	var seen := 0.
	var at := Vector2.ZERO
	var turned := 0.
	var bed := StyleBoxFlat.new()
	func _init(caption: String):
		title = caption
		size = CARD
		pivot_offset = CARD*.5
		mouse_filter = MOUSE_FILTER_STOP
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		bed.bg_color = Color(.8,.85,.9)
		bed.set_corner_radius_all(17)
		bed.shadow_color = Color(.05,.10,.20,.20)
		bed.shadow_size = 11
		bed.shadow_offset = Vector2(1.,4.)
		mat.shader = Tile
		var looks := {extent=CARD,focus=Vector2(.5,.5),place=Vector2(.5,.5),span=1.,radius=17.,ground=.72,bright=0.,deep=.69,plain=.8,hue=Vector3(.88,.92,.95)}
		for key in looks: mat.set_shader_parameter(key,looks[key])
		art.material = mat
		art.texture = preload("res://catalog/blank.gd").texture()
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.show_behind_parent = true
		art.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(art)
		art.size = CARD
	func _draw():
		var font: Font = UI.strong if UI.strong else get_theme_default_font()
		draw_string(font,Vector2(11.,CARD.y-12.),title,HORIZONTAL_ALIGNMENT_LEFT,-1,12,Color.WHITE)

func setup(host, names: Array):
	app = host
	pictures = host.poses.pictures
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in names.size():
		var card := Card.new(names[i])
		card.tooltip_text = "Режим відображення   ·   G"
		card.gui_input.connect(press.bind(i))
		add_child(card)
		cards.append(card)
	pictures.faced.connect(func(i, picture):
		cards[i].art.texture = picture
		cards[i].seen = maxf(cards[i].seen,.01))

# As large a part of the window as in the concept: 132 of 900 lines.
func measure() -> float:
	var view := get_viewport().get_visible_rect().size
	return clampf(minf(view.x/1440.,view.y/900.),.5,1.4)

func press(event: InputEvent, which: int):
	if not (event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT): return
	accept_event()
	if not opened:
		unfold(true)
		return
	trying = -1
	app.set_style(which)

func unfold(by_click := false):
	opened = true
	held = by_click
	left_for = 0.

func fold():
	opened = false
	held = false
	give_back()

func give_back():
	if trying<0: return
	trying = -1
	app.lighting.apply(app.model_style)

func pointed() -> int:
	var over := get_viewport().gui_get_hovered_control()
	return cards.find(over) if over is Card else -1

# Where a card lies in the open fan and in the stack: middle and angle.
func spread(i: int) -> Array:
	var angle := (i-(cards.size()-1)*.5)*STEP
	var most := (cards.size()-1)*.5*STEP
	var low := REACH*cos(most)-CARD.x*.5*sin(most)
	var hub := corner+Vector2(-(REACH+CARD.y)*sin(most)-CARD.x*.5*cos(most),low)*unit
	var out := (REACH+CARD.y*.5+(13. if i==shown_style() else 0.))*unit
	return [hub+Vector2(sin(angle),-cos(angle))*out,angle]

func stacked(i: int) -> Array:
	var back := posmod(app.model_style-i,cards.size())
	var angle := deg_to_rad(3.-6.*back)
	return [corner-Vector2(CARD.x*.5+6.+back*5.,CARD.y*.5+6.-back*.5)*unit,angle]

func shown_style() -> int:
	return trying if trying>=0 else app.model_style

# `right` is where the free part of the scene ends.
func place(right: float, bottom: float, dt: float):
	var goal := Vector2(right,bottom)-Vector2.ONE*MARGIN*unit
	corner = goal if is_nan(corner.x) else corner.lerp(goal,1.-exp(-dt*14.))

func step(dt: float, right: float, bottom: float, free: bool):
	visible = free and app.lighting.available()
	if not visible:
		if opened: fold()
		return
	unit = measure()
	place(right,bottom,dt)
	pictures.want_faces(cards.size(),dt)
	var over := pointed()
	if over>=0:
		left_for = 0.
		stayed += dt
		if not opened and app.open_on_hover and stayed>.07 and Input.get_mouse_button_mask()==0: unfold()
	else:
		stayed = 0.
		left_for += dt
		if opened and left_for>(.9 if held else .32): fold()
	open = lerpf(open,float(opened),1.-exp(-dt*(15. if opened else 11.)))
	if absf(open-float(opened))<.001: open = float(opened)
	# While the cards still fly the pointer does not choose.
	if opened and open>.9:
		if over<0: give_back()
		elif over!=shown_style():
			trying = over if over!=app.model_style else -1
			app.lighting.apply(over)
	for i in cards.size():
		var card := cards[i]
		var a := stacked(i)
		var b := spread(i)
		var way := smoothstep(0.,1.,open)
		var pace := 1.-exp(-dt*20.)
		var middle: Vector2 = a[0].lerp(b[0],way)
		card.turned = lerpf(a[1],b[1],way)
		card.at = middle if card.at==Vector2.ZERO else card.at.lerp(middle,pace)
		card.position = card.at-CARD*.5
		card.rotation = lerp_angle(card.rotation,card.turned,pace)
		card.glow = lerpf(card.glow,float(i==shown_style())*way,pace)
		card.heat = lerpf(card.heat,float(i==over),pace)
		card.scale = Vector2.ONE*(1.+.03*card.heat)*unit
		if card.seen>0.: card.seen = minf(1.,card.seen+dt*4.)
		for pair in [["selected",card.glow],["heat",card.heat*.5],["art",card.seen]]: card.mat.set_shader_parameter(pair[0],pair[1])
	arrange()

# In the fan they lie from left to right, in the stack the chosen one is on top.
func arrange():
	var now := [opened,app.model_style]
	if now==order: return
	order = now
	var line := cards.duplicate()
	if not opened: line.sort_custom(func(a,b): return posmod(app.model_style-cards.find(a),cards.size())>posmod(app.model_style-cards.find(b),cards.size()))
	for card in line: card.move_to_front()
