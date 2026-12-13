extends Node

var players: Dictionary = {}
var streams: Dictionary = {}
var pager_timer: float = 18.0
var last_played_id: String = ""
var pager_interval_fired: int = 0
var _loop_player: AudioStreamPlayer
var _loop_id: String = ""
var _weapon_players: Array[AudioStreamPlayer] = []
var _weapon_rr: int = 0
const PAGER_BEEP_ENABLED := false
const WEAPON_VOICES := 12
const WEAPONS_BUS := "Weapons"

const FIRE_STREAM := {
	"pistol": "gun_pistol",
	"luger_p08": "gun_luger",
	"revolver": "gun_revolver",
	"hunting_rifle": "gun_rifle",
	"mosin_nagant": "gun_mosin",
	"shotgun": "gun_shotgun",
	"double_barrel": "gun_double_barrel",
	"mp5": "gun_mp5",
	"uzi": "gun_uzi",
	"assault_rifle": "gun_ar",
	"m14": "gun_m14",
	"baseball_bat": "bat_swing",
	"chainsaw": "chainsaw_buzz",
	"crossbow": "gun_crossbow",
	"grenade": "grenade_pin",
}

const RELOAD_STREAM := {
	"pistol": "reload_pistol",
	"luger_p08": "reload_luger",
	"revolver": "reload_revolver",
	"hunting_rifle": "reload_rifle",
	"mosin_nagant": "reload_mosin",
	"shotgun": "reload_shotgun",
	"double_barrel": "reload_double_barrel",
	"mp5": "reload_mp5",
	"uzi": "reload_uzi",
	"assault_rifle": "reload_ar",
	"crossbow": "reload_crossbow",
	"m14": "reload_m14",
}

const BOLT_STREAM := {
	"mosin_nagant": "bolt_mosin",
	"hunting_rifle": "reload_rifle",
}

## Mix vs music (-6 dB bus) and zombie SFX (0 dB SFX bus). Auto weapons sit
## quieter so overlapping MP5/AR voices stay under the Weapons limiter.
const STREAM_GAIN_DB := {
	"gun_pistol": -1.5,
	"gun_luger": -2.0,
	"gun_revolver": 0.0,
	"gun_shotgun": 0.5,
	"gun_double_barrel": 1.2,
	"gun_rifle": 1.0,
	"gun_mosin": 1.4,
	"gun_ar": -5.5,
	"gun_mp5": -7.0,
	"gun_uzi": -6.5,
	"bat_swing": -3.0,
	"chainsaw_buzz": -8.0,
	"reload": -8.0,
	"reload_pistol": -6.5,
	"reload_luger": -7.8,
	"reload_revolver": -7.5,
	"reload_shotgun": -6.5,
	"reload_double_barrel": -6.0,
	"reload_rifle": -7.0,
	"reload_mosin": -6.5,
	"bolt_mosin": -5.5,
	"reload_ar": -8.0,
	"reload_mp5": -8.5,
	"reload_uzi": -7.5,
	"gun_crossbow": -2.5,
	"reload_crossbow": -6.0,
	"groan": -4.0,
	"groan_fat": -5.0,
	"scream": -3.0,
	"bang": -6.0,
	"dog_bark": -2.5,
}


func _ready() -> void:
	_load_streams()
	for bus in ["SFX", "Music"]:
		var p := AudioStreamPlayer.new()
		p.bus = bus
		p.name = "Bus_%s" % bus
		add_child(p)
		players[bus] = p
	var extra := AudioStreamPlayer.new()
	extra.bus = "SFX"
	extra.name = "SFX2"
	add_child(extra)
	players["SFX2"] = extra
	_loop_player = AudioStreamPlayer.new()
	_loop_player.bus = _weapons_bus_name()
	_loop_player.name = "LoopSFX"
	_loop_player.volume_db = float(STREAM_GAIN_DB.get("chainsaw_buzz", -8.0))
	add_child(_loop_player)
	for i in range(WEAPON_VOICES):
		var wp := AudioStreamPlayer.new()
		wp.bus = _weapons_bus_name()
		wp.name = "WeaponVoice_%d" % i
		add_child(wp)
		_weapon_players.append(wp)
		players["Weapon_%d" % i] = wp


func _process(delta: float) -> void:
	## Convict pager beep is retired. The silent ankle-monitor light on the
	## Convict player ticks the same 18 s then 16–38 s interval.
	if GameState.phase != GameState.Phase.NIGHT and GameState.phase != GameState.Phase.PREP:
		return
	var local_char := _local_character()
	if local_char != "convict":
		return
	pager_timer -= delta
	if pager_timer <= 0.0:
		pager_timer = randf_range(16.0, 38.0)
		pager_interval_fired += 1
		## Intentionally silent — the Convict ankle monitor on Player
		## owns the visible pulse. Never play("pager").


func pager_beep_enabled() -> bool:
	return PAGER_BEEP_ENABLED


func is_playing_id(id: String) -> bool:
	var stream: AudioStream = streams.get(id)
	if stream == null:
		return false
	for p in players.values():
		if p is AudioStreamPlayer and (p as AudioStreamPlayer).playing and (p as AudioStreamPlayer).stream == stream:
			return true
	if _loop_player and _loop_player.playing and _loop_player.stream == stream:
		return true
	return false


func _local_character() -> String:
	var id := Net.local_id()
	if Net.players.has(id):
		return str(Net.players[id].get("character", "convict"))
	return Net.local_character


func _weapons_bus_name() -> String:
	if AudioServer.get_bus_index(WEAPONS_BUS) >= 0:
		return WEAPONS_BUS
	return "SFX"


func play(id: String, bus: String = "SFX") -> void:
	if id == "pager" and not PAGER_BEEP_ENABLED:
		return
	last_played_id = id
	var stream: AudioStream = streams.get(id)
	if stream == null:
		return
	if _is_weapon_stream(id):
		_play_weapon_voice(id, stream)
		return
	var p: AudioStreamPlayer = players.get(bus)
	if p == null:
		p = players.get("SFX")
	if p == null:
		return
	if p.playing and bus == "SFX":
		p = players.get("SFX2", p)
	p.stream = stream
	p.volume_db = float(STREAM_GAIN_DB.get(id, 0.0))
	p.play()


func play_weapon(weapon_id: String) -> void:
	if weapon_id == "chainsaw":
		play_loop("chainsaw_buzz")
		return
	var stream_id := fire_stream_id(weapon_id)
	play(stream_id, _weapons_bus_name())


func play_bolt(weapon_id: String) -> void:
	var stream_id := bolt_stream_id(weapon_id)
	if stream_id == "":
		return
	play(stream_id, _weapons_bus_name())


func play_reload(weapon_id: String = "") -> void:
	## Auto-reload (PR #46) calls this; per-weapon recordings (PR #44) live
	## on the Weapons bus. Melee has no magazine, so skip the click.
	if weapon_id == "baseball_bat" or weapon_id == "chainsaw" or weapon_id == "grenade":
		return
	var stream_id := reload_stream_id(weapon_id)
	play(stream_id, _weapons_bus_name())


func fire_stream_id(weapon_id: String) -> String:
	return str(FIRE_STREAM.get(weapon_id, "gun_pistol"))


func reload_stream_id(weapon_id: String) -> String:
	if RELOAD_STREAM.has(weapon_id):
		return str(RELOAD_STREAM[weapon_id])
	return "reload"


func bolt_stream_id(weapon_id: String) -> String:
	return str(BOLT_STREAM.get(weapon_id, ""))


func weapon_voice_count() -> int:
	var n := 0
	for p in _weapon_players:
		if p.playing:
			n += 1
	return n


func weapons_bus_has_limiter() -> bool:
	var idx := AudioServer.get_bus_index(_weapons_bus_name())
	if idx < 0:
		return false
	for i in range(AudioServer.get_bus_effect_count(idx)):
		var fx := AudioServer.get_bus_effect(idx, i)
		if fx is AudioEffectLimiter:
			return true
	## Master limiter still catches overlapping bursts if Weapons FX missing.
	var master := AudioServer.get_bus_index("Master")
	for i in range(AudioServer.get_bus_effect_count(master)):
		if AudioServer.get_bus_effect(master, i) is AudioEffectLimiter:
			return true
	return false


func _is_weapon_stream(id: String) -> bool:
	if id.begins_with("gun_") or id.begins_with("reload") or id.begins_with("bolt_"):
		return true
	return id in ["bat_swing", "chainsaw_buzz", "grenade_pin", "grenade_bounce", "grenade_explode"]


func _play_weapon_voice(id: String, stream: AudioStream) -> void:
	if _weapon_players.is_empty():
		return
	var p: AudioStreamPlayer = _weapon_players[_weapon_rr]
	_weapon_rr = (_weapon_rr + 1) % _weapon_players.size()
	p.stream = stream
	p.volume_db = float(STREAM_GAIN_DB.get(id, 0.0))
	p.play()


func play_loop(id: String) -> void:
	if _loop_id == id and _loop_player and _loop_player.playing:
		return
	var stream: AudioStream = streams.get(id)
	if stream == null or _loop_player == null:
		return
	_loop_id = id
	last_played_id = id
	_loop_player.stream = stream
	_loop_player.volume_db = float(STREAM_GAIN_DB.get(id, -8.0))
	_loop_player.play()


func stop_loop(id: String = "") -> void:
	if id != "" and _loop_id != id:
		return
	_loop_id = ""
	if _loop_player:
		_loop_player.stop()


func _load_streams() -> void:
	var names := [
		"gun_pistol", "gun_luger", "gun_revolver", "gun_rifle", "gun_mosin", "gun_shotgun", "gun_double_barrel", "gun_mp5", "gun_uzi", "gun_ar", "gun_m14", "gun_crossbow", "bat_swing",
		"chainsaw_buzz", "reload", "reload_pistol", "reload_luger", "reload_revolver", "reload_shotgun", "reload_double_barrel", "reload_rifle",
		"reload_mosin", "bolt_mosin", "reload_ar", "reload_m14", "reload_mp5", "reload_uzi", "reload_crossbow", "grenade_pin", "grenade_bounce", "grenade_explode", "groan", "groan_fat", "scream", "bang", "pager", "radio_static", "hit_body", "hit_head",
		"headshot", "helmet_break", "vest_ricochet", "breach", "night_ambience", "reel_spin",
		"dog_bark",
	]
	for n in names:
		var path := "res://audio/sfx/%s.wav" % n
		if ResourceLoader.exists(path):
			streams[n] = load(path)
		else:
			streams[n] = _tone_fallback(n)
		_maybe_loop_stream(n, streams[n])


func _tone_fallback(id: String) -> AudioStreamWAV:
	var hz := 180.0
	var ms := 180
	match id:
		"pager":
			hz = 1400.0
			ms = 90
		"gun_pistol", "gun_revolver":
			hz = 90.0
			ms = 70
		"gun_luger":
			hz = 125.0
			ms = 62
		"gun_rifle":
			hz = 70.0
			ms = 110
		"gun_mosin":
			hz = 52.0
			ms = 160
		"bolt_mosin":
			hz = 380.0
			ms = 220
		"gun_shotgun":
			hz = 50.0
			ms = 140
		"gun_double_barrel":
			hz = 36.0
			ms = 220
		"gun_ar", "gun_m14":
			hz = 110.0
			ms = 40
		"reload_m14":
			hz = 240.0
			ms = 180
		"gun_mp5":
			hz = 150.0
			ms = 32
		"gun_uzi":
			hz = 175.0
			ms = 28
		"gun_crossbow":
			hz = 210.0
			ms = 90
		"chainsaw_buzz":
			hz = 95.0
			ms = 320
		"groan":
			hz = 70.0
			ms = 400
		"groan_fat":
			hz = 46.0
			ms = 520
		"scream":
			hz = 320.0
			ms = 280
		"bang":
			hz = 40.0
			ms = 90
		"radio_static":
			hz = 0.0
			ms = 400
		"helmet_break":
			hz = 600.0
			ms = 120
		"vest_ricochet":
			hz = 1480.0
			ms = 90
		"breach":
			hz = 45.0
			ms = 500
		"bat_swing":
			hz = 220.0
			ms = 80
		"hit_head":
			hz = 900.0
			ms = 40
		"headshot":
			hz = 1480.0
			ms = 90
		"hit_body":
			hz = 160.0
			ms = 50
		"reload", "reload_luger", "reload_revolver", "reload_shotgun", "reload_rifle", "reload_ar", "reload_mp5", "reload_uzi":
			hz = 480.0
			ms = 150
		"reload_pistol":
			hz = 980.0
			ms = 720
		"reload_crossbow":
			hz = 220.0
			ms = 420
		"night_ambience":
			hz = 55.0
			ms = 800
		"reel_spin":
			hz = 420.0
			ms = 280
		"dog_bark":
			hz = 240.0
			ms = 220
	return _make_tone(hz, ms)


func _make_tone(hz: float, ms: int) -> AudioStreamWAV:
	var sr := 22050
	var n: int = int(sr * ms / 1000.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t := float(i) / float(sr)
		var env: float = 1.0 - float(i) / float(max(n, 1))
		var s: float
		if hz <= 0.01:
			s = (randf() * 2.0 - 1.0) * env * 0.25
		else:
			s = sin(TAU * hz * t) * env * 0.35
			s += (randf() * 2.0 - 1.0) * 0.08 * env
		var v: int = clampi(int(s * 32767.0), -32767, 32767)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = data
	return wav


func _maybe_loop_stream(id: String, stream: AudioStream) -> void:
	if id != "chainsaw_buzz":
		return
	if stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		var frames := wav.data.size() / 2
		if frames > 0:
			wav.loop_end = frames
