extends Node

signal phase_changed(phase: String)
signal inventory_changed
signal barricade_changed(id: String, hp: float, pct: float, visual: String)
signal night_started(n: int)
signal night_resolved(result: String)
signal player_downed(peer_id: int)
signal player_restored(peer_id: int)
signal loot_awarded(loot: Dictionary)
signal survivor_recruited(id: String)
signal location_changed(id: String)
signal weapon_unlocked(id: String)
signal snapshot_applied
signal progression_changed

enum Phase { MENU, LOBBY, NIGHT, PREP, SCAVENGE, LOCATION_SELECT, GAME_OVER }

var phase: int = Phase.MENU
var night_index: int = 1
var location_id: String = "residential"
var test_mode: bool = false
var rng := RandomNumberGenerator.new()

var shared_inventory: Dictionary = {}
var unlocked_weapons: Array = ["pistol"]
var barricades: Dictionary = {}
var survivors: Array = []
var player_runtime: Dictionary = {}
var search_budget: float = 90.0
var search_budget_max: float = 90.0
var last_loot: Dictionary = {}
var last_found_survivor: String = ""
var last_night_result: String = ""
var game_over_reason: String = ""
var wave_index: int = 0
var zombies_alive: int = 0
var zombies_spawned_total: int = 0
var night_active: bool = false
var pending_location_select: bool = false
var seed_value: int = 1
var events: Array = []

## Career progression (tracking only — no level-up curve or unlock effects).
var xp_total: int = 0
var total_survival_seconds: float = 0.0
var current_survival_seconds: float = 0.0
var current_level_key: String = ""
var last_awarded_xp: int = 0
var survival_by_level: Dictionary = {}
var _survival_awarded: bool = false

## Magazines are finite; reserve ammo is unlimited for now.
const INFINITE_RESERVE := true


func _ready() -> void:
	rng.randomize()
	reset_to_menu()
	if not test_mode:
		load_progression()


func _process(delta: float) -> void:
	if night_active:
		add_survival_time(delta)


func reset_to_menu() -> void:
	phase = Phase.MENU
	night_index = 1
	location_id = "residential"
	pending_location_select = false
	reset_run_economy()
	events.clear()
	phase_changed.emit("menu")


func reset_run_economy() -> void:
	shared_inventory = {
		"food": 2,
		"meds": 1,
		"materials": 8,
		"misc": 0,
		"ammo_pistol": 36,
		"ammo_revolver": 0,
		"ammo_rifle": 0,
		"ammo_shotgun": 0,
		"ammo_assault": 0,
	}
	unlocked_weapons = ["pistol"]
	survivors.clear()
	last_loot.clear()
	last_found_survivor = ""
	last_night_result = ""
	game_over_reason = ""
	search_budget = search_budget_max
	_init_barricades_for_location()
	player_runtime.clear()
	zombies_alive = 0
	zombies_spawned_total = 0
	wave_index = 0
	night_active = false
	inventory_changed.emit()


func seed_rng(p_seed: int) -> void:
	seed_value = p_seed
	rng.seed = p_seed


func log_event(name: String, data: Dictionary = {}) -> void:
	events.append({"e": name, "d": data, "t": Time.get_ticks_msec()})


func set_phase(p: int, name: String) -> void:
	phase = p
	phase_changed.emit(name)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_phase", p, name)


@rpc("authority", "call_remote", "reliable")
func _rpc_phase(p: int, name: String) -> void:
	phase = p
	phase_changed.emit(name)


func begin_lobby() -> void:
	set_phase(Phase.LOBBY, "lobby")


func _init_barricades_for_location() -> void:
	barricades.clear()
	var loc: LocationData = Catalog.get_location(location_id)
	var ids: PackedStringArray = loc.barricade_ids if loc else PackedStringArray(["front"])
	for bid in ids:
		barricades[bid] = BarricadeSystem.make_line(str(bid))
	_emit_all_barricades()


func _line(id: String) -> Dictionary:
	if not barricades.has(id):
		return {}
	var b: Dictionary = barricades[id]
	BarricadeSystem.ensure_sections(b)
	barricades[id] = b
	return b


func barricade_pct(id: String) -> float:
	var b: Dictionary = _line(id)
	if b.is_empty():
		return 0.0
	return BarricadeSystem.average_pct(b)


func barricade_visual(id: String) -> String:
	return CombatResolver.visual_barricade_state(barricade_pct(id))


func barricade_gap_index(id: String) -> int:
	var b: Dictionary = _line(id)
	if b.is_empty():
		return -1
	return BarricadeSystem.first_broken_index(b)


func barricade_section_hp(id: String, index: int) -> float:
	var b: Dictionary = _line(id)
	if b.is_empty():
		return 0.0
	var s: Dictionary = BarricadeSystem.section_at(b, index)
	return float(s.get("hp", 0.0))


func all_barricades_breached() -> bool:
	if barricades.is_empty():
		return true
	for b in barricades.values():
		BarricadeSystem.ensure_sections(b)
		if not b.get("breached", false):
			return false
	return true


func any_barricade_standing() -> bool:
	for b in barricades.values():
		BarricadeSystem.ensure_sections(b)
		if not b.get("breached", false):
			return true
	return false


func damage_barricade(id: String, amount: float) -> Dictionary:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server() or test_mode:
		return _apply_barricade_damage(id, amount, -1)
	rpc_id(1, "_rpc_request_section_damage", id, -1, amount)
	return {}


func damage_barricade_section(id: String, index: int, amount: float) -> Dictionary:
	if not multiplayer.has_multiplayer_peer() or multiplayer.is_server() or test_mode:
		return _apply_barricade_damage(id, amount, index)
	rpc_id(1, "_rpc_request_section_damage", id, index, amount)
	return {}


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_barricade_damage(id: String, amount: float) -> void:
	if multiplayer.is_server():
		_apply_barricade_damage(id, amount, -1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_section_damage(id: String, index: int, amount: float) -> void:
	if multiplayer.is_server():
		_apply_barricade_damage(id, amount, index)


func _apply_barricade_damage(id: String, amount: float, section_index: int = -1) -> Dictionary:
	if not barricades.has(id):
		return {}
	var b: Dictionary = _line(id)
	var before_gap := BarricadeSystem.first_broken_index(b)
	var result: Dictionary
	if section_index >= 0:
		result = BarricadeSystem.damage_section(b, section_index, amount)
	else:
		result = BarricadeSystem.damage_line(b, amount)
	barricades[id] = b
	if before_gap < 0 and BarricadeSystem.has_gap(b):
		log_event("barricade_breached", {"id": id, "gap_index": b.gap_index})
		result["just_breached"] = true
	var pct := BarricadeSystem.average_pct(b)
	var vis := CombatResolver.visual_barricade_state(pct)
	barricade_changed.emit(id, b.hp, pct, vis)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_barricade_sync", id, b)
	result["id"] = id
	result["hp"] = b.hp
	result["pct"] = pct
	result["visual"] = vis
	result["breached"] = b.breached
	result["gap_index"] = int(b.get("gap_index", -1))
	return result


@rpc("authority", "call_remote", "reliable")
func _rpc_barricade_sync(id: String, b: Dictionary) -> void:
	BarricadeSystem.ensure_sections(b)
	barricades[id] = b
	var pct := BarricadeSystem.average_pct(b)
	barricade_changed.emit(id, float(b.hp), pct, CombatResolver.visual_barricade_state(pct))


func repair_barricade(id: String, materials_spent: int) -> bool:
	if not barricades.has(id):
		return false
	if int(shared_inventory.get("materials", 0)) < materials_spent:
		return false
	shared_inventory["materials"] = int(shared_inventory["materials"]) - materials_spent
	var heal: float = float(materials_spent) * 8.0
	var b: Dictionary = _line(id)
	BarricadeSystem.repair_line(b, heal)
	barricades[id] = b
	inventory_changed.emit()
	var pct := BarricadeSystem.average_pct(b)
	barricade_changed.emit(id, b.hp, pct, CombatResolver.visual_barricade_state(pct))
	_sync_economy()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_barricade_sync", id, b)
	return true


func set_barricade_hp_pct(id: String, pct: float) -> void:
	if not barricades.has(id):
		_init_barricades_for_location()
	if not barricades.has(id):
		barricades[id] = BarricadeSystem.make_line(id)
	var b: Dictionary = _line(id)
	BarricadeSystem.set_all_pct(b, pct)
	barricades[id] = b
	barricade_changed.emit(id, b.hp, barricade_pct(id), barricade_visual(id))
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_barricade_sync", id, b)


func ensure_player(peer_id: int, character: String = "convict") -> Dictionary:
	if not player_runtime.has(peer_id):
		player_runtime[peer_id] = {
			"id": peer_id,
			"character": character,
			"hp": 100.0,
			"max_hp": 100.0,
			"downed": false,
			"weapon": "pistol",
			"mag": Catalog.get_weapon("pistol").mag_size,
			"reloading": false,
		}
	return player_runtime[peer_id]


func apply_player_damage(peer_id: int, amount: float) -> Dictionary:
	var p := ensure_player(peer_id)
	if p.downed:
		return p
	p.hp = max(0.0, float(p.hp) - amount)
	if p.hp <= 0.0:
		p.downed = true
		player_downed.emit(peer_id)
		log_event("player_downed", {"id": peer_id})
		if all_players_downed():
			end_run("all_downed")
	player_runtime[peer_id] = p
	_sync_players()
	return p


func heal_player(peer_id: int, amount: float = 40.0) -> bool:
	if int(shared_inventory.get("meds", 0)) <= 0:
		return false
	shared_inventory["meds"] = int(shared_inventory["meds"]) - 1
	var p := ensure_player(peer_id)
	p.hp = min(float(p.max_hp), float(p.hp) + amount)
	p.downed = false
	player_runtime[peer_id] = p
	inventory_changed.emit()
	_sync_economy()
	_sync_players()
	return true


func all_players_downed() -> bool:
	if player_runtime.is_empty():
		return false
	for p in player_runtime.values():
		if not p.get("downed", false):
			return false
	return true


func any_player_alive() -> bool:
	for p in player_runtime.values():
		if not p.get("downed", false) and float(p.get("hp", 0)) > 0.0:
			return true
	return player_runtime.is_empty()


func restore_downed_players() -> void:
	for id in player_runtime.keys():
		var p: Dictionary = player_runtime[id]
		if p.get("downed", false):
			p.downed = false
			p.hp = 55.0
			player_runtime[id] = p
			player_restored.emit(int(id))
			log_event("player_restored", {"id": id})
	_sync_players()


func unlock_weapon(id: String) -> void:
	if id in unlocked_weapons:
		return
	unlocked_weapons.append(id)
	weapon_unlocked.emit(id)
	log_event("weapon_unlocked", {"id": id})
	_sync_economy()


func has_weapon(id: String) -> bool:
	return id in unlocked_weapons


func equip_weapon(peer_id: int, weapon_id: String) -> bool:
	if not has_weapon(weapon_id):
		return false
	var p := ensure_player(peer_id)
	p.weapon = weapon_id
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	p.mag = w.mag_size if w and not w.is_melee else 1
	player_runtime[peer_id] = p
	_sync_players()
	return true


func ammo_for(weapon_id: String) -> int:
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	if w == null or w.is_melee or w.ammo_key == "":
		return 999
	return int(shared_inventory.get(w.ammo_key, 0))


func try_fire(peer_id: int) -> Dictionary:
	var p := ensure_player(peer_id)
	if p.downed:
		return {"ok": false, "reason": "downed"}
	var w: WeaponData = Catalog.get_weapon(p.weapon)
	if w == null:
		return {"ok": false, "reason": "no_weapon"}
	if w.is_melee:
		return {"ok": true, "reason": "melee", "weapon": w.id, "pellets": 1}
	var res := CombatResolver.consume_shot(int(p.mag), ammo_for(w.id), w.mag_size)
	if not res.ok:
		return {"ok": false, "reason": res.reason, "weapon": w.id}
	p.mag = res.mag
	player_runtime[peer_id] = p
	return {"ok": true, "reason": "fired", "weapon": w.id, "pellets": w.pellet_count, "mag": p.mag}


func try_reload(peer_id: int) -> Dictionary:
	var p := ensure_player(peer_id)
	var w: WeaponData = Catalog.get_weapon(p.weapon)
	if w == null or w.is_melee:
		return {"ok": false, "reason": "melee"}
	if INFINITE_RESERVE:
		if int(p.mag) >= w.mag_size:
			return {"ok": false, "mag": int(p.mag), "reserve": -1, "reason": "full"}
		p.mag = w.mag_size
		player_runtime[peer_id] = p
		_sync_players()
		return {"ok": true, "mag": int(p.mag), "reserve": -1, "reason": "reloaded"}
	var reserve := ammo_for(w.id)
	var res := CombatResolver.reload_mag(int(p.mag), reserve, w.mag_size)
	if res.ok:
		p.mag = res.mag
		shared_inventory[w.ammo_key] = res.reserve
		player_runtime[peer_id] = p
		inventory_changed.emit()
		_sync_economy()
		_sync_players()
	return res


func start_night() -> void:
	night_active = true
	wave_index = 0
	zombies_alive = 0
	zombies_spawned_total = 0
	last_night_result = ""
	current_level_key = Progression.level_key(location_id, night_index)
	current_survival_seconds = 0.0
	last_awarded_xp = 0
	_survival_awarded = false
	for id in Net.players.keys():
		var ch: String = str(Net.players[id].get("character", "convict"))
		var p := ensure_player(int(id), ch)
		if p.downed:
			p.downed = false
			p.hp = 55.0
		player_runtime[int(id)] = p
	set_phase(Phase.NIGHT, "night")
	night_started.emit(night_index)
	log_event("night_started", {"n": night_index, "location": location_id})
	_sync_full()


func resolve_night_end() -> String:
	settle_survival()
	night_active = false
	if all_players_downed() and not player_runtime.is_empty():
		last_night_result = "wipe"
		end_run("all_downed")
		night_resolved.emit("wipe")
		return "wipe"
	last_night_result = "advance"
	restore_downed_players()
	search_budget = search_budget_max
	if night_index >= 3:
		pending_location_select = true
		set_phase(Phase.LOCATION_SELECT, "location_select")
	else:
		night_index += 1
		set_phase(Phase.PREP, "prep")
	night_resolved.emit(last_night_result)
	log_event("night_resolved", {"result": last_night_result, "night": night_index})
	_sync_full()
	return last_night_result


func end_run(reason: String) -> void:
	settle_survival()
	game_over_reason = reason
	night_active = false
	set_phase(Phase.GAME_OVER, "game_over")
	log_event("game_over", {"reason": reason})


func add_survival_time(seconds: float) -> void:
	if seconds <= 0.0:
		return
	current_survival_seconds += seconds


func level_survival(key: String = "") -> Dictionary:
	var k := key if key != "" else current_level_key
	if k == "":
		k = Progression.level_key(location_id, night_index)
	return survival_by_level.get(k, Progression.empty_level())


func best_survival_seconds(key: String = "") -> float:
	return float(level_survival(key).get("best_seconds", 0.0))


func settle_survival() -> Dictionary:
	if _survival_awarded:
		return {"ok": false, "reason": "already_awarded", "xp_gained": 0}
	var key := current_level_key
	if key == "":
		key = Progression.level_key(location_id, night_index)
	_survival_awarded = true
	var rec := Progression.apply_run(survival_by_level, key, current_survival_seconds)
	var gained: int = int(rec.get("xp_gained", 0))
	xp_total += gained
	total_survival_seconds += maxf(0.0, current_survival_seconds)
	last_awarded_xp = gained
	log_event("survival_xp", rec)
	progression_changed.emit()
	if not test_mode:
		save_progression()
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		_sync_full()
	return rec


func reset_progression() -> void:
	xp_total = 0
	total_survival_seconds = 0.0
	current_survival_seconds = 0.0
	current_level_key = ""
	last_awarded_xp = 0
	survival_by_level.clear()
	_survival_awarded = false
	progression_changed.emit()


func save_progression(path: String = Progression.SAVE_PATH) -> Error:
	return Progression.save(path, xp_total, total_survival_seconds, survival_by_level)


func load_progression(path: String = Progression.SAVE_PATH) -> void:
	var data := Progression.load_from(path)
	xp_total = int(data.get("xp_total", 0))
	total_survival_seconds = float(data.get("total_seconds", 0.0))
	survival_by_level = data.get("levels", {})
	progression_changed.emit()


func select_location(id: String) -> void:
	if not Catalog.locations.has(id):
		return
	location_id = id
	pending_location_select = false
	_init_barricades_for_location()
	night_index = 1
	location_changed.emit(id)
	set_phase(Phase.PREP, "prep")
	log_event("location_selected", {"id": id})
	_sync_full()


func current_map_id() -> String:
	return location_id


func roll_loot(building_id: String, duration: float) -> Dictionary:
	var b: BuildingData = Catalog.get_building(building_id)
	var loot := {
		"food": 0, "meds": 0, "materials": 0, "misc": 0,
		"ammo_pistol": 0, "ammo_revolver": 0, "ammo_rifle": 0, "ammo_shotgun": 0, "ammo_assault": 0,
		"weapons": [], "survivor": "", "building": building_id, "duration": duration,
	}
	if b == null:
		return loot
	var rolls: int = 2 + int(duration / 15.0) + b.danger_rating
	var weights: Dictionary = b.loot_weights
	var keys: Array = weights.keys()
	for i in range(rolls):
		var pick: String = _weighted_pick(keys, weights)
		match pick:
			"weapon":
				if b.weapon_pool.size() > 0:
					var wid: String = b.weapon_pool[rng.randi_range(0, b.weapon_pool.size() - 1)]
					if wid not in loot.weapons:
						loot.weapons.append(wid)
			"food", "meds", "materials", "misc":
				loot[pick] = int(loot[pick]) + rng.randi_range(1, 3)
			_:
				if loot.has(pick):
					loot[pick] = int(loot[pick]) + rng.randi_range(4, 12)
	if rng.randf() < b.survivor_chance:
		loot.survivor = _pick_unrecruited_survivor()
	return loot


func apply_loot(loot: Dictionary) -> void:
	for k in loot.keys():
		if k in ["weapons", "survivor", "building", "duration"]:
			continue
		if shared_inventory.has(k):
			shared_inventory[k] = int(shared_inventory[k]) + int(loot[k])
	for wid in loot.get("weapons", []):
		unlock_weapon(str(wid))
	var sid: String = str(loot.get("survivor", ""))
	if sid != "":
		recruit_survivor(sid)
	last_loot = loot
	loot_awarded.emit(loot)
	inventory_changed.emit()
	log_event("loot_applied", loot)
	_sync_economy()


func perform_search(building_id: String, duration: float) -> Dictionary:
	duration = clampf(duration, 5.0, 60.0)
	if search_budget < duration:
		duration = search_budget
	if duration <= 0.0:
		return {}
	search_budget = max(0.0, search_budget - duration)
	var loot := roll_loot(building_id, duration)
	apply_loot(loot)
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_search_result", loot, search_budget)
	return loot


@rpc("authority", "call_remote", "reliable")
func _rpc_search_result(loot: Dictionary, budget: float) -> void:
	search_budget = budget
	last_loot = loot
	loot_awarded.emit(loot)


func request_search(building_id: String, duration: float) -> void:
	if multiplayer.has_multiplayer_peer() and not multiplayer.is_server():
		rpc_id(1, "_rpc_request_search", building_id, duration)
	else:
		perform_search(building_id, duration)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_search(building_id: String, duration: float) -> void:
	if multiplayer.is_server():
		perform_search(building_id, duration)


func recruit_survivor(id: String) -> bool:
	for s in survivors:
		if s.get("id", "") == id:
			return false
	var data: SurvivorData = Catalog.survivors.get(id)
	if data == null:
		return false
	survivors.append({
		"id": id,
		"name": data.display_name,
		"hp": data.max_hp,
		"max_hp": data.max_hp,
		"post": "",
		"alive": true,
	})
	last_found_survivor = id
	survivor_recruited.emit(id)
	log_event("survivor_recruited", {"id": id})
	_sync_full()
	return true


func assign_survivor(id: String, post: String) -> bool:
	for i in range(survivors.size()):
		var s: Dictionary = survivors[i]
		if s.id == id and s.get("alive", true):
			s.post = post
			survivors[i] = s
			_sync_full()
			return true
	return false


func damage_survivor(id: String, amount: float) -> void:
	for i in range(survivors.size()):
		var s: Dictionary = survivors[i]
		if s.id == id and s.get("alive", true):
			s.hp = max(0.0, float(s.hp) - amount)
			if s.hp <= 0.0:
				s.alive = false
				s.post = ""
				log_event("survivor_killed", {"id": id})
			survivors[i] = s
			_sync_full()
			return


func _pick_unrecruited_survivor() -> String:
	for id in Catalog.survivors.keys():
		var taken := false
		for s in survivors:
			if s.get("id") == id:
				taken = true
				break
		if not taken:
			return str(id)
	return ""


func _weighted_pick(keys: Array, weights: Dictionary) -> String:
	var total := 0.0
	for k in keys:
		total += float(weights[k])
	var r := rng.randf() * total
	var acc := 0.0
	for k in keys:
		acc += float(weights[k])
		if r <= acc:
			return str(k)
	return str(keys[0]) if keys.size() > 0 else "misc"


func weapon_in_any_loot_table(weapon_id: String) -> bool:
	if weapon_id == "pistol":
		return true
	for b in Catalog.buildings.values():
		if weapon_id in b.weapon_pool:
			return true
	return false


func _emit_all_barricades() -> void:
	for id in barricades.keys():
		var b: Dictionary = _line(str(id))
		var pct := BarricadeSystem.average_pct(b)
		barricade_changed.emit(str(id), float(b.hp), pct, CombatResolver.visual_barricade_state(pct))


func _sync_economy() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_economy", shared_inventory, unlocked_weapons, search_budget)


@rpc("authority", "call_remote", "reliable")
func _rpc_economy(inv: Dictionary, weapons: Array, budget: float) -> void:
	shared_inventory = inv
	unlocked_weapons = weapons
	search_budget = budget
	inventory_changed.emit()
	snapshot_applied.emit()


func _sync_players() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_players", player_runtime)


@rpc("authority", "call_remote", "reliable")
func _rpc_players(rt: Dictionary) -> void:
	player_runtime = rt
	snapshot_applied.emit()


func _sync_full() -> void:
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server():
		rpc("_rpc_full_snapshot", _snapshot())


func _snapshot() -> Dictionary:
	return {
		"phase": phase,
		"night_index": night_index,
		"location_id": location_id,
		"shared_inventory": shared_inventory,
		"unlocked_weapons": unlocked_weapons,
		"barricades": barricades,
		"survivors": survivors,
		"player_runtime": player_runtime,
		"search_budget": search_budget,
		"last_loot": last_loot,
		"last_night_result": last_night_result,
		"game_over_reason": game_over_reason,
		"zombies_alive": zombies_alive,
		"night_active": night_active,
		"xp_total": xp_total,
		"total_survival_seconds": total_survival_seconds,
		"current_survival_seconds": current_survival_seconds,
		"current_level_key": current_level_key,
		"survival_by_level": survival_by_level,
		"last_awarded_xp": last_awarded_xp,
	}


@rpc("authority", "call_remote", "reliable")
func _rpc_full_snapshot(data: Dictionary) -> void:
	_apply_snapshot(data)
	snapshot_applied.emit()


func _apply_snapshot(data: Dictionary) -> void:
	phase = int(data.get("phase", phase))
	night_index = int(data.get("night_index", night_index))
	location_id = str(data.get("location_id", location_id))
	shared_inventory = data.get("shared_inventory", shared_inventory)
	unlocked_weapons = data.get("unlocked_weapons", unlocked_weapons)
	barricades = data.get("barricades", barricades)
	for bid in barricades.keys():
		var line: Dictionary = barricades[bid]
		BarricadeSystem.ensure_sections(line)
		barricades[bid] = line
	survivors = data.get("survivors", survivors)
	player_runtime = data.get("player_runtime", player_runtime)
	search_budget = float(data.get("search_budget", search_budget))
	last_loot = data.get("last_loot", last_loot)
	last_night_result = str(data.get("last_night_result", last_night_result))
	game_over_reason = str(data.get("game_over_reason", game_over_reason))
	zombies_alive = int(data.get("zombies_alive", zombies_alive))
	night_active = bool(data.get("night_active", night_active))
	xp_total = int(data.get("xp_total", xp_total))
	total_survival_seconds = float(data.get("total_seconds", data.get("total_survival_seconds", total_survival_seconds)))
	current_survival_seconds = float(data.get("current_survival_seconds", current_survival_seconds))
	current_level_key = str(data.get("current_level_key", current_level_key))
	survival_by_level = data.get("survival_by_level", survival_by_level)
	last_awarded_xp = int(data.get("last_awarded_xp", last_awarded_xp))
	inventory_changed.emit()
	progression_changed.emit()
	_emit_all_barricades()


func begin_scavenge() -> void:
	set_phase(Phase.SCAVENGE, "scavenge")


func begin_prep() -> void:
	set_phase(Phase.PREP, "prep")
