class_name BarricadeHooks
extends RefCounted

## Optional per-prop behaviours a kit can attach (casino spinning reels,
## fairground lights, etc.). Unknown ids are stored as metadata so a later
## map can wire the animation without changing Barricade.

## Slot machines click and spin on hit. Coins never burst or spill.
const COIN_BURST_ENABLED := false
const REEL_HOOK := "spinning_reel"


static func attach(host: Node2D, hook_id: String, placement: Dictionary, stage: int) -> void:
	if host == null or hook_id == "":
		return
	host.set_meta("barricade_hook", hook_id)
	host.set_meta("barricade_hook_stage", stage)
	match hook_id:
		REEL_HOOK:
			host.set_meta("hook_spinning_reel", stage > 0)
			_ensure_reel_overlay(host, placement, stage)
		_:
			host.set_meta("barricade_hook_%s" % hook_id, placement)


static func trigger_hit(host: Node2D, stage: int = 1) -> bool:
	if host == null or not is_instance_valid(host):
		return false
	if stage <= 0:
		return false
	var hook := str(host.get_meta("barricade_hook", ""))
	if hook != REEL_HOOK and not bool(host.get_meta("hook_spinning_reel", false)):
		return false
	_ensure_reel_overlay(host, {}, stage)
	var fx: Node = _reel_node(host)
	if fx and fx.has_method("trigger"):
		fx.call("trigger")
	if AudioDirector:
		AudioDirector.play("reel_spin")
	host.set_meta("last_reel_spin", Time.get_ticks_msec())
	## Intentionally no GPU/CPU coin particles.
	return true


static func coin_burst_enabled() -> bool:
	return COIN_BURST_ENABLED


static func has_coin_burst(host: Node) -> bool:
	if host == null:
		return false
	if COIN_BURST_ENABLED:
		return true
	return _find_coin_particles(host)


static func _find_coin_particles(n: Node) -> bool:
	if n is GPUParticles2D or n is CPUParticles2D:
		var nm := str(n.name).to_lower()
		if "coin" in nm or "payout" in nm or "jackpot" in nm:
			return true
	for c in n.get_children():
		if _find_coin_particles(c):
			return true
	return false


static func _reel_node(host: Node2D) -> Node:
	var spr: Node = host.get_node_or_null("Sprite")
	if spr:
		var fx: Node = spr.get_node_or_null("ReelWindow")
		if fx:
			return fx
	return host.get_node_or_null("ReelWindow")


static func _ensure_reel_overlay(host: Node2D, placement: Dictionary, stage: int) -> void:
	var spr: Sprite2D = host.get_node_or_null("Sprite") as Sprite2D
	var parent: Node2D = spr if spr else host
	var fx: Node = parent.get_node_or_null("ReelWindow")
	if fx == null:
		fx = load("res://scripts/world/reel_spin_fx.gd").new()
		fx.name = "ReelWindow"
		parent.add_child(fx)
	if spr and spr.texture:
		_layout_reel(fx as Sprite2D, spr, placement)
	if fx is CanvasItem:
		var spinning := bool(fx.get("spinning")) if fx.get("spinning") != null else false
		if not spinning:
			(fx as CanvasItem).visible = false
		if stage <= 0:
			(fx as CanvasItem).visible = false
			if fx.get("spinning") != null:
				fx.set("spinning", false)


static func _layout_reel(fx: Sprite2D, spr: Sprite2D, placement: Dictionary) -> void:
	if fx == null or spr == null or spr.texture == null:
		return
	var tw := float(spr.texture.get_width())
	var th := float(spr.texture.get_height())
	if tw < 1.0 or th < 1.0:
		return
	var u0 := float(placement.get("reel_u0", 0.28))
	var u1 := float(placement.get("reel_u1", 0.62))
	var v0 := float(placement.get("reel_v0", 0.22))
	var v1 := float(placement.get("reel_v1", 0.42))
	var px := ((u0 + u1) * 0.5 - 0.5) * tw
	var py := ((v0 + v1) * 0.5 - 0.5) * th
	fx.position = Vector2(px, py)
	var rw := maxf(8.0, (u1 - u0) * tw)
	var rh := maxf(8.0, (v1 - v0) * th)
	if fx.texture:
		var ftw := float(fx.texture.get_width())
		var fth := float(fx.texture.get_height())
		if ftw > 0.0 and fth > 0.0:
			fx.scale = Vector2(rw / ftw, rh / fth)
