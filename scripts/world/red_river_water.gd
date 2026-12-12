class_name RedRiverWater
extends Sprite2D

## Headless-safe flowing Red River. Lives on the far-background band
## (MapDepth.FAR_FEATURE) so it never paints over the driveway, railing,
## SUV, or porte-cochère. The canvas_item shader uses TIME; this node also
## ticks `flow_offset` so the band keeps moving even if a capture path
## freezes shader TIME.

const FLOW_SPEED := 0.028
var flow_offset: float = 0.0
var _mat: ShaderMaterial


func _ready() -> void:
	name = "RedRiverWater"
	z_index = MapDepth.FAR_FEATURE
	centered = false
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if material is ShaderMaterial:
		_mat = material as ShaderMaterial
	set_process(true)


func _process(delta: float) -> void:
	flow_offset += delta * FLOW_SPEED
	if _mat:
		_mat.set_shader_parameter("flow_offset", flow_offset)
