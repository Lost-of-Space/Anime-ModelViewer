extends RefCounted

# Words and signs cut into the face of a panel. They look like the arrow on its handle:
# one even slate colour, darker under the pointer, with a thin glint on the far lip.
const Plate = preload("res://controls/plate.gd")
const UI = preload("res://style.gd")
const Palette = preload("res://controls/palette.gd")
const BED := Color(.385,.425,.505)
const DEEP := Color(.24,.275,.34)

static func lip() -> Vector2:
	return -Vector2(sin(Plate.lamp-.68),-cos(Plate.lamp-.68))*.8

static func words(on: CanvasItem, at: Vector2, text: String, fs: int, hot := 0., seen := 1.):
	if seen<=.01: return
	var shine: float = minf(1.,.4*Palette.values.carve)
	UI.print_fine(on,Transform2D.IDENTITY,text,at+lip(),fs,Color(1.,1.,1.,shine*seen))
	UI.print_fine(on,Transform2D.IDENTITY,text,at,fs,Color(BED.lerp(DEEP,.35+.65*hot),seen))

static func picture(on: CanvasItem, icon: Texture2D, middle: Vector2, hot := 0., seen := 1.):
	var at := middle-icon.get_size()*.5
	on.draw_texture(icon,at+lip(),Color(1.,1.,1.,minf(1.,.5*Palette.values.carve)*seen))
	on.draw_texture(icon,at,Color(BED.lerp(DEEP,hot),seen))
