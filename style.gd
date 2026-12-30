extends RefCounted

const INK = Color("202127")
const MUTED = Color("474a55")
const FINE := 4
const FILLED := ["play","stop"]
static var medium: Font        # the face of all plain text and of the buttons
static var fine: Font          # the same face as plain pictures of letters, see print_fine()
static var strong: Font        # a bold face that stays sharp when the panel is scaled
const PATHS = {
	"download":"M12 3V15 M6.5 10 12 15.5 17.5 10 M4 20H20",
	"sliders":"M4 7H13 M19 7H20 M13 7A3 3 0 1 0 19 7A3 3 0 1 0 13 7 M4 17H5 M11 17H20 M5 17A3 3 0 1 0 11 17A3 3 0 1 0 5 17",
	"copy":"M8 8H20V20H8Z M16 8V4H4V16H8",
	"check":"M5 12.5 10 17.5 19.5 7",
	"close":"M5 5 19 19 M19 5 5 19",
	"search":"M4 10.5A6.5 6.5 0 1 0 17 10.5A6.5 6.5 0 1 0 4 10.5 M15.3 15.3 21 21",
	"refresh":"M20 5V10H15 M4 19V14H9 M5.5 9A7.5 7.5 0 0 1 19 8L20 10 M18.5 15A7.5 7.5 0 0 1 5 16L4 14",
	"stop":"M6 6H18V18H6Z",
	"people":"M5 8A4 4 0 1 0 13 8A4 4 0 1 0 5 8 M2 20Q2 14 9 14T16 20 M16 4.6A4 4 0 0 1 16 11.4 M18.5 14.6Q22 16 22 20",
	"dress":"M8 3 9.5 7 7 11 3 21H21L17 11 14.5 7 16 3 M8 3Q12 7 16 3 M7 11H17",
	"trash":"M3 6H21 M9 6V3H15V6 M6 6L7 21H17L18 6 M10 10V17 M14 10V17",
	"face":"M2 12A10 10 0 1 0 22 12A10 10 0 1 0 2 12 M8 10V9 M16 10V9 M8 15Q12 19 16 15",
	"scene":"M5 4H19Q21 4 21 6V18Q21 20 19 20H5Q3 20 3 18V6Q3 4 5 4Z M3 17 9 11 14 16 17 13 21 17 M14.5 8.5A1.2 1.2 0 1 0 16.9 8.5A1.2 1.2 0 1 0 14.5 8.5",
	"menu":"M3 5H21 M3 12H21 M3 19H21",
	"back":"M21 12H5.5 M12 4 4.5 12 12 20",
	"settings":"M3 6H11 M17 6H21 M3 17H6 M12 17H21 M11 6A3 3 0 1 0 17 6A3 3 0 1 0 11 6 M6 17A3 3 0 1 0 12 17A3 3 0 1 0 6 17",
	"clock":"M12 2A10 10 0 1 0 12 22A10 10 0 1 0 12 2 M12 6V12L16 15",
	"cube":"M12 2 22 7.5V17L12 22 2 17V7.5Z M2 7.5 12 13 22 7.5 M12 13V22 M7 5 17 10",
	"folder":"M2 18V6Q2 4 4 4H9L12 7H20Q22 7 22 9V18Q22 20 20 20H4Q2 20 2 18Z M3 11H21",
	"save":"M5 3H16L21 8V19Q21 21 19 21H5Q3 21 3 19V5Q3 3 5 3Z M8 3V9H16V3 M7 21V14H17V21",
	"reset":"M3 5V11H9 M3 11A9 9 0 1 1 5 18",
	"focus":"M3 9V4H8 M16 4H21V9 M21 15V20H16 M8 20H3V15 M8 12A4 4 0 1 0 16 12A4 4 0 1 0 8 12",
	"pose":"M3 7H7 M13 7H21 M7 7A3 3 0 1 0 13 7A3 3 0 1 0 7 7 M3 17H12 M18 17H21 M12 17A3 3 0 1 0 18 17A3 3 0 1 0 12 17",
	"down":"M6 9 12 15 18 9",
	"play":"M7 4 20 12 7 20Z",
	"pause":"M8 5V19 M16 5V19",
	"mouse":"M5 9A7 7 0 0 1 19 9V15A7 7 0 0 1 5 15Z M12 7V11"
}

# Drawn much finer than it is shown, so it stays sharp at any scale of the interface.
# The same sign as strokes with square ends, like the arrow on the handle of a panel.
static func mark(key: String, size := 20) -> Texture2D:
	return icon(key,Color.WHITE,size,"stroke-linecap=\"butt\" stroke-linejoin=\"miter\" stroke-width=\"3.4\"")

# Text on glass buttons, like in volume/button_ink.gd: the letters are made larger and
# drawn smaller. `pose` is the transform the control draws with, `at` is on the baseline.
static func print_fine(on: CanvasItem, pose: Transform2D, caption: String, at: Vector2, fs: int, tint: Color, wide := -1.):
	if not fine:
		var stock := ThemeDB.fallback_font as FontFile
		fine = stock
		if stock and not stock.data.is_empty():
			fine = FontFile.new()
			fine.data = stock.data
			fine.hinting = TextServer.HINTING_NONE
			fine.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_ONE_QUARTER
	on.draw_set_transform_matrix(pose*Transform2D(0.,Vector2(.5,.5),0.,at))
	on.draw_string(fine,Vector2.ZERO,caption,HORIZONTAL_ALIGNMENT_LEFT,wide*2. if wide>0. else -1.,fs*2,tint)
	on.draw_set_transform_matrix(pose)

static func icon(key: String, tint := INK, size := 18, line := "stroke-linecap=\"round\" stroke-linejoin=\"round\" stroke-width=\"1.8\"") -> Texture2D:
	var fine := size*FINE
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><path d="%s" stroke="#%s" %s fill="%s"/></svg>' % [fine,fine,PATHS[key],tint.to_html(false),line,"#"+tint.to_html(false) if key in FILLED else "none"]
	var img := Image.new()
	img.load_svg_from_string(svg)
	img.generate_mipmaps()
	var result := ImageTexture.create_from_image(img)
	result.set_size_override(Vector2i(size,size))
	return result

static func texture(svg: String) -> Texture2D:
	var img := Image.new()
	img.load_svg_from_string(svg)
	return ImageTexture.create_from_image(img)

static func box(color: Color, radius := 12, border := Color.TRANSPARENT, pad := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(1)
	s.content_margin_left = pad
	s.content_margin_right = pad
	return s

static func bold(l: Label, italic := false):
	if strong and not italic:
		l.add_theme_font_override("font",strong)
		return
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI","Arial"])
	font.font_weight = 800
	font.font_italic = italic
	l.add_theme_font_override("font",font)

static func selector(b: OptionButton):
	b.custom_minimum_size.y = 38
	b.add_theme_constant_override("arrow_margin",12)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for key in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var face := box(Color("eef0f2") if key in ["hover","pressed"] else Color("e2e4e773"),4,Color.TRANSPARENT,12)
		face.set_border_width_all(0)
		face.border_width_bottom = 1
		face.border_color = INK if key == "focus" else Color("c7cbd0")
		b.add_theme_stylebox_override(key,face)
		var suffix: String = "" if key == "normal" else "_"+key
		b.add_theme_color_override("font"+suffix+"_color",INK)
