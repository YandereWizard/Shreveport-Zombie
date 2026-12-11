class_name NightData
extends Resource

@export var night_number: int = 1
@export var display_name: String = "Night 1"
@export var flavor: String = ""
@export var waves: Array = []
@export var pre_groan_seconds: float = 3.5
@export var pressure: float = 1.0


func duration_seconds() -> float:
	var last := 0.0
	for w in waves:
		if typeof(w) != TYPE_DICTIONARY:
			continue
		var delay := float(w.get("delay", 0.0))
		var wave_end := delay
		for s in w.get("spawns", []):
			if typeof(s) != TYPE_DICTIONARY:
				continue
			var count := int(s.get("count", 1))
			var interval := float(s.get("interval", 0.0))
			wave_end = maxf(wave_end, delay + interval * float(maxi(count - 1, 0)))
		last = maxf(last, wave_end)
	return maxf(last, 1.0)
