class_name WaveDirector
extends Node

signal wave_complete
signal all_waves_complete

var night: NightData
var elapsed: float = 0.0
var launched: Array = []
var spawn_queue: Array = []
var running: bool = false
var groan_played: bool = false
var map_info: Dictionary = {}


func configure(p_night: NightData, p_map: Dictionary) -> void:
	night = p_night
	map_info = p_map
	elapsed = 0.0
	launched.clear()
	spawn_queue.clear()
	running = true
	groan_played = false


static func duration_for(p_night: NightData) -> float:
	if p_night == null:
		return 1.0
	return p_night.duration_seconds()


func night_duration() -> float:
	return duration_for(night)


func _exit_tree() -> void:
	running = false


func _process(delta: float) -> void:
	if not running or night == null:
		return
	if not is_inside_tree():
		running = false
		return
	if GameState.phase == GameState.Phase.GAME_OVER:
		running = false
		return
	if Net.has_peer(self) and not Net.is_server(self):
		return
	elapsed += delta
	if not groan_played and elapsed >= 0.2:
		groan_played = true
		AudioDirector.play("groan")
		AudioDirector.play("scream")
		AudioDirector.play("bang")
	var waves: Array = night.waves
	for i in range(waves.size()):
		if i in launched:
			continue
		var w: Dictionary = waves[i]
		if elapsed >= float(w.get("delay", 0.0)):
			launched.append(i)
			_queue_wave(w)
	_drain_queue(delta)
	if launched.size() >= waves.size() and spawn_queue.is_empty() and GameState.zombies_alive <= 0 and elapsed > 2.0:
		running = false
		all_waves_complete.emit()
		GameState.begin_night_survived()


func _queue_wave(w: Dictionary) -> void:
	for s in w.get("spawns", []):
		var count := int(s.get("count", 1))
		var interval := float(s.get("interval", 1.0))
		var t := 0.0
		for i in range(count):
			spawn_queue.append({
				"at": elapsed + t,
				"type": str(s.get("type", "standard")),
				"lane": int(s.get("lane", 0)),
			})
			t += interval


func _drain_queue(_delta: float) -> void:
	var remain: Array = []
	for item in spawn_queue:
		if elapsed >= float(item.at):
			_spawn(str(item.type), int(item.lane), false)
		else:
			remain.append(item)
	spawn_queue = remain


func _spawn(type_id: String, lane: int, force_sprinter: bool = false) -> void:
	var scene: PackedScene = load("res://scenes/entities/zombie.tscn")
	if scene == null:
		return
	var z: Node2D = scene.instantiate()
	z.type_id = type_id
	z.lane = lane
	var sprinter := (
		force_sprinter
		or type_id == "zombie_dog"
		or ZombiePacing.should_spawn_sprinter(elapsed, duration_for(night), randf())
	)
	z.is_sprinter = sprinter
	z.starts_running = sprinter
	var loc_id: String = str(map_info.get("location_id", GameState.location_id if GameState else ""))
	var bids := _barricade_ids_for(loc_id)
	var spawn_lane := posmod(lane + GameState.zombies_spawned_total, BarricadeSystem.SECTION_COUNT)
	var bid: String = BarricadeSystem.pick_spawn_barricade(loc_id, bids, GameState.zombies_spawned_total, spawn_lane)
	z.target_barricade = bid
	z.target_section = spawn_lane
	var sp: Vector2 = BarricadeSystem.zombie_spawn(loc_id, bid, spawn_lane)
	if not BarricadeSystem.is_dual_lane(loc_id):
		var spawns: Array = map_info.get("spawn_points", [])
		if spawns.size() > 0:
			sp = spawns[clampi(spawn_lane, 0, spawns.size() - 1)]
	var jitter := Vector2(randf() * 18.0, (randf() - 0.5) * 10.0)
	if Catalog:
		var loc: LocationData = Catalog.get_location(loc_id)
		if loc:
			jitter = loc.spawn_jitter_offset()
			if loc.spawn_lane_x_step > 0.5:
				jitter.x += float(spawn_lane) * loc.spawn_lane_x_step
	if BarricadeSystem.is_dual_lane(loc_id):
		var ad := BarricadeSystem.approach_dir_for(loc_id, bid)
		jitter.x = ad * absf(jitter.x)
	z.position = BarricadeSystem.clamp_walkable(sp + jitter, loc_id)
	z.name = "Z_%d" % GameState.zombies_spawned_total
	var host := get_parent().get_node_or_null("Entities/Zombies")
	if host == null:
		host = get_parent()
	host.add_child(z, true)
	GameState.zombies_spawned_total += 1
	GameState.zombies_alive += 1
	GameState.log_event("zombie_spawned", {"type": type_id, "lane": lane, "sprinter": sprinter})
	if Net.is_server(self):
		rpc(
			"_net_spawn_zombie",
			type_id,
			lane,
			sprinter,
			z.name,
			z.position,
			z.target_barricade,
			z.target_section,
			bool(z.get("has_helmet"))
		)


@rpc("authority", "call_remote", "reliable")
func _net_spawn_zombie(
	type_id: String,
	lane: int,
	sprinter: bool,
	node_name: String,
	pos: Vector2,
	bid: String,
	section: int,
	p_has_helmet: bool = true
) -> void:
	if Net.is_server(self):
		return
	var host := get_parent().get_node_or_null("Entities/Zombies")
	if host == null:
		host = get_parent()
	var existing: Node = host.get_node_or_null(node_name) if host else null
	if existing:
		_retarget_spawned_zombie(existing, type_id, lane, sprinter, pos, bid, section, p_has_helmet)
		return
	var scene: PackedScene = load("res://scenes/entities/zombie.tscn")
	if scene == null:
		return
	var z: Node2D = scene.instantiate()
	z.name = node_name
	z.type_id = type_id
	z.lane = lane
	z.is_sprinter = sprinter
	z.starts_running = sprinter
	z.target_barricade = bid
	z.target_section = section
	z.position = pos
	if "has_helmet" in z:
		z.has_helmet = p_has_helmet
	if host:
		host.add_child(z, true)
	if z.has_method("apply_network_spawn"):
		z.apply_network_spawn(type_id, lane, sprinter, pos, bid, section, p_has_helmet)


func _retarget_spawned_zombie(
	z: Node,
	type_id: String,
	lane: int,
	sprinter: bool,
	pos: Vector2,
	bid: String,
	section: int,
	p_has_helmet: bool
) -> void:
	## MultiplayerSpawner clones zombie.tscn with default type_id="standard".
	## Apply the host's type_id + has_helmet so join peers match riot_police.
	if z.has_method("apply_network_spawn"):
		z.apply_network_spawn(type_id, lane, sprinter, pos, bid, section, p_has_helmet)
		return
	z.set("type_id", type_id)
	z.set("lane", lane)
	z.set("is_sprinter", sprinter)
	z.set("starts_running", sprinter)
	z.set("target_barricade", bid)
	z.set("target_section", section)
	if z is Node2D:
		(z as Node2D).position = pos
	z.set("has_helmet", p_has_helmet)


func _barricade_ids_for(loc_id: String) -> PackedStringArray:
	var raw: Variant = map_info.get("barricade_ids", null)
	if raw is PackedStringArray and (raw as PackedStringArray).size() > 0:
		return raw
	if raw is Array and (raw as Array).size() > 0:
		var packed := PackedStringArray()
		for item in raw:
			packed.append(str(item))
		return packed
	if Catalog:
		var loc: LocationData = Catalog.get_location(loc_id)
		if loc and loc.barricade_ids.size() > 0:
			return loc.barricade_ids
	return PackedStringArray(["front"])


func spawn_one(type_id: String, lane: int = 0, force_sprinter: bool = false) -> Node:
	_spawn(type_id, lane, force_sprinter)
	var host := get_parent().get_node_or_null("Entities/Zombies")
	if host and host.get_child_count() > 0:
		return host.get_child(host.get_child_count() - 1)
	return null
