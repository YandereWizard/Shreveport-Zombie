extends Node

var players: Dictionary = {}
var streams: Dictionary = {}
var pager_timer: float = 18.0
var last_played_id: String = ""
var pager_interval_fired: int = 0
var _loop_player: AudioStreamPlayer
var _loop_id: String = ""
const PAGER_BEEP_ENABLED := false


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
	_loop_player.bus = "SFX"
	_loop_player.name = "LoopSFX"
	add_child(_loop_player)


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
	return false


func _local_character() -> String:
	var id := Net.local_id()
	if Net.players.has(id):
		return str(Net.players[id].get("character", "convict"))
	return Net.local_character


func play(id: String, bus: String = "SFX") -> void:
	if id == "pager" and not PAGER_BEEP_ENABLED:
		return
	last_played_id = id
	var stream: AudioStream = streams.get(id)
	if stream == null:
		return
	var p: AudioStreamPlayer = players.get(bus)
	if p == null:
		p = players.get("SFX")
	if p == null:
		return
	if p.playing and bus == "SFX":
		p = players.get("SFX2", p)
	p.stream = stream
	p.play()


func play_weapon(weapon_id: String) -> void:
	match weapon_id:
		"pistol":
			play("gun_pistol")
		"revolver":
			play("gun_revolver")
		"hunting_rifle":
			play("gun_rifle")
		"shotgun":
			play("gun_shotgun")
		"mp5":
			play("gun_mp5")
		"assault_rifle":
			play("gun_ar")
		"baseball_bat":
			play("bat_swing")
		"chainsaw":
			play_loop("chainsaw_buzz")
		_:
			play("gun_pistol")


func play_reload(weapon_id: String = "") -> void:
	## Hook for auto-reload SFX. PR #44 replaces the generic "reload"
	## stream with per-weapon recordings; keep this signature stable.
	if weapon_id == "baseball_bat" or weapon_id == "chainsaw":
		return
	play("reload")


func play_loop(id: String) -> void:
	if _loop_id == id and _loop_player and _loop_player.playing:
		return
	var stream: AudioStream = streams.get(id)
	if stream == null or _loop_player == null:
		return
	_loop_id = id
	_loop_player.stream = stream
	_loop_player.play()


func stop_loop(id: String = "") -> void:
	if id != "" and _loop_id != id:
		return
	_loop_id = ""
	if _loop_player:
		_loop_player.stop()


func _load_streams() -> void:
	var names := [
		"gun_pistol", "gun_revolver", "gun_rifle", "gun_shotgun", "gun_mp5", "gun_ar", "bat_swing",
		"chainsaw_buzz", "reload", "groan", "scream", "bang", "pager", "radio_static", "hit_body", "hit_head",
		"headshot", "helmet_break", "vest_ricochet", "breach", "night_ambience", "reel_spin",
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
		"gun_rifle":
			hz = 70.0
			ms = 110
		"gun_shotgun":
			hz = 50.0
			ms = 140
		"gun_ar":
			hz = 110.0
			ms = 40
		"gun_mp5":
			hz = 150.0
			ms = 32
		"chainsaw_buzz":
			hz = 95.0
			ms = 320
		"groan":
			hz = 70.0
			ms = 400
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
		"reload":
			hz = 480.0
			ms = 150
		"night_ambience":
			hz = 55.0
			ms = 800
		"reel_spin":
			hz = 420.0
			ms = 280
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
