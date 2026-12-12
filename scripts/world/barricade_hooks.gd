class_name BarricadeHooks
extends RefCounted

## Optional per-prop behaviours a kit can attach (casino spinning reels,
## fairground lights, etc.). Unknown ids are stored as metadata so a later
## map can wire the animation without changing Barricade.


static func attach(host: Node2D, hook_id: String, placement: Dictionary, stage: int) -> void:
	if host == null or hook_id == "":
		return
	host.set_meta("barricade_hook", hook_id)
	host.set_meta("barricade_hook_stage", stage)
	match hook_id:
		"spinning_reel":
			## Future casino kit: animate this prop's reels while the section stands.
			host.set_meta("hook_spinning_reel", stage > 0)
		_:
			host.set_meta("barricade_hook_%s" % hook_id, placement)
