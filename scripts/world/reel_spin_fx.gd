class_name ReelSpinFx
extends Node2D

## Clipped reel-glass overlay. Sized to one cabinet's window (~22x12 game px).
## Triggered when a zombie hits a standing slot-machine bay. Never emits coins.

const SPIN_SECONDS := 0.70
const SPIN_RATE := 3.4
const STRIP_PATH := "res://assets/sprites/barricade_casino/reel_strip.png"
const WINDOW_W := 22.0
const WINDOW_H := 12.0

var spinning: bool = false
var spin_left: float = 0.0
var spin_offset: float = 0.0
var window_w: float = WINDOW_W
var window_h: float = WINDOW_H
var _clip: Sprite2D
var _strip: Sprite2D
var _mat: ShaderMaterial


func _ready() -> void:
	name = "ReelWindow"
	z_index = 12
	_ensure_nodes()
	set_process(true)


func _ensure_nodes() -> void:
	_clip = get_node_or_null("Clip") as Sprite2D
	if _clip == null:
		_clip = Sprite2D.new()
		_clip.name = "Clip"
		_clip.centered = true
		_clip.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		## Opaque mask + CLIP_CHILDREN_ONLY: Godot stencils from parent alpha,
		## so a transparent clip sprite would hide the strip entirely.
		_clip.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		add_child(_clip)
	_strip = _clip.get_node_or_null("Strip") as Sprite2D
	if _strip == null:
		_strip = Sprite2D.new()
		_strip.name = "Strip"
		_strip.centered = true
		_strip.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_clip.add_child(_strip)
	if _strip.texture == null and ResourceLoader.exists(STRIP_PATH):
		_strip.texture = load(STRIP_PATH) as Texture2D
	if _strip.material == null:
		var sh: Shader = load("res://shaders/reel_spin.gdshader") as Shader
		if sh:
			_mat = ShaderMaterial.new()
			_mat.shader = sh
			_strip.material = _mat
	elif _strip.material is ShaderMaterial:
		_mat = _strip.material as ShaderMaterial


func _set_clip_texture(lw: float, lh: float) -> void:
	var iw := maxi(1, roundi(lw))
	var ih := maxi(1, roundi(lh))
	var img := Image.create(iw, ih, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	var tex := ImageTexture.create_from_image(img)
	_clip.texture = tex
	_clip.scale = Vector2.ONE


func layout_on(spr: Sprite2D, placement: Dictionary) -> void:
	_ensure_nodes()
	if spr == null or spr.texture == null:
		return
	var full_w := float(spr.texture.get_width())
	var full_h := float(spr.texture.get_height())
	if full_w < 1.0 or full_h < 1.0:
		return
	var region := Rect2(0, 0, full_w, full_h)
	if spr.region_enabled:
		region = spr.region_rect
	var tw := region.size.x
	var th := region.size.y
	if tw < 1.0 or th < 1.0:
		return
	var sx := absf(spr.scale.x)
	var sy := absf(spr.scale.y)
	var gw := float(placement.get("reel_game_w", WINDOW_W))
	var gh := float(placement.get("reel_game_h", WINDOW_H))
	gw = clampf(gw, 18.0, 26.0)
	gh = clampf(gh, 10.0, 14.0)
	window_w = gw
	window_h = gh
	var lw := gw / maxf(0.05, sx)
	var lh := gh / maxf(0.05, sy)
	_set_clip_texture(lw, lh)
	if _strip.texture:
		var ftw := float(_strip.texture.get_width())
		var fth := float(_strip.texture.get_height())
		if ftw > 0.0 and fth > 0.0:
			## Fill the clipped window; the strip is taller so a Y-scroll reads as a spin.
			_strip.scale = Vector2(lw / ftw, (lh * 3.0) / fth)
			_strip.position = Vector2.ZERO
	var u := float(placement.get("reel_u", 0.48))
	var v := float(placement.get("reel_v", 0.33))
	## Kit UVs are authored on the full-canvas plate. Region-cropped bays
	## remap into the visible machine so the glass stays ~22×12.
	if spr.region_enabled:
		u = (u * full_w - region.position.x) / tw
		v = (v * full_h - region.position.y) / th
	position = Vector2((u - 0.5) * tw, (v - 0.5) * th)


func trigger() -> void:
	_ensure_nodes()
	spinning = true
	spin_left = SPIN_SECONDS
	## Start mid-scroll so the overlay is obviously different from painted 7s.
	spin_offset = 0.38
	visible = true
	if _mat:
		_mat.set_shader_parameter("spin", 1.0)
		_mat.set_shader_parameter("offset", spin_offset)


func _process(delta: float) -> void:
	if not spinning:
		return
	spin_left -= delta
	spin_offset = fmod(spin_offset + delta * SPIN_RATE, 1.0)
	if _mat:
		_mat.set_shader_parameter("offset", spin_offset)
		_mat.set_shader_parameter("spin", 1.0 if spin_left > 0.0 else 0.0)
	if spin_left <= 0.0:
		spinning = false
		visible = false
		if _mat:
			_mat.set_shader_parameter("spin", 0.0)
