class_name ThemeUtil
extends RefCounted

const BG := Color(0.07, 0.075, 0.08, 0.88)
const PANEL := Color(0.12, 0.13, 0.145, 0.92)
const AMBER := Color(0.78, 0.74, 0.62, 1)
const TEXT := Color(0.84, 0.84, 0.82, 1)
const DIM := Color(0.52, 0.54, 0.56, 1)
const DANGER := Color(0.78, 0.16, 0.14, 1)


static func paint_root(root: Control, backdrop: String = "res://assets/sprites/ui/main_menu_bg.png") -> void:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	if backdrop != "" and ResourceLoader.exists(backdrop):
		var tex := TextureRect.new()
		tex.name = "Backdrop"
		tex.texture = load(backdrop)
		tex.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_SCALE
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(tex)
	var bg := ColorRect.new()
	bg.name = "Scrim"
	bg.color = Color(0.04, 0.04, 0.05, 0.58)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)


static func panel(parent: Control, name: String, pos: Vector2, size: Vector2) -> Panel:
	var p := Panel.new()
	p.name = name
	p.position = pos
	p.size = size
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = Color(0.22, 0.16, 0.16, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


static func label(parent: Node, text: String, pos: Vector2, size_px: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


static func button(parent: Node, text: String, pos: Vector2, size: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.position = pos
	b.size = size
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.14, 0.14, 0.16, 1)
	n.border_color = Color(0.55, 0.18, 0.16, 1)
	n.set_border_width_all(1)
	n.set_corner_radius_all(0)
	var h := n.duplicate()
	h.bg_color = Color(0.22, 0.16, 0.16, 1)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", h)
	b.add_theme_color_override("font_color", AMBER)
	b.add_theme_font_size_override("font_size", 16)
	parent.add_child(b)
	return b


static func line_edit(parent: Node, text: String, pos: Vector2, size: Vector2) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.position = pos
	e.size = size
	parent.add_child(e)
	return e
