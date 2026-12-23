extends RefCounted

const INK = Color("202127")
const MUTED = Color("545762")
const PATHS = {
	"face":"M2 12A10 10 0 1 0 22 12A10 10 0 1 0 2 12 M8 10V9 M16 10V9 M8 15Q12 19 16 15",
	"menu":"M3 5H21 M3 12H21 M3 19H21",
	"back":"M20 12H4 M11 5 4 12 11 19",
	"settings":"M3 6H11 M17 6H21 M3 17H6 M12 17H21 M11 6A3 3 0 1 0 17 6A3 3 0 1 0 11 6 M6 17A3 3 0 1 0 12 17A3 3 0 1 0 6 17",
	"clock":"M12 2A10 10 0 1 0 12 22A10 10 0 1 0 12 2 M12 6V12L16 15",
	"cube":"M12 2 22 7.5V17L12 22 2 17V7.5Z M2 7.5 12 13 22 7.5 M12 13V22 M7 5 17 10",
	"folder":"M2 18V6Q2 4 4 4H9L12 7H20Q22 7 22 9V18Q22 20 20 20H4Q2 20 2 18Z M3 11H21",
	"save":"M5 3H16L21 8V19Q21 21 19 21H5Q3 21 3 19V5Q3 3 5 3Z M8 3V9H16V3 M7 21V14H17V21",
	"reset":"M3 5V11H9 M3 11A9 9 0 1 1 5 18",
	"focus":"M3 9V4H8 M16 4H21V9 M21 15V20H16 M8 20H3V15 M8 12A4 4 0 1 0 16 12A4 4 0 1 0 8 12",
	"pose":"M3 7H7 M13 7H21 M7 7A3 3 0 1 0 13 7A3 3 0 1 0 7 7 M3 17H12 M18 17H21 M12 17A3 3 0 1 0 18 17A3 3 0 1 0 12 17",
	"down":"M6 9 12 15 18 9",
	"mouse":"M5 9A7 7 0 0 1 19 9V15A7 7 0 0 1 5 15Z M12 7V11"
}

static func icon(key: String, tint := INK, size := 18) -> Texture2D:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 24 24"><path d="%s" stroke="#%s" stroke-linecap="round" stroke-linejoin="round" stroke-width="1.8" fill="none"/></svg>' % [size,size,PATHS[key],tint.to_html(false)]
	return texture(svg)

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
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Segoe UI","Arial"])
	font.font_weight = 800
	font.font_italic = italic
	l.add_theme_font_override("font",font)

static func selector(b: OptionButton):
	b.custom_minimum_size.y = 38
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for key in ["normal","hover","pressed","hover_pressed","disabled","focus"]:
		var face := box(Color("eef0f2") if key in ["hover","pressed"] else Color.TRANSPARENT,0)
		face.set_border_width_all(0)
		face.border_width_bottom = 1
		face.border_color = INK if key == "focus" else Color("c7cbd0")
		b.add_theme_stylebox_override(key,face)
		var suffix: String = "" if key == "normal" else "_"+key
		b.add_theme_color_override("font"+suffix+"_color",INK)
