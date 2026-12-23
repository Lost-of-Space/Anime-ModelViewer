extends BaseButton

var side: float
var direction: float
const EXTRA := 44.
var slab_center := Vector2.ZERO
var automatic := false
var heat := 0.

func _init(sign_x: float):
	side = sign_x
	direction = side
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	focus_mode = FOCUS_NONE
	action_mode = ACTION_MODE_BUTTON_PRESS
	size = Vector2(EXTRA,400)


func follow(panel: Control, showing: bool, basis: Basis, dt: float):
	# Keep the engraved lip in the viewport even when the controls slide away.
	var width := get_viewport_rect().size.x
	var center := panel.position+panel.size*.5
	var extension := basis.x*(side*EXTRA*.5)
	slab_center = center+Vector2(extension.x,-extension.y)
	var mark := basis*Vector3(side*panel.size.x*.5,0.,10.5)
	var x := slab_center.x+mark.x
	var limit := size.x*.5 if side>0 else width-size.x*.5
	if not panel.visible or (x-limit)*side < 0.:
		slab_center.x += limit-x
		x = limit
	# Match the projected axis of the groove, including a compound tilt.
	var axis := Vector2(-basis.y.x,basis.y.y)
	size.y = panel.size.y*axis.length()
	pivot_offset = size*.5
	rotation = atan2(-axis.x,axis.y)
	position = Vector2(x,slab_center.y-mark.y)-pivot_offset
	var t := 1.-exp(-dt*22.)
	heat = lerpf(heat,float(is_hovered()),t)
	direction = lerpf(direction,-side if showing else side,t)

