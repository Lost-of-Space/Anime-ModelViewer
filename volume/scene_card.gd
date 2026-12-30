extends BaseButton

# A scene in the menu: a small picture of it, its name and what it is good for.
const UI = preload("res://style.gd")
const PAD := 8.
const PICTURES := {
	"room":'<defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#9ec1ea"/><stop offset="1" stop-color="#fff3d9"/></linearGradient></defs><rect width="600" height="216" fill="#dad8d4"/><rect width="96" height="216" fill="#b3c0c7"/><rect x="136" y="22" width="190" height="120" fill="#fffaf3"/><rect x="144" y="30" width="174" height="104" fill="url(#s)"/><path d="M144 104H168V92H190V108H216V96H240V112H270V100H296V110H318V134H144Z" fill="#c5d3dd"/><path d="M202 30V134M260 30V134M144 58H318" stroke="#fffaf3" stroke-width="5"/><rect x="430" y="30" width="86" height="70" fill="#98765a"/><rect x="436" y="36" width="74" height="58" fill="#f4e7d6"/><circle cx="484" cy="56" r="9" fill="#db8f63"/><path d="M436 78Q456 58 474 74T510 70V94H436Z" fill="#5d7c89"/><rect x="396" y="122" width="150" height="34" fill="#d9b58e"/><path d="M402 128H468V152H402ZM474 128H540V152H474Z" fill="#f4ebda"/><path d="M0 172 96 150H600V216H0Z" fill="#c9b7a9"/><path d="M96 150H600" stroke="#fff8ea" stroke-width="7"/><path d="M150 154 60 216M250 154 210 216M350 154 360 216M450 154 510 216M550 154 660 216" stroke="#b09d8e" stroke-width="2"/><path d="M190 154H280L230 216H100Z" fill="#fff0cf" opacity=".4"/>',
	"open":'<defs><linearGradient id="b" x1="0" y1="0" x2="1" y2=".3"><stop offset="0" stop-color="#f8ebdf"/><stop offset=".5" stop-color="#e6e9ec"/><stop offset="1" stop-color="#a3b6c8"/></linearGradient><linearGradient id="f" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8b97ad" stop-opacity="0"/><stop offset="1" stop-color="#7482a0" stop-opacity=".95"/></linearGradient></defs><rect width="600" height="216" fill="url(#b)"/><path d="M300 78 -900 216M300 78 -540 216M300 78 -270 216M300 78 -60 216M300 78 120 216M300 78 240 216M300 78 360 216M300 78 480 216M300 78 660 216M300 78 870 216M300 78 1140 216M300 78 1500 216M0 92H600M0 100H600M0 113H600M0 133H600M0 164H600" stroke="url(#f)" stroke-width="2.4" fill="none"/><ellipse cx="300" cy="160" rx="66" ry="17" stroke="#3d4a63" stroke-width="3" fill="none"/><path d="M392 160H474M456 147 476 160 456 173" stroke="#3d4a63" stroke-width="4" fill="none" stroke-linecap="round" stroke-linejoin="round"/>'
}
var caption := ""
var note := ""
var picture: Texture2D
const Plate = preload("res://controls/plate.gd")
const ROUND := 14.
var plate: Plate
var heat := 0.
var chosen := 0.

func setup(key: String, name_text: String, note_text: String):
	caption = name_text
	note = note_text
	picture = UI.texture('<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="432" viewBox="0 0 600 216">%s</svg>'%PICTURES[key])

func _ready():
	toggle_mode = true
	focus_mode = FOCUS_ALL
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	size_flags_horizontal = SIZE_EXPAND_FILL
	resized.connect(fit)
	for change in [focus_entered,focus_exited]: change.connect(queue_redraw)
	plate = Plate.new(self,false,13.,22.)
	button_down.connect(func(): plate.down = true)
	button_up.connect(func(): plate.down = false)
	fit()

func fit():
	custom_minimum_size.y = roundf(PAD+(size.x-PAD*2.)*.36+58.)
	queue_redraw()

func _process(dt: float):
	if not is_visible_in_tree(): return
	plate.hot = is_hovered()
	plate.paint(Plate.MINT if button_pressed else Plate.CLEAR)

# The picture lies under the glass, with round corners like everything else.
func _draw():
	if has_focus() and not is_hovered() and Input.get_mouse_button_mask()==0:
		draw_style_box(UI.box(Color.TRANSPARENT,25,Color(.13,.45,.47,.7)),Rect2(Vector2.ZERO,size).grow(3.))
	var wide := size.x-PAD*2.
	var area := Rect2(PAD,PAD,wide,wide*.36)
	var points := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in 4:
		var middle := area.position+Vector2(ROUND if k in [1,2] else area.size.x-ROUND,ROUND if k>=2 else area.size.y-ROUND)
		for i in 9:
			var p := middle+Vector2.from_angle((k+i/8.)*PI*.5)*ROUND
			points.append(p)
			uvs.append((p-area.position)/area.size)
	draw_colored_polygon(points,Color.WHITE,uvs,picture)
	points.append(points[0])
	draw_polyline(points,Color(1.,1.,1.,.65),1.4,true)
	var font := get_theme_default_font()
	var y := PAD+wide*.36
	var tint := UI.INK
	draw_string(font,Vector2(18.,y+24.),caption,HORIZONTAL_ALIGNMENT_LEFT,size.x-36.,16,tint)
	draw_string(font,Vector2(18.,y+44.),note,HORIZONTAL_ALIGNMENT_LEFT,size.x-36.,13,Color(tint,.72))
