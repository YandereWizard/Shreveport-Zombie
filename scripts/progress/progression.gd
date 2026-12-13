class_name Progression
extends RefCounted

## Career survival / XP tracking only. No level thresholds or unlock effects.

const XP_PER_MINUTE := 10.0
const SAVE_PATH := "user://progression.cfg"


static func level_key(location_id: String, night_index: int) -> String:
	return "%s:%d" % [location_id, night_index]


static func xp_for_seconds(seconds: float) -> int:
	if seconds <= 0.0:
		return 0
	return int(floor(seconds / 60.0 * XP_PER_MINUTE))


static func empty_level() -> Dictionary:
	return {
		"seconds": 0.0,
		"best_seconds": 0.0,
		"xp": 0,
		"runs": 0,
	}


static func apply_run(levels: Dictionary, key: String, seconds: float) -> Dictionary:
	var rec: Dictionary = levels.get(key, empty_level()).duplicate(true)
	var survived := maxf(0.0, seconds)
	var gained: int = xp_for_seconds(survived)
	rec["seconds"] = survived
	rec["best_seconds"] = maxf(float(rec.get("best_seconds", 0.0)), survived)
	rec["xp"] = int(rec.get("xp", 0)) + gained
	rec["runs"] = int(rec.get("runs", 0)) + 1
	levels[key] = rec
	return {
		"key": key,
		"seconds": survived,
		"xp_gained": gained,
		"best_seconds": float(rec.best_seconds),
		"level_xp": int(rec.xp),
		"runs": int(rec.runs),
	}


static func save(path: String, xp_total: int, total_seconds: float, levels: Dictionary, upgrades: Dictionary = {}) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("career", "xp_total", xp_total)
	cfg.set_value("career", "total_seconds", total_seconds)
	for key in levels.keys():
		var rec: Dictionary = levels[key]
		var section := "level.%s" % key
		cfg.set_value(section, "seconds", float(rec.get("seconds", 0.0)))
		cfg.set_value(section, "best_seconds", float(rec.get("best_seconds", 0.0)))
		cfg.set_value(section, "xp", int(rec.get("xp", 0)))
		cfg.set_value(section, "runs", int(rec.get("runs", 0)))
	for weapon_id in upgrades.keys():
		var nodes = upgrades[weapon_id]
		var joined := ""
		if nodes is PackedStringArray:
			joined = ",".join(nodes)
		elif nodes is Array:
			joined = ",".join(PackedStringArray(nodes))
		else:
			joined = str(nodes)
		cfg.set_value("upgrades", str(weapon_id), joined)
	return cfg.save(path)


static func load_from(path: String) -> Dictionary:
	var cfg := ConfigFile.new()
	var out := {"xp_total": 0, "total_seconds": 0.0, "levels": {}, "upgrades": {}}
	if cfg.load(path) != OK:
		return out
	out.xp_total = int(cfg.get_value("career", "xp_total", 0))
	out.total_seconds = float(cfg.get_value("career", "total_seconds", 0.0))
	var levels: Dictionary = {}
	for section in cfg.get_sections():
		if not str(section).begins_with("level."):
			continue
		var key := str(section).substr(6)
		levels[key] = {
			"seconds": float(cfg.get_value(section, "seconds", 0.0)),
			"best_seconds": float(cfg.get_value(section, "best_seconds", 0.0)),
			"xp": int(cfg.get_value(section, "xp", 0)),
			"runs": int(cfg.get_value(section, "runs", 0)),
		}
	out.levels = levels
	var upgrades: Dictionary = {}
	if cfg.has_section("upgrades"):
		for key in cfg.get_section_keys("upgrades"):
			var raw := str(cfg.get_value("upgrades", key, ""))
			var nodes: Array = []
			if raw != "":
				for part in raw.split(",", false):
					nodes.append(str(part))
			upgrades[str(key)] = nodes
	out.upgrades = upgrades
	return out
