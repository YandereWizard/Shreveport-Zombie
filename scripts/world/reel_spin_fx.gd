class_name ReelSpinFx
extends Sprite2D

## Subtle reel-window overlay. Triggered when a zombie hits a standing
## slot-machine bay. Never emits coins.

const SPIN_SECONDS := 0.62
const SPIN_RATE := 2.8
const STRIP_PATH := "res://assets/sprites/barricade_casino/reel_strip.png"

var spinning: bool = false
var spin_left: float = 0.0
var spin_offset: float = 0.0
var _mat: ShaderMaterial


func _ready() -> void:
	name = "ReelWindow"
	centered = true
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	visible = false
	if texture == null and ResourceLoader.exists(STRIP_PATH):
		texture = load(STRIP_PATH) as Texture2D
	if material == null:
		var sh: Shader = load("res://shaders/reel_spin.gdshader") as Shader
		if sh:
			_mat = ShaderMaterial.new()
			_mat.shader = sh
			material = _mat
	elif material is ShaderMaterial:
		_mat = material as ShaderMaterial
	set_process(true)


func trigger() -> void:
	spinning = true
	spin_left = SPIN_SECONDS
	visible = true
	if _mat:
		_mat.set_shader_parameter("spin", 1.0)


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
