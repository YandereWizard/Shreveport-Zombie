extends Node

signal phase_changed(phase: String)
signal inventory_changed
signal barricade_changed(id: String, hp: float, pct: float, visual: String)
signal night_started(n: int)
signal night_survived_started(n: int)
signal night_resolved(result: String)
signal player_downed(peer_id: int)
signal player_restored(peer_id: int)
signal loot_awarded(loot: Dictionary)
signal search_result_ready(result: Dictionary)
signal daylight_changed(hours: int)
signal survivor_recruited(id: String)
signal location_changed(id: String)
signal weapon_unlocked(id: String)
signal weapon_upgraded(weapon_id: String, path: String, tier: int)
signal snapshot_applied
signal progression_changed
signal weapon_upgrades_changed(weapon_id: String)
signal relocation_unlocked
signal day_plan_changed
signal day_recap_ready(recap: Dictionary)
signal trap_inventory_changed
signal trap_selection_changed
signal traps_changed
signal trap_triggered(cell: int, type_id: String, zombie_name: String)
signal survivor_setup_changed

enum Phase { MENU, LOBBY, NIGHT, PREP, SCAVENGE, DAY_RECAP, LOCATION_SELECT, GAME_OVER, SURVIVOR_SETUP }

var phase: int = Phase.MENU
var night_index: int = 1
var location_id: String = "residential"
var test_mode: bool = false
var rng := RandomNumberGenerator.new()

var shared_inventory: Dictionary = {}
const STARTER_WEAPONS: Array = ["pistol", "hunting_rifle", "baseball_bat", "revolver", "shotgun", "mp5", "uzi", "chainsaw", "crossbow", "luger_p08", "mosin_nagant", "double_barrel", "grenade"]
var unlocked_weapons: Array = STARTER_WEAPONS.duplicate()
## Career purchases for ID-list trees (crossbow): weapon_id -> Array of upgrade ids.
var weapon_upgrades: Dictionary = {}
var barricades: Dictionary = {}
var survivors: Array = []
var player_runtime: Dictionary = {}
const DAYLIGHT_HOURS_MAX := 12
const SUPPLIES_REQUIRED_TO_MOVE := 100
const WALL_REPAIR_HOUR_COST := 1
const WALL_REPAIR_HP := 25.0
const DEFAULT_SURVIVOR_CHANCE := 0.18
const DEFAULT_GUN_CHANCE := 0.18
const DEFAULT_TRAP_CHANCE := 0.32
## Players and rescued survivors die on any positive hit. No health pool, no soak.
const HUMAN_ONE_HIT_KILL := true
const RELOCATION_READY_MESSAGE := "Next Location Unlocked — Route to Next Shreveport Sector Ready (Coming Soon)"
const LOOT_META_KEYS := [
	"weapons", "survivor", "building", "duration", "ok", "reason", "hours_spent",
	"gun", "gun_name", "survivor_name", "building_name", "daylight_remaining",
	"loot_hint", "building_type", "searched", "supplies_found", "supplies", "hour_cost",
	"traps", "trap_found", "trap_name", "trap_count", "grenade_kit",
]

var search_budget: float = 12.0
var search_budget_max: float = 12.0
var daylight_hours: int = DAYLIGHT_HOURS_MAX
var daylight_hours_max: int = DAYLIGHT_HOURS_MAX
var supplies: int = 0
var supplies_required_to_move: int = SUPPLIES_REQUIRED_TO_MOVE
var searched_buildings: Dictionary = {}
var last_search_result: Dictionary = {}
var planned_buildings: Array = []
var planned_repair_hours: int = 0
var last_day_recap: Dictionary = {}
var recap_pending: bool = false
var trap_inventory: Dictionary = {}
var selected_trap: String = ""
var placed_traps: Dictionary = {}
var next_trap_uid: int = 1
var last_plan_error: String = ""
var next_location_ready: bool = false
var relocation_confirmed: bool = false
var last_loot: Dictionary = {}
var last_found_survivor: String = ""
var last_night_result: String = ""
var game_over_reason: String = ""
var wave_index: int = 0
var zombies_alive: int = 0
var zombies_spawned_total: int = 0
var night_active: bool = false
var night_survived_pending: bool = false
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
## Career weapon-tree ranks keyed by weapon id (control/spray, artillery/snail, …).
var weapon_tree_ranks: Dictionary = {}
var purchased_upgrades: Dictionary = {}
var grenade_upgrades: Dictionary = {"payload": 0, "fuse": 0, "throw": 0}
const GRENADE_STARTER_RESERVE := 3
const GRENADE_UPGRADE_MAX := 2
const GRENADE_BRANCHES: Array = ["payload", "fuse", "throw"]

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
		"supplies": 0,
		"ammo_pistol": 36,
		"ammo_revolver": 0,
		"ammo_rifle": 0,
		"ammo_shotgun": 0,
		"ammo_assault": 0,
		"ammo_bolt": 8,
		"ammo_grenade": GRENADE_STARTER_RESERVE,
	}
	grenade_upgrades = {"payload": 0, "fuse": 0, "throw": 0}
	unlocked_weapons = STARTER_WEAPONS.duplicate()
	weapon_upgrades.clear()
	survivors.clear()
	last_loot.clear()
	last_search_result.clear()
	last_found_survivor = ""
	last_night_result = ""
	game_over_reason = ""
	searched_buildings.clear()
	supplies = 0
	supplies_required_to_move = SUPPLIES_REQUIRED_TO_MOVE
	next_location_ready = false
	relocation_confirmed = false
	last_day_recap.clear()
	recap_pending = false
	trap_inventory = TrapSystem.starter_inventory()
	selected_trap = ""
	placed_traps.clear()
	next_trap_uid = 1
	reset_daylight()
	_init_barricades_for_location()
	player_runtime.clear()
	zombies_alive = 0
	zombies_spawned_total = 0
	wave_index = 0
	night_active = false
	night_survived_pending = false
	inventory_changed.emit()
	trap_inventory_changed.emit()
	traps_changed.emit()
	trap_selection_changed.emit()


func seed_rng(p_seed: int) -> void:
	seed_value = p_seed
	rng.seed = p_seed


func log_event(name: String, data: Dictionary = {}) -> void:
	events.append({"e": name, "d": data, "t": Time.get_ticks_msec()})


func set_phase(p: int, name: String) -> void:
	phase = p
	phase_changed.emit(name)
	if Net.is_server(self):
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
	if not Net.has_peer(self) or Net.is_server(self) or test_mode:
		return _apply_barricade_damage(id, amount, -1)
	rpc_id(1, "_rpc_request_section_damage", id, -1, amount)
	return {}


func damage_barricade_section(id: String, index: int, amount: float) -> Dictionary:
	if not Net.has_peer(self) or Net.is_server(self) or test_mode:
		return _apply_barricade_damage(id, amount, index)
	rpc_id(1, "_rpc_request_section_damage", id, index, amount)
	return {}


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_barricade_damage(id: String, amount: float) -> void:
	if Net.is_server(self):
		_apply_barricade_damage(id, amount, -1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_section_damage(id: String, index: int, amount: float) -> void:
	if Net.is_server(self):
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
	if Net.is_server(self):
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
	if Net.is_server(self):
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
	if Net.is_server(self):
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
	if amount <= 0.0:
		return p
	if HUMAN_ONE_HIT_KILL:
		p.hp = 0.0
	else:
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
			p.hp = float(p.get("max_hp", 100.0))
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


func _refill_mag_after_upgrade(weapon_id: String) -> void:
	var live: WeaponData = resolved_weapon(weapon_id)
	if live == null or live.is_melee:
		return
	for pid in player_runtime.keys():
		var p: Dictionary = player_runtime[pid]
		if str(p.get("weapon", "")) != weapon_id:
			continue
		p.mag = live.mag_size
		player_runtime[pid] = p
	_sync_players()


func equip_weapon(peer_id: int, weapon_id: String) -> bool:
	if not has_weapon(weapon_id):
		return false
	var p := ensure_player(peer_id)
	p.weapon = weapon_id
	var w: WeaponData = effective_weapon(weapon_id)
	p.mag = w.mag_size if w and not w.is_melee else 1
	player_runtime[peer_id] = p
	_sync_players()
	return true


func weapon_ranks(weapon_id: String) -> Dictionary:
	return WeaponUpgrades.normalize_ranks(weapon_tree_ranks.get(weapon_id, {}), weapon_id)


func effective_weapon(weapon_id: String) -> WeaponData:
	if WeaponProgression.has_tree(weapon_id):
		return WeaponProgression.apply(weapon_id, purchased_upgrades)
	return Catalog.get_weapon(weapon_id)


func buy_weapon_upgrade(weapon_id: String, path_or_id: String) -> Dictionary:
	if not has_weapon(weapon_id):
		return {"ok": false, "reason": "locked"}
	if WeaponUpgrades.has_tree(weapon_id):
		var gate := WeaponUpgrades.can_buy(weapon_id, path_or_id, weapon_ranks(weapon_id), xp_total)
		if not gate.get("ok", false):
			if str(gate.get("reason", "")) == "not_enough_xp":
				gate["reason"] = "xp"
			return gate
		var cost := int(gate.get("cost", 0))
		xp_total = maxi(0, xp_total - cost)
		weapon_tree_ranks[weapon_id] = WeaponUpgrades.apply_purchase(weapon_ranks(weapon_id), path_or_id, weapon_id)
		weapon_upgraded.emit(weapon_id, path_or_id, int(weapon_ranks(weapon_id).get(path_or_id, 0)))
		for pid in player_runtime.keys():
			var p: Dictionary = player_runtime[pid]
			if str(p.get("weapon", "")) != weapon_id:
				continue
			var w: WeaponData = effective_weapon(weapon_id)
			if w and not w.is_melee and int(p.get("mag", 0)) > w.mag_size:
				p.mag = w.mag_size
				player_runtime[pid] = p
		weapon_upgrades_changed.emit(weapon_id)
		progression_changed.emit()
		if not test_mode:
			save_progression()
		_sync_full()
		var new_rank := int(weapon_ranks(weapon_id).get(path_or_id, 0))
		return {
			"ok": true,
			"reason": "bought",
			"weapon": weapon_id,
			"path": path_or_id,
			"cost": cost,
			"ranks": weapon_ranks(weapon_id),
			"tier": new_rank,
			"xp_total": xp_total,
		}
	var owned := purchased_upgrades_for(weapon_id)
	var listed := WeaponUpgrades.can_purchase(weapon_id, path_or_id, owned, xp_total)
	if not bool(listed.get("ok", false)):
		return listed
	var listed_cost := int(listed.get("cost", 0))
	xp_total = maxi(0, xp_total - listed_cost)
	owned.append(path_or_id)
	weapon_upgrades[weapon_id] = owned
	weapon_upgrades_changed.emit(weapon_id)
	progression_changed.emit()
	inventory_changed.emit()
	log_event("weapon_upgrade", {"weapon": weapon_id, "id": path_or_id, "cost": listed_cost})
	if not test_mode:
		save_progression()
	_sync_full()
	return {"ok": true, "reason": "bought", "cost": listed_cost, "xp_total": xp_total}


func request_buy_weapon_upgrade(weapon_id: String, path: String) -> Dictionary:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_buy_weapon_upgrade", weapon_id, path)
		return {"ok": true, "reason": "requested"}
	return buy_weapon_upgrade(weapon_id, path)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_buy_weapon_upgrade(weapon_id: String, path: String) -> void:
	if Net.is_server(self):
		buy_weapon_upgrade(weapon_id, path)


func ammo_for(weapon_id: String) -> int:
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	if w == null or w.is_melee or w.ammo_key == "":
		return 999
	return int(shared_inventory.get(w.ammo_key, 0))


func try_fire(peer_id: int) -> Dictionary:
	var p := ensure_player(peer_id)
	if p.downed:
		return {"ok": false, "reason": "downed"}
	var w: WeaponData = effective_weapon(p.weapon)
	if w == null:
		return {"ok": false, "reason": "no_weapon"}
	if w.is_melee:
		return {"ok": true, "reason": "melee", "weapon": w.id, "pellets": 1, "spent": 1}
	var shells := 1
	if "shells_per_shot" in w:
		shells = maxi(int(w.shells_per_shot), 1)
	var res := CombatResolver.consume_shot(int(p.mag), ammo_for(w.id), w.mag_size, shells)
	if not res.ok:
		return {"ok": false, "reason": res.reason, "weapon": w.id, "spent": 0}
	p.mag = res.mag
	player_runtime[peer_id] = p
	var spent: int = int(res.get("spent", 1))
	var pellets: int = WeaponProgression.pellets_for_shot(w, spent)
	return {
		"ok": true,
		"reason": "fired",
		"weapon": w.id,
		"pellets": pellets,
		"spent": spent,
		"mag": p.mag,
	}


func resolved_weapon(weapon_or_peer = "") -> WeaponData:
	if weapon_or_peer is int:
		var pid := int(weapon_or_peer)
		var weapon_id := "pistol"
		if pid >= 0:
			weapon_id = str(ensure_player(pid).get("weapon", "pistol"))
		return effective_weapon(weapon_id)
	if str(weapon_or_peer) != "":
		return effective_weapon(str(weapon_or_peer))
	return effective_weapon("pistol")


func weapon_data(weapon_id: String) -> WeaponData:
	return effective_weapon(weapon_id)


func resolved_weapon_data(weapon_id: String) -> WeaponData:
	return WeaponProgression.apply(weapon_id, purchased_upgrades)


func owned_upgrades(weapon_id: String) -> PackedStringArray:
	return WeaponProgression.owned_for(weapon_id, purchased_upgrades)


func has_upgrade(weapon_id: String, node_id: String) -> bool:
	return node_id in owned_upgrades(weapon_id)


func purchase_upgrade(weapon_id: String, node_id: String) -> Dictionary:
	var check := WeaponProgression.can_buy(weapon_id, node_id, purchased_upgrades, xp_total)
	if not bool(check.get("ok", false)):
		return check
	var cost := int(check.get("cost", 0))
	xp_total = maxi(0, xp_total - cost)
	var raw = purchased_upgrades.get(weapon_id, null)
	var owned: Array = []
	if raw is PackedStringArray:
		for v in raw:
			owned.append(str(v))
	elif raw is Array:
		for v in raw:
			owned.append(str(v))
	if node_id not in owned:
		owned.append(node_id)
	purchased_upgrades[weapon_id] = owned
	log_event("weapon_upgrade", {"weapon": weapon_id, "id": node_id, "xp": xp_total})
	progression_changed.emit()
	weapon_upgrades_changed.emit("")
	_sync_full()
	return {"ok": true, "id": node_id, "xp": xp_total, "cost": cost}


func try_reload(peer_id: int) -> Dictionary:
	var p := ensure_player(peer_id)
	var w: WeaponData = effective_weapon(p.weapon)
	if w == null or w.is_melee:
		return {"ok": false, "reason": "melee"}
	if INFINITE_RESERVE and not w.uses_finite_reserve():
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


func dismiss_day_recap() -> void:
	## Recap is a one-shot daylight modal. Night (and the following day) must
	## not keep recap_pending or the search-results overlay will block looting.
	recap_pending = false


func start_night() -> void:
	dismiss_day_recap()
	night_active = true
	night_survived_pending = false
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
			p.hp = float(p.get("max_hp", 100.0))
		player_runtime[int(id)] = p
	## Downtime placements persist into the night; zombies walk onto them.
	set_phase(Phase.NIGHT, "night")
	night_started.emit(night_index)
	log_event("night_started", {"n": night_index, "location": location_id})
	_sync_full()


func begin_night_survived() -> void:
	## Hold the night-defense scene on a sunrise / "Night Survived" gate.
	## Does not change phase — confirm_night_survived() calls resolve_night_end().
	if all_players_downed() and not player_runtime.is_empty():
		resolve_night_end()
		return
	if night_survived_pending:
		night_survived_started.emit(night_index)
		return
	night_survived_pending = true
	night_active = false
	night_survived_started.emit(night_index)
	log_event("night_survived", {"n": night_index})
	if Net.is_server(self):
		rpc("_rpc_night_survived", night_index)
		_sync_full()


@rpc("authority", "call_remote", "reliable")
func _rpc_night_survived(n: int) -> void:
	night_survived_pending = true
	night_active = false
	night_survived_started.emit(n)


@rpc("any_peer", "call_remote", "reliable")
func request_confirm_night_survived() -> void:
	if not Net.is_server(self):
		return
	confirm_night_survived()


func confirm_night_survived() -> String:
	if not night_survived_pending:
		return last_night_result
	night_survived_pending = false
	if Net.is_server(self) or not Net.has_peer(self):
		return resolve_night_end()
	rpc_id(1, "request_confirm_night_survived")
	return last_night_result


func resolve_night_end() -> String:
	dismiss_day_recap()
	night_survived_pending = false
	settle_survival()
	night_active = false
	if all_players_downed() and not player_runtime.is_empty():
		last_night_result = "wipe"
		end_run("all_downed")
		night_resolved.emit("wipe")
		return "wipe"
	last_night_result = "advance"
	restore_downed_players()
	reset_daylight()
	if night_index >= 3:
		pending_location_select = true
		set_phase(Phase.LOCATION_SELECT, "location_select")
	else:
		night_index += 1
		set_phase(Phase.SCAVENGE, "scavenge")
	night_resolved.emit(last_night_result)
	log_event("night_resolved", {"result": last_night_result, "night": night_index})
	_sync_full()
	return last_night_result


func end_run(reason: String) -> void:
	game_over_reason = reason
	night_active = false
	settle_survival()
	## Snapshot before the phase RPC so clients have game_over_reason when
	## they handle "game_over" (settle_survival is a no-op if XP was already awarded).
	_sync_full()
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
	if Net.is_server(self):
		_sync_full()
	return rec


func reset_progression() -> void:
	xp_total = 0
	total_survival_seconds = 0.0
	current_survival_seconds = 0.0
	current_level_key = ""
	last_awarded_xp = 0
	survival_by_level.clear()
	weapon_tree_ranks.clear()
	weapon_upgrades.clear()
	_survival_awarded = false
	purchased_upgrades.clear()
	progression_changed.emit()
	weapon_upgrades_changed.emit("")


func save_progression(path: String = Progression.SAVE_PATH) -> Error:
	return Progression.save(path, xp_total, total_survival_seconds, survival_by_level, weapon_tree_ranks, weapon_upgrades)


func load_progression(path: String = Progression.SAVE_PATH) -> void:
	var data := Progression.load_from(path)
	xp_total = int(data.get("xp_total", 0))
	total_survival_seconds = float(data.get("total_seconds", 0.0))
	survival_by_level = data.get("levels", {})
	weapon_tree_ranks = data.get("upgrades", {})
	if weapon_tree_ranks == null:
		weapon_tree_ranks = {}
	weapon_upgrades = data.get("listed_upgrades", data.get("weapon_upgrades", {}))
	if weapon_upgrades == null:
		weapon_upgrades = {}
	progression_changed.emit()
	weapon_upgrades_changed.emit("")


func purchased_upgrades_for(weapon_id: String) -> Array:
	var raw = weapon_upgrades.get(weapon_id, [])
	if raw is PackedStringArray:
		var out: Array = []
		for s in raw:
			out.append(str(s))
		return out
	if raw is Array:
		return raw.duplicate()
	return []


func weapon_upgrade_ranks(weapon_id: String) -> Dictionary:
	return weapon_ranks(weapon_id)


func purchase_weapon_upgrade(weapon_id: String, path: String) -> Dictionary:
	return buy_weapon_upgrade(weapon_id, path)


func can_purchase_weapon_upgrade(weapon_id: String, path: String) -> Dictionary:
	return WeaponUpgrades.can_purchase(weapon_id, path, weapon_ranks(weapon_id), xp_total, has_weapon(weapon_id))


func select_location(id: String) -> void:
	if not Catalog.locations.has(id):
		return
	location_id = id
	pending_location_select = false
	_init_barricades_for_location()
	night_index = 1
	searched_buildings.clear()
	reset_daylight()
	location_changed.emit(id)
	set_phase(Phase.SCAVENGE, "scavenge")
	log_event("location_selected", {"id": id})
	_sync_full()


func launch_sandbox(id: String) -> bool:
	## Jump straight into night defense on a sandbox map (Grass Field, etc.).
	if Catalog == null or not Catalog.locations.has(id):
		return false
	reset_run_economy()
	location_id = id
	pending_location_select = false
	night_index = 1
	ensure_player(1, "convict")
	_init_barricades_for_location()
	location_changed.emit(id)
	log_event("sandbox_launched", {"id": id})
	return true


func current_map_id() -> String:
	return location_id


func reset_daylight() -> void:
	daylight_hours_max = DAYLIGHT_HOURS_MAX
	daylight_hours = DAYLIGHT_HOURS_MAX
	search_budget_max = float(DAYLIGHT_HOURS_MAX)
	search_budget = float(daylight_hours)
	_clear_day_plan(false)
	daylight_changed.emit(daylight_hours)
	day_plan_changed.emit()


func daylight_remaining() -> int:
	return daylight_hours


func is_building_searched(building_id: String) -> bool:
	return bool(searched_buildings.get(building_id, false))


func building_hour_cost(building_id: String) -> int:
	var b: BuildingData = Catalog.get_building(building_id)
	if b == null:
		return 1
	return maxi(1, b.hour_cost)


func can_loot_building(building_id: String) -> bool:
	var b: BuildingData = Catalog.get_building(building_id)
	if b == null:
		return false
	if is_building_searched(building_id):
		return false
	return daylight_hours >= maxi(1, b.hour_cost)


func wall_is_full_hp() -> bool:
	if barricades.is_empty():
		return true
	for item in barricades.values():
		var line: Dictionary = item
		BarricadeSystem.ensure_sections(line)
		for s in line.get("sections", []):
			if float(s.get("hp", 0.0)) + 0.01 < float(s.get("max_hp", BarricadeSystem.SECTION_MAX_HP)):
				return false
	return true


func can_repair_wall(hours: int = WALL_REPAIR_HOUR_COST) -> bool:
	return daylight_hours >= hours and hours > 0 and not wall_is_full_hp()


func can_move_to_next_location() -> bool:
	return supplies >= supplies_required_to_move


func planned_building_hours() -> int:
	var total := 0
	for id in planned_buildings:
		total += building_hour_cost(str(id))
	return total


func planned_total_hours() -> int:
	return planned_building_hours() + maxi(0, planned_repair_hours)


func remaining_plan_hours() -> int:
	return maxi(0, daylight_hours - planned_total_hours())


func is_building_planned(building_id: String) -> bool:
	return building_id in planned_buildings


func get_planned_building_ids() -> Array:
	var out: Array = []
	for id in planned_buildings:
		out.append(str(id))
	return out


func wall_missing_hp() -> float:
	var missing := 0.0
	for item in barricades.values():
		var line: Dictionary = item
		BarricadeSystem.ensure_sections(line)
		for s in line.get("sections", []):
			var mx: float = float(s.get("max_hp", BarricadeSystem.SECTION_MAX_HP))
			missing += maxf(0.0, mx - float(s.get("hp", 0.0)))
	return missing


func max_repair_hours_needed() -> int:
	var missing := wall_missing_hp()
	if missing <= 0.05:
		return 0
	return int(ceili(missing / WALL_REPAIR_HP))


func projected_repair_hp(hours: int = -1) -> float:
	var h: int = planned_repair_hours if hours < 0 else hours
	return minf(float(maxi(0, h)) * WALL_REPAIR_HP, wall_missing_hp())


func can_plan_building(building_id: String) -> bool:
	last_plan_error = ""
	var b: BuildingData = Catalog.get_building(building_id)
	if b == null:
		last_plan_error = "Unknown building."
		return false
	if recap_pending:
		last_plan_error = "Day already confirmed."
		return false
	if is_building_searched(building_id):
		last_plan_error = "Already searched — depleted."
		return false
	if is_building_planned(building_id):
		return true
	var cost: int = maxi(1, b.hour_cost)
	if remaining_plan_hours() < cost:
		last_plan_error = "Need %dh — only %dh of daylight left in the plan." % [cost, remaining_plan_hours()]
		return false
	return true


func plan_reject_reason(building_id: String) -> String:
	can_plan_building(building_id)
	return last_plan_error


func _clamp_planned_repairs() -> void:
	var cap: int = mini(remaining_plan_hours() + planned_repair_hours, max_repair_hours_needed())
	planned_repair_hours = clampi(planned_repair_hours, 0, maxi(0, cap))


func _clear_day_plan(sync: bool = true) -> void:
	planned_buildings.clear()
	planned_repair_hours = 0
	last_plan_error = ""
	if sync:
		day_plan_changed.emit()
		_sync_full()


func plan_building(building_id: String) -> bool:
	if is_building_planned(building_id):
		return true
	if not can_plan_building(building_id):
		return false
	planned_buildings.append(building_id)
	_clamp_planned_repairs()
	log_event("day_plan_building", {"id": building_id, "planned": planned_total_hours()})
	day_plan_changed.emit()
	_sync_full()
	return true


func unplan_building(building_id: String) -> bool:
	if not is_building_planned(building_id):
		return false
	planned_buildings.erase(building_id)
	log_event("day_unplan_building", {"id": building_id, "planned": planned_total_hours()})
	day_plan_changed.emit()
	_sync_full()
	return true


func toggle_plan_building(building_id: String) -> bool:
	if is_building_planned(building_id):
		return unplan_building(building_id)
	return plan_building(building_id)


func clear_day_plan() -> void:
	_clear_day_plan(true)


func set_planned_repair_hours(hours: int) -> int:
	var building_h := planned_building_hours()
	var room := maxi(0, daylight_hours - building_h)
	var cap := mini(room, max_repair_hours_needed())
	planned_repair_hours = clampi(hours, 0, cap)
	day_plan_changed.emit()
	_sync_full()
	return planned_repair_hours


func add_planned_repair_hours(delta: int) -> int:
	return set_planned_repair_hours(planned_repair_hours + delta)


func can_plan_repair_hour() -> bool:
	return remaining_plan_hours() > 0 and planned_repair_hours < max_repair_hours_needed()


func can_confirm_day_plan() -> bool:
	return not recap_pending and (planned_buildings.size() > 0 or planned_repair_hours > 0)


func request_plan_building(building_id: String) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_plan_building", building_id)
	else:
		plan_building(building_id)


func request_unplan_building(building_id: String) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_unplan_building", building_id)
	else:
		unplan_building(building_id)


func request_toggle_plan_building(building_id: String) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_toggle_plan_building", building_id)
	else:
		toggle_plan_building(building_id)


func request_clear_day_plan() -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_clear_day_plan")
	else:
		clear_day_plan()


func request_set_planned_repair_hours(hours: int) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_set_repair_hours", hours)
	else:
		set_planned_repair_hours(hours)


func request_confirm_day_plan() -> Dictionary:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_confirm_day_plan")
		return {"ok": false, "reason": "pending_host"}
	return confirm_day_plan()


func request_continue_from_recap() -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_continue_recap")
	else:
		continue_from_recap()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_plan_building(building_id: String) -> void:
	if Net.is_server(self):
		plan_building(building_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_unplan_building(building_id: String) -> void:
	if Net.is_server(self):
		unplan_building(building_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_toggle_plan_building(building_id: String) -> void:
	if Net.is_server(self):
		toggle_plan_building(building_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_clear_day_plan() -> void:
	if Net.is_server(self):
		clear_day_plan()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_set_repair_hours(hours: int) -> void:
	if Net.is_server(self):
		set_planned_repair_hours(hours)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_confirm_day_plan() -> void:
	if Net.is_server(self):
		confirm_day_plan()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_continue_recap() -> void:
	if Net.is_server(self):
		continue_from_recap()


func confirm_day_plan() -> Dictionary:
	if recap_pending and not last_day_recap.is_empty():
		return last_day_recap
	var building_ids: Array = get_planned_building_ids()
	var repair_h: int = planned_repair_hours
	var searches: Array = []
	var survivor_rows: Array = []
	var weapon_rows: Array = []
	var trap_rows: Array = []
	var supplies_before: int = supplies
	var names: Array = []
	for bid in building_ids:
		var loot: Dictionary = loot_building(str(bid))
		searches.append(loot)
		var bname: String = str(loot.get("building_name", bid))
		names.append(bname)
		var sid: String = str(loot.get("survivor", ""))
		if sid != "":
			survivor_rows.append({
				"id": sid,
				"name": str(loot.get("survivor_name", sid)),
			})
		var gun: String = str(loot.get("gun", ""))
		if gun != "":
			weapon_rows.append({
				"id": gun,
				"name": str(loot.get("gun_name", gun)),
			})
		for wid in loot.get("weapons", []):
			var w := str(wid)
			if w == gun:
				continue
			var already := false
			for row in weapon_rows:
				if str(row.get("id", "")) == w:
					already = true
					break
			if not already:
				var wd: WeaponData = Catalog.get_weapon(w)
				weapon_rows.append({"id": w, "name": wd.display_name if wd else w})
		_merge_trap_rows(trap_rows, loot)
	var repair: Dictionary = {}
	if repair_h > 0:
		repair = repair_wall_hour(repair_h)
	var hp_restored: float = float(repair.get("hp_restored", 0.0))
	var wall_parts: Array = []
	for id in barricades.keys():
		var bid := str(id)
		wall_parts.append("%s %d%% [%s]" % [bid, int(barricade_pct(bid)), barricade_visual(bid)])
	var recap := {
		"ok": true,
		"reason": "confirmed",
		"buildings": searches,
		"buildings_searched": names,
		"building_count": names.size(),
		"supplies_gained": supplies - supplies_before,
		"supplies_total": supplies,
		"supplies_required": supplies_required_to_move,
		"survivors": survivor_rows,
		"survivor_count": survivor_rows.size(),
		"weapons": weapon_rows,
		"weapon_count": weapon_rows.size(),
		"traps": trap_rows,
		"trap_count": _trap_row_total(trap_rows),
		"repair_hours": int(repair.get("hours_spent", 0)) if repair.get("ok", false) else 0,
		"hp_restored": hp_restored,
		"barricade_status": "  •  ".join(wall_parts) if wall_parts.size() > 0 else "Barricade —",
		"daylight_remaining": daylight_hours,
		"empty": building_ids.is_empty() and repair_h <= 0,
	}
	_clear_day_plan(false)
	last_day_recap = recap
	last_search_result = recap
	recap_pending = true
	set_phase(Phase.DAY_RECAP, "day_recap")
	day_recap_ready.emit(recap)
	day_plan_changed.emit()
	log_event("day_plan_confirmed", recap)
	_sync_full()
	return recap


func continue_from_recap() -> void:
	dismiss_day_recap()
	apply_survivor_setup_defaults()
	set_phase(Phase.SURVIVOR_SETUP, "survivor_setup")
	log_event("day_recap_continue", {"night": night_index, "setup": true, "survivors": alive_survivor_count()})
	_sync_full()


func request_equip_player_weapon(weapon_id: String, peer_id: int = -1) -> bool:
	var pid := peer_id if peer_id > 0 else (Net.local_id() if Net.has_peer(self) else 1)
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_equip_player_weapon", weapon_id)
		return true
	return equip_weapon(pid, weapon_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_equip_player_weapon(weapon_id: String) -> void:
	if not Net.is_server(self):
		return
	var sender := 0
	var mp := Net.api(self)
	if mp:
		sender = mp.get_remote_sender_id()
	if sender <= 0:
		sender = 1
	equip_weapon(sender, weapon_id)


func start_night_from_setup() -> void:
	dismiss_day_recap()
	apply_survivor_setup_defaults()
	set_phase(Phase.NIGHT, "night")
	log_event("survivor_setup_confirmed", {"count": alive_survivor_count()})
	_sync_full()


func request_start_night_from_setup() -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_start_from_setup")
	else:
		start_night_from_setup()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_start_from_setup() -> void:
	if Net.is_server(self):
		start_night_from_setup()


func roll_loot(building_id: String, duration: float) -> Dictionary:
	var b: BuildingData = Catalog.get_building(building_id)
	var loot := {
		"food": 0, "meds": 0, "materials": 0, "misc": 0,
		"ammo_pistol": 0, "ammo_revolver": 0, "ammo_rifle": 0, "ammo_shotgun": 0, "ammo_assault": 0,
		"ammo_grenade": 3, "grenade_kit": 0,
		"weapons": [], "survivor": "", "building": building_id, "duration": duration,
		"supplies": 0, "gun": "", "ok": true,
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


func roll_daytime_loot(building_id: String, force: Dictionary = {}) -> Dictionary:
	var b: BuildingData = Catalog.get_building(building_id)
	var hours: int = building_hour_cost(building_id)
	var loot := {
		"ok": true,
		"reason": "ok",
		"building": building_id,
		"building_name": b.display_name if b else building_id,
		"building_type": b.building_type if b else "Building",
		"loot_hint": b.loot_hint if b else "Supplies",
		"hours_spent": hours,
		"duration": float(hours),
		"supplies": 0,
		"supplies_found": 0,
		"food": 0, "meds": 0, "materials": 0, "misc": 0,
		"ammo_pistol": 0, "ammo_revolver": 0, "ammo_rifle": 0, "ammo_shotgun": 0, "ammo_assault": 0,
		"ammo_grenade": 0, "grenade_kit": 0,
		"weapons": [],
		"survivor": "",
		"survivor_name": "",
		"gun": "",
		"gun_name": "",
		"searched": true,
		"daylight_remaining": daylight_hours,
		"bear_trap": 0,
		"barbed_wire": 0,
		"landmine": 0,
		"traps": [],
		"trap_found": "",
		"trap_name": "",
	}
	if b == null:
		loot.ok = false
		loot.reason = "unknown_building"
		return loot
	var smin: int = b.supplies_min if b.supplies_min > 0 else hours * 4
	var smax: int = b.supplies_max if b.supplies_max > 0 else hours * 8
	if smax < smin:
		smax = smin
	var supplies_found: int
	if force.has("supplies"):
		supplies_found = int(force.get("supplies", smin))
	else:
		supplies_found = rng.randi_range(smin, smax)
	loot.supplies = supplies_found
	loot.supplies_found = supplies_found
	loot.food = rng.randi_range(0, hours)
	loot.materials = rng.randi_range(0, hours)
	if rng.randf() < 0.28:
		loot.meds = 1
	var survivor_roll := float(force.get("survivor_roll", rng.randf()))
	var gun_roll := float(force.get("gun_roll", rng.randf()))
	var survivor_chance := b.survivor_chance if b.survivor_chance > 0.0 else DEFAULT_SURVIVOR_CHANCE
	var gun_chance := b.gun_chance if b.gun_chance > 0.0 else DEFAULT_GUN_CHANCE
	if survivor_roll < survivor_chance:
		loot.survivor = _pick_unrecruited_survivor()
		if loot.survivor != "":
			var sd: SurvivorData = Catalog.survivors.get(loot.survivor)
			loot.survivor_name = sd.display_name if sd else str(loot.survivor)
	if gun_roll < gun_chance:
		var wid: String = str(force.get("gun_id", _pick_unowned_run_weapon()))
		if wid != "":
			loot.gun = wid
			var wd: WeaponData = Catalog.get_weapon(wid)
			loot.gun_name = wd.display_name if wd else wid
			if wid not in loot.weapons:
				loot.weapons.append(wid)
	_roll_trap_into_loot(loot, b, force)
	_roll_grenades_into_loot(loot, b, force)
	return loot


func apply_loot(loot: Dictionary) -> void:
	for k in loot.keys():
		if str(k) in LOOT_META_KEYS:
			continue
		if shared_inventory.has(k):
			shared_inventory[k] = int(shared_inventory[k]) + int(loot[k])
	var found_supplies: int = int(loot.get("supplies", loot.get("supplies_found", 0)))
	if found_supplies != 0:
		supplies = maxi(0, supplies + found_supplies)
		shared_inventory["supplies"] = supplies
	for wid in loot.get("weapons", []):
		unlock_weapon(str(wid))
	var gun_id: String = str(loot.get("gun", ""))
	if gun_id != "":
		unlock_weapon(gun_id)
	for tid in TrapSystem.type_ids():
		add_traps(str(tid), int(loot.get(tid, 0)))
	var kits := int(loot.get("grenade_kit", 0))
	for _i in range(maxi(kits, 0)):
		apply_grenade_upgrade("")
	var sid: String = str(loot.get("survivor", ""))
	if sid != "":
		recruit_survivor(sid)
	last_loot = loot
	last_search_result = loot
	loot_awarded.emit(loot)
	inventory_changed.emit()
	log_event("loot_applied", loot)
	_sync_economy()


func loot_building(building_id: String, force: Dictionary = {}) -> Dictionary:
	var b: BuildingData = Catalog.get_building(building_id)
	if b == null:
		return {"ok": false, "reason": "unknown_building", "building": building_id, "supplies": 0, "survivor": "", "gun": ""}
	var hours: int = maxi(1, b.hour_cost)
	if is_building_searched(building_id):
		return {
			"ok": false, "reason": "searched", "building": building_id, "building_name": b.display_name,
			"hours_spent": 0, "supplies": 0, "survivor": "", "gun": "", "daylight_remaining": daylight_hours,
		}
	if daylight_hours < hours:
		return {
			"ok": false, "reason": "no_daylight", "building": building_id, "building_name": b.display_name,
			"hours_spent": 0, "supplies": 0, "survivor": "", "gun": "",
			"hour_cost": hours, "daylight_remaining": daylight_hours,
		}
	daylight_hours -= hours
	search_budget = max(0.0, search_budget - float(hours))
	searched_buildings[building_id] = true
	var loot := roll_daytime_loot(building_id, force)
	loot.ok = true
	loot.reason = "ok"
	loot.hours_spent = hours
	loot.daylight_remaining = daylight_hours
	loot.searched = true
	apply_loot(loot)
	daylight_changed.emit(daylight_hours)
	search_result_ready.emit(loot)
	if Net.is_server(self):
		rpc("_rpc_search_result", loot, search_budget)
		_sync_full()
	return loot


func perform_search(building_id: String, duration: float = -1.0) -> Dictionary:
	var force: Dictionary = {}
	if duration >= 1.0 and duration <= 3.0:
		force["hours"] = int(duration)
	return loot_building(building_id, force)


@rpc("authority", "call_remote", "reliable")
func _rpc_search_result(loot: Dictionary, budget: float) -> void:
	search_budget = budget
	last_loot = loot
	last_search_result = loot
	daylight_hours = int(loot.get("daylight_remaining", daylight_hours))
	var bid: String = str(loot.get("building", ""))
	if bid != "" and bool(loot.get("ok", true)):
		searched_buildings[bid] = true
	loot_awarded.emit(loot)
	search_result_ready.emit(loot)
	daylight_changed.emit(daylight_hours)


func request_search(building_id: String, duration: float = -1.0) -> void:
	request_loot_building(building_id)


func request_loot_building(building_id: String) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_search", building_id, -1.0)
	else:
		loot_building(building_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_search(building_id: String, duration: float) -> void:
	if Net.is_server(self):
		loot_building(building_id)


func repair_wall_hour(hours: int = WALL_REPAIR_HOUR_COST) -> Dictionary:
	hours = maxi(1, hours)
	if daylight_hours < hours:
		return {"ok": false, "reason": "no_daylight", "hours_spent": 0, "daylight_remaining": daylight_hours}
	if wall_is_full_hp():
		return {"ok": false, "reason": "wall_full", "hours_spent": 0, "daylight_remaining": daylight_hours}
	daylight_hours -= hours
	search_budget = max(0.0, search_budget - float(hours))
	var heal: float = float(hours) * WALL_REPAIR_HP
	for bid in barricades.keys():
		var line: Dictionary = _line(str(bid))
		BarricadeSystem.repair_line(line, heal)
		barricades[bid] = line
		var pct := BarricadeSystem.average_pct(line)
		barricade_changed.emit(str(bid), line.hp, pct, CombatResolver.visual_barricade_state(pct))
		if Net.is_server(self):
			rpc("_rpc_barricade_sync", str(bid), line)
	daylight_changed.emit(daylight_hours)
	log_event("wall_repaired", {"hours": hours, "heal": heal, "daylight": daylight_hours})
	_sync_full()
	return {
		"ok": true,
		"reason": "repaired",
		"hours_spent": hours,
		"hp_restored": heal,
		"daylight_remaining": daylight_hours,
	}


func request_repair_wall(hours: int = WALL_REPAIR_HOUR_COST) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_repair_wall", hours)
	else:
		repair_wall_hour(hours)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_repair_wall(hours: int) -> void:
	if Net.is_server(self):
		repair_wall_hour(hours)


func request_move_to_next_location() -> Dictionary:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_relocate")
		return {"ok": false, "reason": "pending_host"}
	return confirm_relocation()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_relocate() -> void:
	if Net.is_server(self):
		confirm_relocation()


func confirm_relocation() -> Dictionary:
	if not can_move_to_next_location():
		return {
			"ok": false,
			"reason": "insufficient_supplies",
			"supplies": supplies,
			"required": supplies_required_to_move,
			"locked": true,
		}
	next_location_ready = true
	relocation_confirmed = true
	log_event("relocation_unlocked", {"supplies": supplies, "required": supplies_required_to_move})
	relocation_unlocked.emit()
	_sync_full()
	return {
		"ok": true,
		"reason": "ready",
		"message": RELOCATION_READY_MESSAGE,
		"supplies": supplies,
		"required": supplies_required_to_move,
	}


func _pick_unowned_run_weapon() -> String:
	var pool: Array = []
	for id in Catalog.weapons.keys():
		var wid := str(id)
		if wid in unlocked_weapons:
			continue
		pool.append(wid)
	if pool.is_empty():
		return ""
	pool.sort()
	return str(pool[rng.randi_range(0, pool.size() - 1)])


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
		"weapon": _default_survivor_weapon(data),
		"variant": SurvivorRoster.variant_for(id),
		"alive": true,
		"following": true,
	})
	last_found_survivor = id
	survivor_recruited.emit(id)
	log_event("survivor_recruited", {"id": id})
	_sync_full()
	return true


func _default_survivor_weapon(data: SurvivorData) -> String:
	if data and data.weapon_id != "" and has_weapon(data.weapon_id):
		return data.weapon_id
	if has_weapon("pistol"):
		return "pistol"
	if unlocked_weapons.size() > 0:
		return str(unlocked_weapons[0])
	return "pistol"


func alive_survivor_count() -> int:
	var n := 0
	for s in survivors:
		if s.get("alive", true):
			n += 1
	return n


func has_alive_survivors() -> bool:
	return alive_survivor_count() > 0


func apply_survivor_setup_defaults() -> void:
	var idx := 0
	for i in range(survivors.size()):
		var s: Dictionary = survivors[i]
		if not s.get("alive", true):
			continue
		if str(s.get("post", "")) == "":
			s.post = SurvivorPosts.default_slot_id(idx)
		if str(s.get("weapon", "")) == "" or not has_weapon(str(s.get("weapon", ""))):
			s.weapon = _default_survivor_weapon(Catalog.survivors.get(str(s.get("id", ""))))
		if str(s.get("variant", "")) == "":
			s.variant = SurvivorRoster.variant_for(str(s.get("id", "")))
		s.following = str(s.get("post", "")) == ""
		survivors[i] = s
		idx += 1
	survivor_setup_changed.emit()


func assign_survivor(id: String, post: String) -> bool:
	for i in range(survivors.size()):
		var s: Dictionary = survivors[i]
		if s.id == id and s.get("alive", true):
			s.post = post
			s.following = post == ""
			survivors[i] = s
			survivor_setup_changed.emit()
			_sync_full()
			return true
	return false


func assign_survivor_weapon(id: String, weapon_id: String) -> bool:
	if weapon_id != "" and not has_weapon(weapon_id) and weapon_id != "pistol":
		return false
	for i in range(survivors.size()):
		var s: Dictionary = survivors[i]
		if s.id == id and s.get("alive", true):
			s.weapon = weapon_id if weapon_id != "" else _default_survivor_weapon(Catalog.survivors.get(id))
			survivors[i] = s
			survivor_setup_changed.emit()
			_sync_full()
			return true
	return false


func request_assign_survivor(id: String, post: String) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_assign_survivor", id, post)
	else:
		assign_survivor(id, post)


func request_assign_survivor_weapon(id: String, weapon_id: String) -> void:
	if Net.has_peer(self) and not Net.is_server(self):
		rpc_id(1, "_rpc_request_assign_survivor_weapon", id, weapon_id)
	else:
		assign_survivor_weapon(id, weapon_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_assign_survivor(id: String, post: String) -> void:
	if Net.is_server(self):
		assign_survivor(id, post)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_assign_survivor_weapon(id: String, weapon_id: String) -> void:
	if Net.is_server(self):
		assign_survivor_weapon(id, weapon_id)


func damage_survivor(id: String, amount: float) -> void:
	if amount <= 0.0:
		return
	for i in range(survivors.size()):
		var s: Dictionary = survivors[i]
		if s.id == id and s.get("alive", true):
			if HUMAN_ONE_HIT_KILL:
				s.hp = 0.0
			else:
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
	if Net.is_server(self):
		rpc("_rpc_economy", shared_inventory, unlocked_weapons, search_budget, daylight_hours, supplies, searched_buildings, grenade_upgrades)


@rpc("authority", "call_remote", "reliable")
func _rpc_economy(inv: Dictionary, weapons: Array, budget: float, hours: int, p_supplies: int, searched: Dictionary, p_grenade_upgrades: Dictionary = {}) -> void:
	shared_inventory = inv
	unlocked_weapons = weapons
	search_budget = budget
	daylight_hours = hours
	supplies = p_supplies
	searched_buildings = searched
	if p_grenade_upgrades != null and not p_grenade_upgrades.is_empty():
		grenade_upgrades = p_grenade_upgrades
	inventory_changed.emit()
	daylight_changed.emit(daylight_hours)
	snapshot_applied.emit()


func _sync_players() -> void:
	if Net.is_server(self):
		rpc("_rpc_players", player_runtime)


@rpc("authority", "call_remote", "reliable")
func _rpc_players(rt: Dictionary) -> void:
	player_runtime = rt
	snapshot_applied.emit()


func _sync_full() -> void:
	if Net.is_server(self):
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
		"daylight_hours": daylight_hours,
		"daylight_hours_max": daylight_hours_max,
		"supplies": supplies,
		"supplies_required_to_move": supplies_required_to_move,
		"searched_buildings": searched_buildings,
		"last_search_result": last_search_result,
		"planned_buildings": planned_buildings,
		"planned_repair_hours": planned_repair_hours,
		"last_day_recap": last_day_recap,
		"recap_pending": recap_pending,
		"next_location_ready": next_location_ready,
		"relocation_confirmed": relocation_confirmed,
		"last_loot": last_loot,
		"last_night_result": last_night_result,
		"game_over_reason": game_over_reason,
		"zombies_alive": zombies_alive,
		"night_active": night_active,
		"night_survived_pending": night_survived_pending,
		"xp_total": xp_total,
		"total_survival_seconds": total_survival_seconds,
		"current_survival_seconds": current_survival_seconds,
		"current_level_key": current_level_key,
		"survival_by_level": survival_by_level,
		"last_awarded_xp": last_awarded_xp,
		"weapon_upgrade_ranks": weapon_tree_ranks,
		"weapon_upgrades": _merged_upgrade_snapshot(),
		"listed_upgrades": weapon_upgrades,
		"purchased_upgrades": purchased_upgrades,
		"grenade_upgrades": grenade_upgrades,
		"trap_inventory": trap_inventory,
		"placed_traps": placed_traps,
		"next_trap_uid": next_trap_uid,
	}

func _merged_upgrade_snapshot() -> Dictionary:
	var out: Dictionary = weapon_upgrades.duplicate(true)
	for k in weapon_tree_ranks.keys():
		out[k] = weapon_tree_ranks[k]
	for k in purchased_upgrades.keys():
		if not out.has(k):
			out[k] = purchased_upgrades[k]
	return out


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
	weapon_upgrades = data.get("weapon_upgrades", weapon_upgrades)
	if weapon_upgrades == null:
		weapon_upgrades = {}
	barricades = data.get("barricades", barricades)
	for bid in barricades.keys():
		var line: Dictionary = barricades[bid]
		BarricadeSystem.ensure_sections(line)
		barricades[bid] = line
	survivors = data.get("survivors", survivors)
	player_runtime = data.get("player_runtime", player_runtime)
	search_budget = float(data.get("search_budget", search_budget))
	daylight_hours = int(data.get("daylight_hours", daylight_hours))
	daylight_hours_max = int(data.get("daylight_hours_max", daylight_hours_max))
	supplies = int(data.get("supplies", supplies))
	supplies_required_to_move = int(data.get("supplies_required_to_move", supplies_required_to_move))
	searched_buildings = data.get("searched_buildings", searched_buildings)
	last_search_result = data.get("last_search_result", last_search_result)
	planned_buildings = data.get("planned_buildings", planned_buildings)
	if planned_buildings == null:
		planned_buildings = []
	planned_repair_hours = int(data.get("planned_repair_hours", planned_repair_hours))
	last_day_recap = data.get("last_day_recap", last_day_recap)
	if last_day_recap == null:
		last_day_recap = {}
	recap_pending = bool(data.get("recap_pending", recap_pending))
	next_location_ready = bool(data.get("next_location_ready", next_location_ready))
	relocation_confirmed = bool(data.get("relocation_confirmed", relocation_confirmed))
	last_loot = data.get("last_loot", last_loot)
	last_night_result = str(data.get("last_night_result", last_night_result))
	game_over_reason = str(data.get("game_over_reason", game_over_reason))
	zombies_alive = int(data.get("zombies_alive", zombies_alive))
	night_active = bool(data.get("night_active", night_active))
	var survived := bool(data.get("night_survived_pending", night_survived_pending))
	if survived and not night_survived_pending:
		night_survived_pending = true
		night_survived_started.emit(night_index)
	else:
		night_survived_pending = survived
	xp_total = int(data.get("xp_total", xp_total))
	total_survival_seconds = float(data.get("total_seconds", data.get("total_survival_seconds", total_survival_seconds)))
	current_survival_seconds = float(data.get("current_survival_seconds", current_survival_seconds))
	current_level_key = str(data.get("current_level_key", current_level_key))
	survival_by_level = data.get("survival_by_level", survival_by_level)
	last_awarded_xp = int(data.get("last_awarded_xp", last_awarded_xp))
	purchased_upgrades = data.get("purchased_upgrades", purchased_upgrades)
	if purchased_upgrades == null:
		purchased_upgrades = {}
	var gu = data.get("grenade_upgrades", grenade_upgrades)
	if gu is Dictionary:
		grenade_upgrades = gu
	weapon_tree_ranks = data.get("weapon_upgrade_ranks", weapon_tree_ranks)
	if weapon_tree_ranks == null:
		weapon_tree_ranks = {}
	weapon_upgrades = data.get("weapon_upgrades", weapon_upgrades)
	if weapon_upgrades == null:
		weapon_upgrades = {}
	trap_inventory = data.get("trap_inventory", trap_inventory)
	if trap_inventory == null or trap_inventory.is_empty():
		trap_inventory = TrapSystem.starter_inventory()
	placed_traps = data.get("placed_traps", placed_traps)
	if placed_traps == null:
		placed_traps = {}
	next_trap_uid = int(data.get("next_trap_uid", next_trap_uid))
	weapon_upgrades = data.get("weapon_upgrades", weapon_upgrades)
	if weapon_upgrades == null:
		weapon_upgrades = {}
	inventory_changed.emit()
	weapon_upgrades_changed.emit("")
	trap_inventory_changed.emit()
	traps_changed.emit()
	progression_changed.emit()
	daylight_changed.emit(daylight_hours)
	day_plan_changed.emit()
	if recap_pending and not last_day_recap.is_empty():
		day_recap_ready.emit(last_day_recap)
	_emit_all_barricades()


func begin_scavenge() -> void:
	set_phase(Phase.SCAVENGE, "scavenge")


func begin_prep() -> void:
	set_phase(Phase.PREP, "prep")


func trap_count(type_id: String) -> int:
	return int(trap_inventory.get(type_id, 0))


func placed_trap_count() -> int:
	return placed_traps.size()


func is_trap_cell_occupied(cell: int) -> bool:
	return TrapSystem.is_occupied(placed_traps, cell)


func select_trap(type_id: String) -> String:
	if type_id != "" and not can_place_traps_now():
		selected_trap = ""
		trap_selection_changed.emit()
		return selected_trap
	if type_id != "" and not TrapSystem.is_trap_type(type_id):
		return selected_trap
	if type_id == "" or selected_trap == type_id:
		selected_trap = ""
	else:
		selected_trap = type_id
	trap_selection_changed.emit()
	return selected_trap


func add_traps(type_id: String, amount: int) -> void:
	if not TrapSystem.is_trap_type(type_id) or amount == 0:
		return
	trap_inventory[type_id] = maxi(0, trap_count(type_id) + amount)
	trap_inventory_changed.emit()
	inventory_changed.emit()
	_sync_traps()


func clear_placed_traps() -> void:
	placed_traps.clear()
	traps_changed.emit()
	_sync_traps()


func can_place_traps_now() -> bool:
	return phase != Phase.NIGHT and phase != Phase.GAME_OVER


func request_place_trap(cell: int, type_id: String) -> Dictionary:
	if not can_place_traps_now():
		return {"ok": false, "reason": "night"}
	if Net.has_peer(self) and not Net.is_server(self) and not test_mode:
		rpc_id(1, "_rpc_request_place_trap", cell, type_id)
		return {"ok": false, "reason": "pending_host"}
	return place_trap(cell, type_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_place_trap(cell: int, type_id: String) -> void:
	if Net.is_server(self):
		place_trap(cell, type_id)


func place_trap(cell: int, type_id: String) -> Dictionary:
	if not can_place_traps_now():
		return {"ok": false, "reason": "night"}
	var check := TrapSystem.can_place(placed_traps, trap_inventory, type_id, cell)
	if not bool(check.get("ok", false)):
		return check
	trap_inventory[type_id] = trap_count(type_id) - 1
	var rec := TrapSystem.make_record(next_trap_uid, type_id, cell)
	next_trap_uid += 1
	placed_traps[str(cell)] = rec
	log_event("trap_placed", rec)
	trap_inventory_changed.emit()
	inventory_changed.emit()
	traps_changed.emit()
	_sync_traps()
	return {"ok": true, "reason": "placed", "trap": rec, "cell": cell, "type": type_id}


func trigger_trap_on_zombie(cell: int, zombie: Node) -> Dictionary:
	if Net.has_peer(self) and not Net.is_server(self) and not test_mode:
		return {"ok": false, "reason": "client"}
	var rec := TrapSystem.record_at(placed_traps, cell)
	if rec.is_empty():
		return {"ok": false, "reason": "empty"}
	var state := str(rec.get("state", ""))
	if state == TrapSystem.STATE_SPENT:
		return {"ok": false, "reason": "spent"}
	var type_id := str(rec.get("type", ""))
	if zombie == null or not is_instance_valid(zombie):
		return {"ok": false, "reason": "no_zombie"}
	if not bool(zombie.get("alive")):
		return {"ok": false, "reason": "dead"}
	var zid: int = zombie.get_instance_id()
	var touched: Array = rec.get("touched", [])
	match type_id:
		TrapSystem.BEAR_TRAP:
			if state != TrapSystem.STATE_ARMED:
				return {"ok": false, "reason": "already_triggered"}
			if zombie.has_method("apply_snag"):
				zombie.apply_snag(TrapSystem.SNAG_DURATION, TrapSystem.SNAG_DAMAGE)
			rec["state"] = TrapSystem.STATE_TRIGGERED
			rec["durability"] = 0
			placed_traps[str(cell)] = rec
			trap_triggered.emit(cell, type_id, str(zombie.name))
			log_event("trap_triggered", {"type": type_id, "cell": cell})
			_sync_traps()
			traps_changed.emit()
			return {"ok": true, "reason": "snagged", "type": type_id, "cell": cell}
		TrapSystem.BARBED_WIRE:
			if zombie.has_method("apply_slow"):
				zombie.apply_slow(TrapSystem.WIRE_SPEED_MULT, TrapSystem.WIRE_LINGER)
			if zid not in touched:
				touched.append(zid)
				rec["touched"] = touched
				rec["durability"] = int(rec.get("durability", 1)) - 1
				if int(rec["durability"]) <= 0:
					rec["state"] = TrapSystem.STATE_SPENT
					placed_traps.erase(str(cell))
				else:
					placed_traps[str(cell)] = rec
				trap_triggered.emit(cell, type_id, str(zombie.name))
				log_event("trap_triggered", {"type": type_id, "cell": cell, "durability": rec.get("durability", 0)})
				_sync_traps()
				traps_changed.emit()
			return {"ok": true, "reason": "slowed", "type": type_id, "cell": cell, "speed_mult": TrapSystem.WIRE_SPEED_MULT}
		TrapSystem.LANDMINE:
			if state != TrapSystem.STATE_ARMED:
				return {"ok": false, "reason": "spent"}
			_detonate_mine(cell, zombie)
			placed_traps.erase(str(cell))
			trap_triggered.emit(cell, type_id, str(zombie.name))
			log_event("trap_triggered", {"type": type_id, "cell": cell, "exploded": true})
			_sync_traps()
			traps_changed.emit()
			return {"ok": true, "reason": "exploded", "type": type_id, "cell": cell, "cleared": true}
	return {"ok": false, "reason": "unknown_type"}


func grenade_upgrade_level(branch: String) -> int:
	return clampi(int(grenade_upgrades.get(branch, 0)), 0, GRENADE_UPGRADE_MAX)


func apply_grenade_upgrade(branch: String = "") -> bool:
	var pick := branch
	if pick == "" or not GRENADE_BRANCHES.has(pick):
		pick = ""
		for b in GRENADE_BRANCHES:
			if grenade_upgrade_level(str(b)) < GRENADE_UPGRADE_MAX:
				pick = str(b)
				break
	if pick == "" or grenade_upgrade_level(pick) >= GRENADE_UPGRADE_MAX:
		return false
	grenade_upgrades[pick] = grenade_upgrade_level(pick) + 1
	inventory_changed.emit()
	_sync_economy()
	return true


func _roll_grenades_into_loot(loot: Dictionary, b: BuildingData, force: Dictionary) -> void:
	if not loot.has("ammo_grenade"):
		loot["ammo_grenade"] = 0
	if not loot.has("grenade_kit"):
		loot["grenade_kit"] = 0
	if b == null:
		return
	var weights: Dictionary = b.loot_weights
	var ammo_w := float(weights.get("ammo_grenade", 0.0))
	var kit_w := float(weights.get("grenade_kit", 0.0))
	var ammo_roll := float(force.get("grenade_ammo_roll", rng.randf()))
	var kit_roll := float(force.get("grenade_kit_roll", rng.randf()))
	if ammo_w > 0.0 and ammo_roll < clampf(ammo_w * 0.28, 0.18, 0.55):
		loot["ammo_grenade"] = int(loot.get("ammo_grenade", 0)) + rng.randi_range(1, 3)
	if kit_w > 0.0 and kit_roll < clampf(kit_w, 0.12, 0.4):
		loot["grenade_kit"] = int(loot.get("grenade_kit", 0)) + 1


func _detonate_mine(cell: int, _source: Node) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var origin := TrapSystem.cell_center(cell)
	BlastSystem.apply_explosion(
		get_tree(),
		origin,
		TrapSystem.MINE_DAMAGE,
		TrapSystem.MINE_RADIUS,
		260.0,
		true,
		true
	)
	if Net.is_server(self):
		rpc("_rpc_grenade_boom", origin, TrapSystem.MINE_DAMAGE, TrapSystem.MINE_RADIUS, 260.0)


func host_spawn_grenade(origin: Vector2, target: Vector2, weapon_id: String, owner_peer: int, host: Node) -> GrenadeProjectile:
	var w: WeaponData = Catalog.get_weapon(weapon_id)
	if w == null or host == null:
		return null
	var g := GrenadeProjectile.spawn(host, origin, target, w, owner_peer, true)
	if g and Net.is_server(self):
		rpc("_rpc_spawn_grenade", g.grenade_id, origin, target, weapon_id, owner_peer)
	return g


func broadcast_grenade_boom(origin: Vector2, dmg: float, rad: float, knock: float) -> void:
	if Net.is_server(self):
		rpc("_rpc_grenade_boom", origin, dmg, rad, knock)


@rpc("authority", "call_remote", "reliable")
func _rpc_spawn_grenade(gid: int, origin: Vector2, target: Vector2, weapon_id: String, owner_peer: int) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	var host: Node = BlastSystem.combat_host(get_tree())
	if host == null:
		host = get_tree().current_scene
	if host == null:
		return
	GrenadeProjectile.spawn(host, origin, target, Catalog.get_weapon(weapon_id), owner_peer, false, gid)


@rpc("authority", "call_remote", "reliable")
func _rpc_grenade_boom(origin: Vector2, _dmg: float, rad: float, _knock: float) -> void:
	if not is_inside_tree() or get_tree() == null:
		return
	BlastSystem.spawn_feedback(get_tree(), origin, rad, true)


func _sync_traps() -> void:
	if Net.is_server(self):
		rpc("_rpc_traps_sync", placed_traps, trap_inventory, next_trap_uid)


@rpc("authority", "call_remote", "reliable")
func _rpc_traps_sync(placed: Dictionary, inv: Dictionary, uid: int) -> void:
	placed_traps = placed if placed != null else {}
	trap_inventory = inv if inv != null else TrapSystem.starter_inventory()
	next_trap_uid = uid
	traps_changed.emit()
	trap_inventory_changed.emit()
	inventory_changed.emit()
	snapshot_applied.emit()


func _roll_trap_into_loot(loot: Dictionary, b: BuildingData, force: Dictionary) -> void:
	for tid in TrapSystem.type_ids():
		if not loot.has(tid):
			loot[tid] = 0
	if not loot.has("traps"):
		loot["traps"] = []
	var trap_roll := float(force.get("trap_roll", rng.randf()))
	var chance := DEFAULT_TRAP_CHANCE
	if b != null and b.trap_chance > 0.0:
		chance = b.trap_chance
	var forced_id := str(force.get("trap_id", ""))
	var grant := forced_id != "" or trap_roll < chance
	if not grant:
		return
	var tid := forced_id
	if tid == "" or not TrapSystem.is_trap_type(tid):
		tid = _pick_trap_from_building(b)
	if tid == "":
		return
	loot[tid] = int(loot.get(tid, 0)) + 1
	loot["trap_found"] = tid
	loot["trap_name"] = TrapSystem.display_name(tid)
	var traps: Array = loot.get("traps", [])
	traps.append({"id": tid, "name": TrapSystem.display_name(tid), "count": 1})
	loot["traps"] = traps


func _pick_trap_from_building(b: BuildingData) -> String:
	var pool: Array = []
	if b != null and b.trap_pool.size() > 0:
		for id in b.trap_pool:
			if TrapSystem.is_trap_type(str(id)):
				pool.append(str(id))
	if pool.is_empty():
		for id in TrapSystem.type_ids():
			pool.append(str(id))
	return str(pool[rng.randi_range(0, pool.size() - 1)])


func _merge_trap_rows(rows: Array, loot: Dictionary) -> void:
	for tid in TrapSystem.type_ids():
		var n: int = int(loot.get(tid, 0))
		if n <= 0:
			continue
		var found := false
		for row in rows:
			if str(row.get("id", "")) == tid:
				row["count"] = int(row.get("count", 0)) + n
				found = true
				break
		if not found:
			rows.append({"id": tid, "name": TrapSystem.display_name(tid), "count": n})


func _trap_row_total(rows: Array) -> int:
	var total := 0
	for row in rows:
		total += int(row.get("count", 0))
	return total

