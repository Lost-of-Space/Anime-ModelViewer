extends RefCounted

# Short names for the glass controls.
const Plate = preload("res://controls/plate.gd")
const GlassButton = preload("res://controls/button.gd")
const Segments = preload("res://controls/segments.gd")
const Scale = preload("res://controls/slider.gd")
const Stepper = preload("res://controls/stepper.gd")
const Swatches = preload("res://controls/swatches.gd")
const Scroll = preload("res://controls/scroll.gd")
const Sheet = preload("res://controls/sheet.gd")
const Progress = preload("res://controls/progress.gd")
const Look = preload("res://controls/look.gd")
const Pictures = preload("res://controls/pictures.gd")
const UI = preload("res://style.gd")

static func column(gap := 10) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",gap)
	return list

static func grid(columns: int, gap := 10) -> GridContainer:
	var cells := GridContainer.new()
	cells.columns = columns
	cells.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cells.add_theme_constant_override("h_separation",gap)
	cells.add_theme_constant_override("v_separation",gap)
	return cells

static func toggle(parent: Control, caption: String, on: bool, changed: Callable) -> GlassButton:
	var b := GlassButton.new()
	b.text = caption
	b.toggle_mode = true
	b.switch = true
	b.ghost = true
	b.set_pressed_no_signal(on)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	b.toggled.connect(changed)
	return b
