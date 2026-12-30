extends RefCounted

# Glass for the controls that come ready made from the engine.
const Plate = preload("res://controls/plate.gd")
const UI = preload("res://style.gd")

static func empty(left := 18, right := 14) -> StyleBoxEmpty:
	var face := StyleBoxEmpty.new()
	face.content_margin_left = left
	face.content_margin_right = right
	return face

# A field to write in is thin and nearly white, so it does not look like a button.
static func field(edit: LineEdit) -> Plate:
	edit.custom_minimum_size.y = 40
	for key in ["normal","focus","read_only"]: edit.add_theme_stylebox_override(key,empty(40))
	edit.add_theme_color_override("font_color",UI.INK)
	edit.add_theme_color_override("font_placeholder_color",Color("545a68"))
	edit.add_theme_color_override("caret_color",UI.INK)
	edit.add_theme_color_override("clear_button_color",UI.INK)
	edit.add_theme_color_override("selection_color",Color(.36,.85,.80,.45))
	edit.add_theme_font_size_override("font_size",15)
	var plate := Plate.new(edit,false,5.)
	plate.paint(Color(1.,1.,1.,.46),true)
	plate.value("shadow",.35)
	edit.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	edit.focus_entered.connect(func(): plate.hot = true)
	edit.focus_exited.connect(func(): plate.hot = false)
	var lens := UI.icon("search",UI.MUTED)
	edit.draw.connect(func(): edit.draw_texture(lens,Vector2(14,roundf((edit.size.y-18.)*.5))))
	return plate


static func tips(theme: Theme):
	var sheet := UI.box(Color(.955,.967,.982,.96),12,Color(1,1,1,.95),12)
	sheet.content_margin_top = 6
	sheet.content_margin_bottom = 7
	sheet.shadow_color = Color(.08,.14,.24,.18)
	sheet.shadow_size = 7
	theme.set_stylebox("panel","TooltipPanel",sheet)
	theme.set_color("font_color","TooltipLabel",UI.INK)
	theme.set_font_size("font_size","TooltipLabel",13)
