extends Node2D

@export var barricade_id: String = "front"
@export var lane: int = 0

var visual: String = "intact"
var pct: float = 100.0

@onready var label: Label = $Label
@onready var body: ColorRect = $Body
@onready var posts: ColorRect = $Posts
@onready var sprite: Sprite2D = get_node_or_null("Sprite")


func _ready() -> void:
	add_to_group("barricades")
	set_meta("barricade_id", barricade_id)
	GameState.barricade_changed.connect(_on_changed)
	_apply(GameState.barricade_pct(barricade_id), GameState.barricade_visual(barricade_id))


func _on_changed(id: String, _hp: float, p: float, vis: String) -> void:
	if id != barricade_id:
		return
	_apply(p, vis)


func _apply(p: float, vis: String) -> void:
	pct = p
	visual = vis
	if label:
		label.text = "%s  %d%%" % [barricade_id.capitalize(), int(round(p))]
	if sprite:
		sprite.texture = SpriteFactory.barricade_texture(vis)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.modulate = Color(0.75, 0.7, 0.7, 0.9) if vis == "destroyed" else Color.WHITE
	if body:
		body.visible = sprite == null
		match vis:
			"intact":
				body.color = Color(0.38, 0.28, 0.18, 0.95)
				body.size.y = 86
			"minor":
				body.color = Color(0.36, 0.24, 0.14, 0.9)
				body.size.y = 78
			"significant":
				body.color = Color(0.32, 0.18, 0.1, 0.82)
				body.size.y = 64
			"near_collapse":
				body.color = Color(0.28, 0.12, 0.08, 0.7)
				body.size.y = 42
			"destroyed":
				body.color = Color(0.12, 0.08, 0.06, 0.35)
				body.size.y = 16
		body.position.y = -body.size.y
	if posts:
		posts.visible = sprite == null
	# Rubble sprite stays readable; ColorRect fallback still dims when no sheet.
	if sprite == null:
		modulate.a = 0.35 if vis == "destroyed" else 1.0
