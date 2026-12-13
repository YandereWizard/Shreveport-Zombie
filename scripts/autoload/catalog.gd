extends Node

var weapons: Dictionary = {}
var zombies: Dictionary = {}
var buildings: Dictionary = {}
var nights: Dictionary = {}
var locations: Dictionary = {}
var barricade_kits: Dictionary = {}
var characters: Dictionary = {}
var survivors: Dictionary = {}
var radio_lines: Array = []


func _ready() -> void:
	_build_defaults()
	_try_load_tres()
	_load_barricade_kits()
	for loc in locations.values():
		if loc is LocationData:
			_ensure_map_depth(loc)


func _ensure_map_depth(loc: LocationData) -> void:
	if loc == null:
		return
	## .tres files written before the Last Stand fields existed still load
	## with empty paths / default walkable rects. Fill the stack whenever
	## any required plate or bound is missing.
	## Sandbox maps (Grass Field) have no building plate on purpose.
	var missing_structure := loc.structure_path == "" and not loc.sandbox
	var missing_paths := loc.far_bg_path == "" or loc.ground_path == "" or missing_structure
	var missing_walk := loc.walkable_max_x <= loc.walkable_min_x or loc.walkable_max_y <= loc.walkable_min_y
	var casino_stale := loc.id == "casino" and (loc.walkable_min_y < 350.0 or loc.player_min_x > 800.0)
	var residential_stale := loc.id == "residential" and (
		loc.walkable_min_y < 380.0
		or loc.character_scale < 2.0
		or not str(loc.far_bg_path).contains("residential_")
	)
	var test_lanes_stale := loc.id == "test_lanes" and (
		not loc.dual_lanes
		or loc.character_scale < 2.0
		or loc.player_min_x > 500.0
		or not loc.barricade_ids.has("right")
	)
	var grass_stale := loc.id == "grass_field" and (
		absf(loc.camera_zoom - 1.35) > 0.01
		or not str(loc.ground_path).contains("grass_field")
		or loc.weave_amp < 30.0
		or loc.survivor_scale < 1.05
		or not loc.hide_trap_hud_at_night
		or loc.weapon_scale.is_empty()
		or loc.trap_scale.is_empty()
		or loc.overlay_scale < 1.15
		or loc.gib_scale > 0.9
		or loc.trap_scale_mul("landmine") < 2.0
		or loc.weapon_scale_mul("pistol") < 1.25
		or not loc.barrier_side_view
		or not loc.hide_weapon_flavor
		or loc.hud_auto_fire_x < 900.0
		or loc.spawn_lane_x_step < 20.0
		or loc.barricade_x > 930.0
		or loc.wall_diagonal_px < 200.0
	)
	if missing_paths or missing_walk or casino_stale or residential_stale or test_lanes_stale or grass_stale:
		_apply_map_depth_defaults(loc)


func get_weapon(id: String) -> WeaponData:
	var base: WeaponData = weapons.get(id)
	if base == null:
		return null
	if Engine.get_main_loop() == null or GameState == null:
		return base
	if WeaponUpgrades.has_tree(id):
		return WeaponUpgrades.apply(base, GameState.weapon_ranks(id))
	if WeaponUpgrades.has_listed_tree(id):
		return WeaponUpgrades.apply(base, GameState.purchased_upgrades_for(id))
	return base


func base_weapon(id: String) -> WeaponData:
	return weapons.get(id)


func get_zombie(id: String) -> ZombieData:
	return zombies.get(id, zombies.get("standard"))


func get_building(id: String) -> BuildingData:
	return buildings.get(id)


func lootable_buildings() -> Array:
	var out: Array = []
	for item in buildings.values():
		if item == null or not ("id" in item) or str(item.id) == "":
			continue
		out.append(item)
	out.sort_custom(func(a, b): return str(a.id) < str(b.id))
	return out


func lootable_building_count() -> int:
	return lootable_buildings().size()


func get_night(n: int) -> NightData:
	return nights.get(n, nights.get(1))


func get_location(id: String) -> LocationData:
	return locations.get(id, locations.get("residential"))


func sandbox_location_ids() -> PackedStringArray:
	## Additive listing so parallel sandbox maps (Grass Field, Test Lanes)
	## register independently without editing a hardcoded picker.
	var ids: PackedStringArray = PackedStringArray()
	for k in locations.keys():
		var loc: LocationData = locations[k]
		if loc and loc.sandbox:
			ids.append(str(loc.id))
	ids.sort()
	return ids


func campaign_location_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for k in locations.keys():
		var loc: LocationData = locations[k]
		if loc and not loc.sandbox:
			ids.append(str(loc.id))
	ids.sort()
	return ids


func get_barricade_kit(id: String) -> BarricadeKit:
	if id != "" and barricade_kits.has(id):
		return barricade_kits[id]
	return barricade_kits.get("residential")


func get_character(id: String) -> CharacterData:
	return characters.get(id)


func hotkey_weapon_ids() -> PackedStringArray:
	return PackedStringArray([
		"pistol", "hunting_rifle", "revolver", "shotgun", "mp5", "uzi", "baseball_bat", "chainsaw", "crossbow", "luger_p08", "mosin_nagant", "m14", "double_barrel", "grenade",
	])


func live_weapon(id: String) -> WeaponData:
	return get_weapon(id)


func all_weapon_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray()
	for k in weapons.keys():
		ids.append(str(k))
	ids.sort()
	return ids


func _try_load_tres() -> void:
	_merge_dir("res://data/weapons", weapons)
	_merge_dir("res://data/zombies", zombies)
	_merge_dir("res://data/buildings", buildings)
	_merge_dir("res://data/locations", locations)
	_merge_dir("res://data/characters", characters)
	_merge_dir("res://data/survivors", survivors)


func _load_barricade_kits() -> void:
	var dir_path := "res://data/barricade_kits"
	var da := DirAccess.open(dir_path)
	if da == null:
		if not barricade_kits.has("residential"):
			barricade_kits["residential"] = BarricadeKit.fallback_residential()
		return
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		var clean := fname.replace(".remap", "")
		if clean.ends_with(".json"):
			var raw := FileAccess.get_file_as_string(dir_path.path_join(clean))
			var kit := BarricadeKit.from_json_text(raw)
			if kit and kit.id != "":
				barricade_kits[kit.id] = kit
		fname = da.get_next()
	if not barricade_kits.has("residential"):
		barricade_kits["residential"] = BarricadeKit.fallback_residential()


func _merge_dir(path: String, into: Dictionary) -> void:
	var da := DirAccess.open(path)
	if da == null:
		return
	# Keep code defaults when a .tres is missing fields; still allow editor overrides.
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		if fname.ends_with(".tres") or fname.ends_with(".res"):
			var res = load(path.path_join(fname))
			if res is BuildingData and res.loot_weights.is_empty() and into.has(res.id):
				fname = da.get_next()
				continue
			if res != null and "id" in res:
				into[res.id] = res
			elif res is NightData:
				nights[res.night_number] = res
		fname = da.get_next()
	da.list_dir_end()


func _build_defaults() -> void:
	weapons["pistol"] = _wpn("pistol", "Pistol", "Reliable 9mm. Won't win the war, but it won't jam on you either.", 18, 2.4, 180, 12, 1.15, 3.0, 1, false, 0, 780, "ammo_pistol", Color(1.0, 0.82, 0.4), 1.0)
	weapons["luger_p08"] = _wpn("luger_p08", "Luger P08", "WWII German toggle-lock. Eight in the mag, a snappier 9mm than the porch pistol.", 22, 2.6, 240, 8, 1.35, 1.1, 1, false, 0, 920, "ammo_pistol", Color(0.92, 0.88, 0.62), 0.95)
	weapons["revolver"] = _wpn("revolver", "Revolver", "Heavy cylinder, heavier punch. Six shots, then you're praying.", 50, 2.15, 80, 6, 2.4, 1.8, 1, false, 0, 820, "ammo_revolver", Color(1.0, 0.68, 0.24), 1.25)
	weapons["hunting_rifle"] = _wpn("hunting_rifle", "Hunting Rifle", "Borrowed from a deer lease. One clean headshot drops them.", 68, 3.6, 60, 5, 2.4, 0.22, 1, false, 0, 1600, "ammo_rifle", Color(0.95, 0.9, 0.55), 1.7)
	weapons["mosin_nagant"] = _wpn("mosin_nagant", "Mosin-Nagant", "Iron-sight 7.62×54R. No glass, no mercy. Work the bolt, thumb the clip.", 86, 3.35, 42, 5, 3.45, 0.32, 1, false, 0, 1480, "ammo_rifle", Color(1.0, 0.72, 0.28), 1.85)
	weapons["shotgun"] = _wpn("shotgun", "Shotgun", "Pump-action porch-clearer. Six pellets of 00-buck, then you rack another.", 14, 1.65, 62, 6, 2.85, 8.5, 6, false, 0, 380, "ammo_shotgun", Color(1.0, 0.72, 0.28), 1.7)
	weapons["double_barrel"] = _wpn("double_barrel", "Double-Barrel Shotgun", "Break-action 12-gauge. Two shells of 00-buck that ruin anything on the porch, then you crack it open and start over.", 20, 1.55, 110, 2, 3.55, 10.5, 8, false, 0, 300, "ammo_shotgun", Color(1.0, 0.58, 0.18, 0.96), 1.95)
	weapons["mp5"] = _wpn("mp5", "MP5", "Tight 9mm burst. Thirty in the mag, none of them polite.", 12, 1.9, 800, 30, 1.55, 1.8, 1, false, 0, 720, "ammo_pistol", Color(1.0, 0.86, 0.42), 0.9)
	weapons["uzi"] = _wpn("uzi", "One-Handed Uzi", "Open-bolt 9mm, one hand, no manners. Empties the stick before the muzzle comes back down.", 10, 1.85, 1250, 25, 0.55, 8.0, 1, false, 0, 540, "ammo_pistol", Color(1.0, 0.92, 0.55), 0.75)
	weapons["assault_rifle"] = _wpn("assault_rifle", "Assault Rifle", "Full auto. Sounds like hope until the mag runs dry.", 16, 1.85, 620, 30, 1.85, 4.2, 1, false, 0, 900, "ammo_assault", Color(1.0, 0.78, 0.32), 1.1)
	weapons["m14"] = _wpn("m14", "M14", "Wood-and-steel 7.62 battle rifle. Semi-auto, twenty in the box, none of them polite.", 28, 2.35, 360, 20, 2.05, 0.85, 1, false, 0, 1100, "ammo_rifle", Color(1.0, 0.78, 0.38, 0.95), 1.35)
	weapons["baseball_bat"] = _wpn("baseball_bat", "Baseball Bat", "Emergency swing. When the cylinder clicks empty.", 38, 1.15, 0, 1, 0.0, 0.0, 1, true, 92, 92, "", Color(0.85, 0.8, 0.7), 0.2)
	weapons["chainsaw"] = _wpn("chainsaw", "Chainsaw", "Hold the trigger. The bar does the talking.", 11, 1.05, 0, 1, 0.0, 0.0, 1, true, 78, 78, "", Color(0.95, 0.55, 0.18), 0.15)
	weapons["crossbow"] = _wpn("crossbow", "Crossbow", "Crank the string, loose a bolt. It does not stop for meat or ligament — line two up and both drop.", 46, 2.6, 72, 1, 3.4, 0.35, 1, false, 0, 1100, "ammo_bolt", Color(0.78, 0.48, 0.22, 0.98), 0.55)
	weapons["baseball_bat"].swing_seconds = 0.55
	weapons["baseball_bat"].melee_arc_degrees = 80.0
	weapons["baseball_bat"].knockback = 110.0
	weapons["chainsaw"].swing_seconds = 0.09
	weapons["chainsaw"].continuous_melee = true
	weapons["chainsaw"].melee_arc_degrees = 40.0
	weapons["chainsaw"].knockback = 28.0
	weapons["pistol"].recoil_degrees = 2.8
	weapons["pistol"].projectile_speed = 900.0
	weapons["pistol"].falloff_start = 280.0
	weapons["pistol"].min_damage_factor = 0.48
	weapons["luger_p08"].recoil_degrees = 2.0
	weapons["luger_p08"].projectile_speed = 1150.0
	weapons["luger_p08"].falloff_start = 420.0
	weapons["luger_p08"].min_damage_factor = 0.62
	weapons["revolver"].recoil_degrees = 6.4
	weapons["revolver"].projectile_speed = 820.0
	weapons["revolver"].falloff_start = 480.0
	weapons["revolver"].min_damage_factor = 0.82
	weapons["hunting_rifle"].recoil_degrees = 6.2
	weapons["hunting_rifle"].instant_headshot = true
	weapons["hunting_rifle"].projectile_speed = 2400.0
	weapons["hunting_rifle"].falloff_start = 1100.0
	weapons["hunting_rifle"].min_damage_factor = 0.92
	weapons["mosin_nagant"].recoil_degrees = 7.6
	weapons["mosin_nagant"].instant_headshot = true
	weapons["mosin_nagant"].projectile_speed = 2150.0
	weapons["mosin_nagant"].falloff_start = 980.0
	weapons["mosin_nagant"].min_damage_factor = 0.88
	weapons["mosin_nagant"].bolt_action = true
	weapons["mosin_nagant"].bolt_cycle_seconds = 1.15
	weapons["shotgun"].recoil_degrees = 7.4
	weapons["shotgun"].projectile_speed = 620.0
	weapons["shotgun"].falloff_start = 220.0
	weapons["shotgun"].min_damage_factor = 0.32
	weapons["double_barrel"].recoil_degrees = 8.8
	weapons["double_barrel"].projectile_speed = 540.0
	weapons["double_barrel"].falloff_start = 95.0
	weapons["double_barrel"].min_damage_factor = 0.16
	weapons["double_barrel"].shells_per_shot = 1
	weapons["double_barrel"].knockback = 0.0
	weapons["mp5"].recoil_degrees = 1.15
	weapons["mp5"].automatic = true
	weapons["mp5"].projectile_speed = 1050.0
	weapons["mp5"].falloff_start = 240.0
	weapons["mp5"].min_damage_factor = 0.42
	weapons["uzi"].recoil_degrees = 5.2
	weapons["uzi"].recoil_climb = 1.65
	weapons["uzi"].automatic = true
	weapons["uzi"].projectile_speed = 980.0
	weapons["uzi"].falloff_start = 170.0
	weapons["uzi"].min_damage_factor = 0.30
	weapons["assault_rifle"].recoil_degrees = 1.55
	weapons["assault_rifle"].automatic = true
	weapons["assault_rifle"].projectile_speed = 1100.0
	weapons["assault_rifle"].falloff_start = 520.0
	weapons["assault_rifle"].min_damage_factor = 0.80
	weapons["m14"].recoil_degrees = 3.4
	weapons["m14"].automatic = false
	weapons["m14"].projectile_speed = 1600.0
	weapons["m14"].falloff_start = 680.0
	weapons["m14"].min_damage_factor = 0.78
	weapons["baseball_bat"].recoil_degrees = 0.0
	weapons["baseball_bat"].projectile_speed = 0.0
	weapons["baseball_bat"].min_damage_factor = 1.0
	weapons["chainsaw"].recoil_degrees = 0.0
	weapons["chainsaw"].projectile_speed = 0.0
	weapons["chainsaw"].min_damage_factor = 1.0
	weapons["crossbow"].recoil_degrees = 3.4
	weapons["crossbow"].projectile_speed = 720.0
	weapons["crossbow"].pierce_count = 2
	weapons["crossbow"].falloff_start = 720.0
	weapons["crossbow"].min_damage_factor = 0.84
	weapons["grenade"] = _wpn("grenade", "Grenade", "Pineapple from the firehouse locker. Cook it, bounce it down Airline Dr., don't be standing on it.", 120, 1.0, 52, 1, 0.8, 0.0, 1, false, 0, 520, "ammo_grenade", Color(1.0, 0.48, 0.16), 0.4)
	weapons["grenade"].is_throwable = true
	weapons["grenade"].fuse_seconds = 1.35
	weapons["grenade"].blast_radius = 168.0
	weapons["grenade"].blast_damage = 120.0
	weapons["grenade"].throw_speed = 440.0
	weapons["grenade"].bounce_restitution = 0.46
	weapons["grenade"].min_air_seconds = 0.16
	weapons["grenade"].knockback = 380.0
	weapons["grenade"].recoil_degrees = 0.0
	weapons["grenade"].projectile_speed = 440.0
	weapons["grenade"].falloff_start = 0.0
	weapons["grenade"].min_damage_factor = 0.28

	zombies["standard"] = _zom("standard", "Standard Zombie", 40.0, 90.0, false, 0.0, false, 8.0, 1.2, 12.0, 20.0, Color(0.2, 0.24, 0.16), Color(0.7, 0.12, 0.08))
	## Same combat stats / hitboxes as the tank-top skinny walker; hoodie is a skin set.
	zombies["hoodie_skinny"] = _zom("hoodie_skinny", "Hoodie Skinny Zombie", 40.0, 90.0, false, 0.0, false, 8.0, 1.2, 12.0, 20.0, Color(0.16, 0.18, 0.20), Color(0.7, 0.12, 0.08))
	zombies["armored"] = _zom("armored", "Armored Zombie", 34.0, 130.0, true, 46.0, false, 10.0, 1.3, 14.0, 24.0, Color(0.18, 0.2, 0.22), Color(0.55, 0.1, 0.08))
	zombies["armed"] = _zom("armed", "Armed Zombie", 38.0, 100.0, false, 0.0, true, 9.0, 1.1, 16.0, 34.0, Color(0.24, 0.2, 0.14), Color(0.75, 0.18, 0.08))
	## ~2.78× standard body HP. Head hitbox / headshot multiplier / overkill stay identical.
	zombies["heavy"] = _zom("heavy", "Heavy Zombie", 28.0, 250.0, false, 0.0, false, 10.0, 1.35, 14.0, 24.0, Color(0.18, 0.16, 0.14), Color(0.58, 0.10, 0.08))
	## Airline Dr. prototype far-left walker: tank-top heavyset. 2× standard HP, slower groan.
	var fat: ZombieData = _zom("fat", "Fat Zombie", 30.0, 180.0, false, 0.0, false, 10.0, 1.4, 14.0, 24.0, Color(0.16, 0.12, 0.10), Color(0.58, 0.10, 0.08))
	fat.groan_interval_min = 3.0
	fat.groan_interval_max = 6.2
	zombies["fat"] = fat
	var riot: ZombieData = _zom("riot_police", "Armored Riot Police Zombie", 32.0, 120.0, true, 1.0, false, 11.0, 1.35, 16.0, 26.0, Color(0.14, 0.16, 0.20), Color(0.58, 0.10, 0.08))
	riot.body_armor = true
	riot.helmet_absorb = 1.0
	zombies["riot_police"] = riot
	## Fastest roster threat: always-sprinting quadruped, low HP, bite/lunge.
	var dog: ZombieData = _zom("zombie_dog", "Zombie Dog", 82.0, 48.0, false, 0.0, false, 9.0, 0.72, 16.0, 26.0, Color(0.22, 0.20, 0.16), Color(0.72, 0.14, 0.08))
	dog.groan_interval_min = 1.5
	dog.groan_interval_max = 2.8
	zombies["zombie_dog"] = dog

	characters["convict"] = _chr("convict", "The Convict", "Recently released", "Did his time. The pager still thinks someone is coming to pick him up. They aren't.", Color(0.42, 0.28, 0.18), Color(0.72, 0.42, 0.16), 26, 62)
	characters["big_mike"] = _chr("big_mike", "Big Mike", "Neighborhood tough", "Loud enough that the dead might actually listen. This is his street.", Color(0.28, 0.22, 0.2), Color(0.55, 0.18, 0.14), 34, 70)

	locations["residential"] = _loc("residential", "Residential House", "Airline Dr. Highland porch. Zombies cross the open grassy yard below the chain-link; hold the generous right-side porch behind the illustrated wall.", PackedStringArray(["front"]), 6, 656, 1036, 1240, 1256, 388, 648, 40, 8.5, "residential", "res://assets/sprites/world/residential_scene.png", "AIRLINE DR. — SHREVEPORT  •  hold the porch wall")
	locations["grass_field"] = _loc("grass_field", "Grass Field", "Empty dusk grass. Sandbox for camera zoom, character scale, weave, and trap framing — no buildings.", PackedStringArray(["front"]), 6, 656, 1036, 1240, 1256, 388, 648, 40, 8.5, "residential", "res://assets/sprites/world/grass_field_scene.png", "GRASS FIELD  •  scaling sandbox")
	locations["commercial"] = _loc("commercial", "Small Commercial Property", "A boarded storefront on Line Ave. Front lot (upper) and alley (lower) — two vertical 6-segment walls.", PackedStringArray(["front", "alley"]), 6, 656, 1044, 1256, 1256, 88, 640, 40, 8.8, "residential")
	locations["farm"] = _loc("farm", "Rural Farm", "Caddo Parish pasture at dusk. One hay-and-tire wall, six breakable bays, porch defense behind the farmhouse.", PackedStringArray(["front"]), 6, 656, 1044, 1188, 1256, 88, 640, 40, 6.0, "farm", "res://assets/sprites/world/farm_scene.png", "CADDO PARISH FARM  •  hold the hay-and-tire wall")
	locations["casino"] = _loc("casino", "Riverfront Casino", "Shreveport riverfront valet. Eye-level Last Stand driveway, Red River and the skyline behind the railing, six breakable barricade bays at the porte-cochère.", PackedStringArray(["front"]), 6, 656, 744, 892.8, 1256, 400, 630, 40, 6.2, "casino", "res://assets/sprites/world/casino_scene.png", "RIVERFRONT CASINO — SHREVEPORT  •  hold the valet drop-off")
	locations["test_lanes"] = _loc("test_lanes", "Test Lanes", "Debug dual-approach yard. Zombies walk in from both sides; hold the center between two walls.", PackedStringArray(["left", "right"]), 6, 656, 430, 850, 1240, 368, 648, 40, 17.5, "residential", "", "TEST LANES  •  hold the center — both sides")

	buildings["convenience"] = _bldg("convenience", "Caddo Corner Mart", "Coolers are warm. The lot is worse.", 2, 0.16, {
		"food": 3.0, "ammo_pistol": 2.2, "ammo_revolver": 0.6, "meds": 1.2, "materials": 0.8, "misc": 1.4, "weapon": 0.35
	}, PackedStringArray(["revolver", "shotgun"]), Vector2(36, 118), {
		"hour_cost": 1, "building_type": "Grocery", "loot_hint": "Food, smokes, cheap ammo",
		"gun_chance": 0.16, "supplies_min": 4, "supplies_max": 8,
	})
	buildings["pawn"] = _bldg("pawn", "Barksdale Pawn", "Guns behind cracked glass. The clerk is long gone.", 3, 0.14, {
		"food": 0.4, "ammo_pistol": 2.0, "ammo_revolver": 1.8, "materials": 1.0, "misc": 2.2, "weapon": 0.9
	}, PackedStringArray(["revolver", "shotgun", "mp5", "uzi", "baseball_bat", "crossbow", "luger_p08"]), Vector2(224, 118), {
		"hour_cost": 2, "building_type": "Pawn", "loot_hint": "Handguns, tools, jewelry trays",
		"gun_chance": 0.22, "supplies_min": 8, "supplies_max": 16,
	})
	buildings["hardware"] = _bldg("hardware", "Shreveport Hardware", "Lumber, nails, a wall of hammers. The porch could use all of it.", 2, 0.12, {
		"food": 0.5, "materials": 4.0, "misc": 1.4, "ammo_pistol": 0.4, "ammo_grenade": 1.2, "weapon": 0.35, "grenade_kit": 0.28
	}, PackedStringArray(["baseball_bat", "chainsaw", "grenade"]), Vector2(412, 118), {
		"hour_cost": 2, "building_type": "Hardware", "loot_hint": "Boards, nails, hand tools, traps, grenades",
		"gun_chance": 0.14, "supplies_min": 8, "supplies_max": 16,
		"trap_chance": 0.55,
	})
	buildings["garage"] = _bldg("garage", "Auto Repair", "Mike's cousin kept tools and a locked cabinet. Something in there still rattles.", 3, 0.12, {
		"food": 0.6, "ammo_shotgun": 1.8, "ammo_rifle": 1.4, "ammo_assault": 0.9, "materials": 3.2, "misc": 1.0, "weapon": 0.7
	}, PackedStringArray(["shotgun", "assault_rifle", "hunting_rifle", "chainsaw", "crossbow"]), Vector2(600, 118), {
		"hour_cost": 2, "building_type": "Garage", "loot_hint": "Tools, batteries, long guns, wire",
		"gun_chance": 0.20, "supplies_min": 8, "supplies_max": 16,
		"trap_chance": 0.42,
	})
	buildings["pharmacy"] = _bldg("pharmacy", "Corner Pharmacy", "The gate is half-rolled. Meds if you're quiet about it.", 2, 0.18, {
		"food": 0.8, "meds": 3.4, "misc": 1.1, "ammo_pistol": 0.5, "weapon": 0.2
	}, PackedStringArray(["pistol"]), Vector2(788, 118), {
		"hour_cost": 1, "building_type": "Pharmacy", "loot_hint": "Meds, first-aid, batteries",
		"gun_chance": 0.12, "supplies_min": 4, "supplies_max": 8,
	})
	buildings["diner"] = _bldg("diner", "Bayou Diner", "Coffee burned black two days ago. Walk-in still holds a little.", 1, 0.20, {
		"food": 3.6, "meds": 0.6, "misc": 1.2, "materials": 0.4, "weapon": 0.15
	}, PackedStringArray(["baseball_bat"]), Vector2(36, 210), {
		"hour_cost": 1, "building_type": "Diner", "loot_hint": "Canned food, grease, a fryer knife",
		"gun_chance": 0.12, "supplies_min": 4, "supplies_max": 8,
	})
	buildings["laundromat"] = _bldg("laundromat", "Line Ave Laundromat", "Change machine pried open. Someone slept in the back.", 1, 0.19, {
		"food": 1.0, "misc": 2.4, "meds": 0.8, "materials": 0.6, "weapon": 0.2
	}, PackedStringArray(["baseball_bat"]), Vector2(224, 210), {
		"hour_cost": 1, "building_type": "Laundry", "loot_hint": "Change, detergent, lost-and-found",
		"gun_chance": 0.14, "supplies_min": 4, "supplies_max": 8,
	})
	buildings["firehouse"] = _bldg("firehouse", "Firehouse Annex", "The engines rolled and never came back. Lockers, axes, a radio.", 3, 0.17, {
		"food": 1.2, "meds": 2.0, "materials": 2.2, "ammo_pistol": 1.0, "weapon": 0.4
	}, PackedStringArray(["shotgun", "baseball_bat", "chainsaw", "m14"]), Vector2(412, 210), {
		"hour_cost": 2, "building_type": "Civic", "loot_hint": "Axes, med kits, turnout gear, mines",
		"gun_chance": 0.18, "supplies_min": 8, "supplies_max": 16,
		"trap_chance": 0.40,
	})
	buildings["houses"] = _bldg("houses", "Highland Duplexes", "Neighbors who didn't make it. Kitchens, closets, a kid's bat in the hall.", 1, 0.22, {
		"food": 2.2, "ammo_pistol": 1.1, "meds": 1.6, "materials": 2.4, "misc": 1.8, "weapon": 0.45
	}, PackedStringArray(["baseball_bat", "hunting_rifle", "crossbow"]), Vector2(600, 210), {
		"hour_cost": 2, "building_type": "Residences", "loot_hint": "Pantries, closets, a hallway bat",
		"gun_chance": 0.18, "supplies_min": 8, "supplies_max": 16,
	})
	buildings["storage"] = _bldg("storage", "Mini-Storage", "Unit 14B is still padlocked. The rest are already gutted.", 2, 0.15, {
		"food": 1.0, "materials": 2.8, "misc": 2.6, "ammo_rifle": 0.8, "weapon": 0.5
	}, PackedStringArray(["hunting_rifle", "mosin_nagant", "baseball_bat"]), Vector2(788, 210), {
		"hour_cost": 2, "building_type": "Storage", "loot_hint": "Crates, camping gear, hidden caches",
		"gun_chance": 0.18, "supplies_min": 8, "supplies_max": 16,
	})
	buildings["gas"] = _bldg("gas", "Highland Gas Station", "Pumps are dry. The kiosk isn't. Maps on the counter.", 2, 0.16, {
		"food": 2.4, "ammo_pistol": 1.2, "misc": 1.8, "materials": 0.7, "weapon": 0.25
	}, PackedStringArray(["revolver"]), Vector2(36, 302), {
		"hour_cost": 1, "building_type": "Fuel", "loot_hint": "Snacks, maps, lighter fluid",
		"gun_chance": 0.15, "supplies_min": 4, "supplies_max": 8,
	})
	buildings["sporting"] = _bldg("sporting", "Sporting Goods", "Deer season never ended. The rifle case is the whole argument.", 3, 0.13, {
		"food": 0.7, "ammo_rifle": 2.6, "ammo_shotgun": 2.0, "materials": 1.0, "weapon": 0.85
	}, PackedStringArray(["hunting_rifle", "shotgun", "mp5", "uzi", "crossbow", "luger_p08"]), Vector2(224, 302), {
		"hour_cost": 2, "building_type": "Sporting", "loot_hint": "Rifles, shells, camping stoves",
		"gun_chance": 0.22, "supplies_min": 8, "supplies_max": 16,
	})
	buildings["clinic"] = _bldg("clinic", "Walk-In Clinic", "Waiting room magazines and a locked pharmacy closet.", 2, 0.19, {
		"food": 0.6, "meds": 3.8, "misc": 1.0, "ammo_pistol": 0.6, "weapon": 0.2
	}, PackedStringArray(["pistol"]), Vector2(412, 302), {
		"hour_cost": 2, "building_type": "Medical", "loot_hint": "Trauma kits, antibiotics, gloves",
		"gun_chance": 0.14, "supplies_min": 8, "supplies_max": 16,
	})
	buildings["church"] = _bldg("church", "St. Vincent Parish Hall", "Cots in the fellowship hall. Someone left a note on the pulpit.", 1, 0.20, {
		"food": 2.0, "meds": 1.4, "misc": 1.6, "materials": 1.2, "weapon": 0.2
	}, PackedStringArray(["baseball_bat"]), Vector2(600, 302), {
		"hour_cost": 1, "building_type": "Civic", "loot_hint": "Canned drives, blankets, a collection plate",
		"gun_chance": 0.12, "supplies_min": 4, "supplies_max": 8,
	})
	buildings["school"] = _bldg("school", "Creswell Elementary", "Cafeteria stores. A teacher's purse in the office. Too many rooms.", 3, 0.18, {
		"food": 2.8, "meds": 1.2, "materials": 1.6, "misc": 1.8, "weapon": 0.3
	}, PackedStringArray(["baseball_bat"]), Vector2(788, 302), {
		"hour_cost": 3, "building_type": "School", "loot_hint": "Cafeteria stores, first-aid, radios",
		"gun_chance": 0.16, "supplies_min": 12, "supplies_max": 24,
	})
	buildings["motel"] = _bldg("motel", "Roadside Motel", "Doors kicked. Ice machine humming on nothing. Nightstand drawers.", 2, 0.21, {
		"food": 1.4, "meds": 1.0, "misc": 2.2, "ammo_pistol": 1.1, "weapon": 0.4
	}, PackedStringArray(["revolver", "pistol", "luger_p08"]), Vector2(36, 394), {
		"hour_cost": 2, "building_type": "Lodging", "loot_hint": "Mini-fridges, luggage, a night clerk's pistol, a war souvenir",
		"gun_chance": 0.18, "supplies_min": 8, "supplies_max": 16,
	})
	buildings["liquor"] = _bldg("liquor", "Package Store", "The front window is a mosaic. Back room still has cases.", 2, 0.15, {
		"food": 1.8, "misc": 2.8, "ammo_pistol": 0.8, "materials": 0.5, "weapon": 0.3
	}, PackedStringArray(["revolver", "baseball_bat", "double_barrel"]), Vector2(224, 394), {
		"hour_cost": 1, "building_type": "Liquor", "loot_hint": "Bottles, cash drawer, a sawed display",
		"gun_chance": 0.16, "supplies_min": 4, "supplies_max": 8,
	})
	buildings["apartments"] = _bldg("apartments", "Caddo Court Apartments", "Three floors, one stairwell, too many closed doors.", 3, 0.20, {
		"food": 2.4, "meds": 1.8, "materials": 2.0, "misc": 1.6, "ammo_pistol": 1.0, "weapon": 0.45
	}, PackedStringArray(["pistol", "revolver", "baseball_bat"]), Vector2(412, 394), {
		"hour_cost": 3, "building_type": "Residences", "loot_hint": "Pantries, medicine cabinets, a gun safe",
		"gun_chance": 0.20, "supplies_min": 12, "supplies_max": 24,
	})
	buildings["warehouse"] = _bldg("warehouse", "Freight Warehouse", "Pallets and a night watchman's locker. Echoes like a church.", 4, 0.14, {
		"food": 1.6, "materials": 3.4, "ammo_assault": 1.4, "ammo_shotgun": 1.2, "misc": 1.2, "weapon": 0.7
	}, PackedStringArray(["assault_rifle", "shotgun", "mp5", "uzi"]), Vector2(600, 394), {
		"hour_cost": 3, "building_type": "Warehouse", "loot_hint": "Pallets, a watchman's rifle, diesel cans",
		"gun_chance": 0.20, "supplies_min": 12, "supplies_max": 24,
	})
	buildings["business"] = _bldg("business", "Closed Tax Office", "Line Avenue. Armed once, maybe still. Bad idea. Good shelves.", 4, 0.18, {
		"food": 0.8, "ammo_pistol": 1.5, "ammo_revolver": 1.2, "ammo_assault": 1.6, "meds": 2.0, "materials": 1.1, "misc": 0.9, "weapon": 0.85
	}, PackedStringArray(["assault_rifle", "revolver", "hunting_rifle", "mosin_nagant"]), Vector2(788, 394), {
		"hour_cost": 3, "building_type": "Office", "loot_hint": "Locked drawers, a security pistol, paper for kindling",
		"gun_chance": 0.22, "supplies_min": 12, "supplies_max": 24,
	})

	survivors["dee"] = _surv("dee", "Dee", "Night-shift nurse. Still wearing the badge.", 55, 0.8, 15, "pistol", "rescued_dee")
	survivors["roland"] = _surv("roland", "Roland", "Retired millwright. Hands don't shake.", 48, 0.95, 16, "hunting_rifle", "rescued_roland")
	survivors["kay"] = _surv("kay", "Kay", "Runs her mouth. Shoots straighter than she talks.", 42, 0.7, 14, "pistol", "rescued_dee")
	survivors["tasha"] = _surv("tasha", "Tasha", "Parish dispatcher. Knows every street that still answers.", 46, 0.75, 14, "pistol", "rescued_dee")
	survivors["calvin"] = _surv("calvin", "Calvin", "Ex-Caddo deputy. Keeps the cylinder loaded out of habit.", 52, 0.9, 17, "revolver", "rescued_roland")
	survivors["june"] = _surv("june", "June", "Creswell teacher. Quieter than the rifle she found.", 44, 0.85, 15, "hunting_rifle", "rescued_dee")

	nights[1] = _night(1, "Night 1 — First Watch", "They found the street. Not many. Enough.", 3.2, 1.0, [
		{"delay": 1.5, "spawns": [{"type": "standard", "count": 2, "interval": 1.3, "lane": 0}, {"type": "hoodie_skinny", "count": 1, "interval": 1.35, "lane": 1}, {"type": "standard", "count": 2, "interval": 1.4, "lane": 2}]},
		{"delay": 9.0, "spawns": [{"type": "standard", "count": 3, "interval": 1.1, "lane": 1}, {"type": "standard", "count": 2, "interval": 1.15, "lane": 3}, {"type": "fat", "count": 1, "interval": 1.6, "lane": 2}, {"type": "hoodie_skinny", "count": 1, "interval": 1.2, "lane": 0}]},
		{"delay": 18.0, "spawns": [{"type": "standard", "count": 2, "interval": 0.9, "lane": 0}, {"type": "standard", "count": 3, "interval": 0.95, "lane": 2}, {"type": "fat", "count": 1, "interval": 1.4, "lane": 1}, {"type": "zombie_dog", "count": 1, "interval": 0.4, "lane": 3}]},
	])
	nights[2] = _night(2, "Night 2 — Helmets & Hardware", "Someone in a riot lid. Someone still holding a gun like it matters. Something heavier is coming up the yard.", 2.6, 1.35, [
		{"delay": 1.0, "spawns": [{"type": "standard", "count": 3, "interval": 1.0, "lane": 0}, {"type": "hoodie_skinny", "count": 1, "interval": 1.02, "lane": 1}, {"type": "standard", "count": 2, "interval": 1.05, "lane": 2}]},
		{"delay": 8.0, "spawns": [{"type": "armored", "count": 1, "interval": 1.6, "lane": 1}, {"type": "armored", "count": 1, "interval": 1.7, "lane": 3}, {"type": "heavy", "count": 1, "interval": 1.8, "lane": 2}, {"type": "fat", "count": 1, "interval": 1.7, "lane": 0}, {"type": "zombie_dog", "count": 1, "interval": 0.35, "lane": 1}, {"type": "standard", "count": 2, "interval": 0.9, "lane": 0}, {"type": "hoodie_skinny", "count": 1, "interval": 0.92, "lane": 1}, {"type": "standard", "count": 2, "interval": 0.95, "lane": 2}]},
		{"delay": 16.0, "spawns": [{"type": "armed", "count": 1, "interval": 0.2, "lane": 1}, {"type": "standard", "count": 3, "interval": 0.8, "lane": 0}, {"type": "hoodie_skinny", "count": 1, "interval": 0.82, "lane": 2}, {"type": "standard", "count": 3, "interval": 0.85, "lane": 3}]},
		{"delay": 26.0, "spawns": [{"type": "armored", "count": 1, "interval": 1.2, "lane": 0}, {"type": "armored", "count": 1, "interval": 1.3, "lane": 2}, {"type": "heavy", "count": 1, "interval": 1.4, "lane": 1}, {"type": "fat", "count": 1, "interval": 1.35, "lane": 3}, {"type": "zombie_dog", "count": 2, "interval": 0.45, "lane": 2}, {"type": "standard", "count": 3, "interval": 0.75, "lane": 1}, {"type": "hoodie_skinny", "count": 1, "interval": 0.78, "lane": 2}, {"type": "standard", "count": 2, "interval": 0.8, "lane": 3}]},
	])
	nights[3] = _night(3, "Night 3 — The Porch Goes", "If the furniture holds, you get a morning. If it doesn't, you get a yard full of teeth. Riot lids on the street.", 2.0, 1.8, [
		{"delay": 0.8, "spawns": [{"type": "standard", "count": 3, "interval": 0.7, "lane": 0}, {"type": "hoodie_skinny", "count": 1, "interval": 0.71, "lane": 1}, {"type": "standard", "count": 3, "interval": 0.72, "lane": 2}]},
		{"delay": 7.0, "spawns": [{"type": "armored", "count": 2, "interval": 1.0, "lane": 1}, {"type": "armored", "count": 1, "interval": 1.05, "lane": 3}, {"type": "armed", "count": 1, "interval": 0.2, "lane": 0}, {"type": "heavy", "count": 1, "interval": 1.25, "lane": 2}, {"type": "fat", "count": 1, "interval": 1.3, "lane": 0}, {"type": "zombie_dog", "count": 2, "interval": 0.3, "lane": 3}, {"type": "hoodie_skinny", "count": 1, "interval": 1.32, "lane": 3}, {"type": "riot_police", "count": 1, "interval": 1.4, "lane": 2}]},
		{"delay": 14.0, "spawns": [{"type": "standard", "count": 4, "interval": 0.55, "lane": 0}, {"type": "standard", "count": 4, "interval": 0.58, "lane": 2}, {"type": "hoodie_skinny", "count": 1, "interval": 0.6, "lane": 3}, {"type": "armored", "count": 1, "interval": 1.1, "lane": 1}, {"type": "armored", "count": 1, "interval": 1.15, "lane": 3}, {"type": "riot_police", "count": 1, "interval": 1.25, "lane": 0}]},
		{"delay": 22.0, "spawns": [{"type": "armed", "count": 1, "interval": 1.4, "lane": 0}, {"type": "armed", "count": 1, "interval": 1.5, "lane": 2}, {"type": "standard", "count": 4, "interval": 0.5, "lane": 1}, {"type": "hoodie_skinny", "count": 2, "interval": 0.51, "lane": 0}, {"type": "standard", "count": 3, "interval": 0.52, "lane": 3}, {"type": "armored", "count": 2, "interval": 0.9, "lane": 0}, {"type": "armored", "count": 1, "interval": 0.95, "lane": 2}, {"type": "heavy", "count": 2, "interval": 1.1, "lane": 3}, {"type": "fat", "count": 1, "interval": 1.15, "lane": 2}, {"type": "zombie_dog", "count": 2, "interval": 0.28, "lane": 0}, {"type": "riot_police", "count": 2, "interval": 1.1, "lane": 1}]},
	])

	radio_lines = [
		{"id": "kwkh_1", "title": "KWKH — Night Desk", "body": "This is Shreveport. I-20 eastbound is closed at the river. National Guard says stay in place. If you can hear this, stay off the roads and off each other."},
		{"id": "kwkh_2", "title": "Caddo Parish Alert", "body": "Parish emergency management: do not approach anyone moving at night. Board the first floor. Conserve water. We do not have an all-clear."},
		{"id": "kwkh_3", "title": "Unlicensed — Highland", "body": "If you're on the Highland blocks... porch lights are drawing them. Kill the bulbs you don't need. I'm not repeating that."},
		{"id": "kwkh_4", "title": "Barksdale Traffic", "body": "Airmen, we are not taking civilian traffic. Repeat: Barksdale is closed. Turn around. God help the ones who already didn't."},
	]


func _wpn(id, name, desc, dmg, head, rpm, mag, reload, spread, pellets, melee, mrange, mx, ammo, col, muzzle) -> WeaponData:
	var w := WeaponData.new()
	w.id = id
	w.display_name = name
	w.description = desc
	w.damage = dmg
	w.headshot_multiplier = head
	w.rounds_per_minute = rpm
	w.mag_size = mag
	w.reload_seconds = reload
	w.spread_degrees = spread
	w.pellet_count = pellets
	w.is_melee = melee
	w.melee_range = mrange
	w.max_range = mx
	w.ammo_key = ammo
	w.tracer_color = col
	w.muzzle_size = muzzle
	return w


func _zom(id, name, spd, hp, helm, hhp, armed, admg, aint, pdmg, sdmg, sil, eye) -> ZombieData:
	var z := ZombieData.new()
	z.id = id
	z.display_name = name
	z.move_speed = spd
	z.max_hp = hp
	z.has_helmet = helm
	z.helmet_hp = hhp
	z.is_armed = armed
	z.attack_damage = admg
	z.attack_interval = aint
	z.player_attack_damage = pdmg
	z.survivor_attack_damage = sdmg
	z.silhouette_color = sil
	z.eye_color = eye
	return z


func _chr(id, name, title, bio, body, accent, w, h) -> CharacterData:
	var c := CharacterData.new()
	c.id = id
	c.display_name = name
	c.title = title
	c.bio = bio
	c.body_color = body
	c.accent_color = accent
	c.width = w
	c.height = h
	return c


func _loc(id, name, desc, bids, lanes, gy, pmin, pmax, bmax, pminy := 88.0, pmaxy := 640.0, bmin := 40.0, lane_bodies := 8.5, kit_id := "residential", scene := "", label := "") -> LocationData:
	var l := LocationData.new()
	l.id = id
	l.display_name = name
	l.description = desc
	l.barricade_ids = bids
	l.lane_count = lanes
	l.ground_y = gy
	l.player_min_x = pmin
	l.player_max_x = pmax
	l.player_min_y = pminy
	l.player_max_y = pmaxy
	l.breach_min_x = bmin
	l.breach_max_x = bmax
	l.barricade_x = BarricadeSystem.layout_for(id, "front").get("x", BarricadeSystem.BARRICADE_X) if id != "" else BarricadeSystem.BARRICADE_X
	l.defense_lane_body_widths = lane_bodies
	l.barricade_kit_id = kit_id if str(kit_id) != "" else "residential"
	l.scene_path = scene
	l.map_label = label
	_apply_map_depth_defaults(l)
	if lane_bodies > 0.01:
		l.player_max_x = l.player_min_x + l.defense_lane_width_px()
	return l


func _apply_map_depth_defaults(l: LocationData) -> void:
	## Last Stand walkable lane + layer plates. Per-map .tres can override.
	match l.id:
		"casino":
			l.walkable_min_x = 40.0
			l.walkable_max_x = 696.0
			l.walkable_min_y = 392.0
			l.walkable_max_y = 640.0
			l.zombie_spawn_x = 52.0
			l.character_scale = 1.38
			l.player_min_x = 744.0
			l.player_min_y = 400.0
			l.player_max_y = 630.0
			l.player_max_x = l.player_min_x + l.defense_lane_width_px()
			l.barricade_x = 708.0
			l.far_bg_path = "res://assets/sprites/world/casino_far_river.png"
			l.ground_path = "res://assets/sprites/world/casino_promenade.png"
			l.structure_path = "res://assets/sprites/world/casino_structure.png"
		"farm":
			l.walkable_min_x = 48.0
			l.walkable_max_x = 980.0
			l.walkable_min_y = 168.0
			l.walkable_max_y = 640.0
			l.zombie_spawn_x = 64.0
			l.character_scale = 1.0
			l.far_bg_path = "res://assets/sprites/world/farm_far.png"
			l.ground_path = "res://assets/sprites/world/farm_ground.png"
			l.structure_path = "res://assets/sprites/world/farm_structure.png"
		"commercial":
			l.walkable_min_x = 48.0
			l.walkable_max_x = 980.0
			l.walkable_min_y = 156.0
			l.walkable_max_y = 640.0
			l.zombie_spawn_x = 56.0
			l.character_scale = 1.0
			l.far_bg_path = "res://assets/sprites/world/neighborhood_far.png"
			l.ground_path = "res://assets/sprites/world/neighborhood_ground.png"
			l.structure_path = "res://assets/sprites/world/neighborhood_structure.png"
		"residential":
			## Open grassy yard below the chain-link. Defenders get the full
			## porch plus the grass immediately behind the wall — not a strip.
			## walkable_min_y stays strictly below the fence rail (~368).
			l.walkable_min_x = 48.0
			l.walkable_max_x = 980.0
			l.walkable_min_y = 388.0
			l.walkable_max_y = 656.0
			l.zombie_spawn_x = 56.0
			l.character_scale = 2.28
			l.player_min_y = 388.0
			l.player_max_y = 648.0
			l.far_bg_path = "res://assets/sprites/world/residential_far.png"
			l.ground_path = "res://assets/sprites/world/residential_ground.png"
			l.structure_path = "res://assets/sprites/world/residential_structure.png"
		"test_lanes":
			## Dual-approach debug yard. Reuses the neighborhood grass plate;
			## no porch overlay so both spawn lanes stay open.
			l.dual_lanes = true
			l.walkable_min_x = 40.0
			l.walkable_max_x = 1240.0
			l.walkable_min_y = 368.0
			l.walkable_max_y = 656.0
			l.zombie_spawn_x = 56.0
			l.right_zombie_spawn_x = 1224.0
			l.left_barricade_x = 340.0
			l.right_barricade_x = 940.0
			l.barricade_x = 340.0
			l.character_scale = 2.28
			l.player_min_x = 430.0
			l.player_min_y = 368.0
			l.player_max_y = 648.0
			l.player_max_x = l.player_min_x + l.defense_lane_width_px()
			l.breach_min_x = 40.0
			l.breach_max_x = 1240.0
			l.spawn_split = "alternate"
			l.left_spawn_weight = 0.5
			l.camera_zoom = 1.18
			l.far_bg_path = "res://assets/sprites/world/neighborhood_far.png"
			l.ground_path = "res://assets/sprites/world/neighborhood_ground.png"
			l.structure_path = "res://assets/sprites/world/neighborhood_structure.png"
		"grass_field":
			## Same combat band as Airline Dr. so the sandbox measures the
			## proposed camera/weave/trap framing without changing other maps.
			l.sandbox = true
			l.native_plate = true
			l.walkable_min_x = 48.0
			l.walkable_max_x = 980.0
			l.walkable_min_y = 388.0
			l.walkable_max_y = 656.0
			l.zombie_spawn_x = 56.0
			l.character_scale = 2.28
			l.player_min_y = 388.0
			l.player_max_y = 648.0
			l.barricade_x = 904.0
			l.wall_top = 388.0
			l.wall_section_h = 44.0
			l.camera_zoom = 1.35
			l.camera_wide_zoom = 1.24
			## 415 at 1.35 zoom keeps north heads under the title chip and
			## south feet above the loadout bar.
			l.camera_center = Vector2(816.0, 415.0)
			l.weave_amp = 36.0
			l.spawn_jitter = Vector2(80.0, 24.0)
			l.spawn_lane_x_step = 56.0
			l.wall_stagger_px = 0.0
			l.wall_diagonal_px = 320.0
			l.trap_origin = Vector2(400.0, 396.0)
			l.trap_hud_y = 52.0
			l.hud_lift_px = 0.0
			l.survivor_scale = 1.06
			l.zombie_scale = 1.00
			l.dog_scale = 0.74
			l.weapon_scale = {
				"pistol": 1.32,
				"revolver": 1.28,
				"luger_p08": 1.18,
				"hunting_rifle": 1.08,
				"shotgun": 1.12,
				"uzi": 1.12,
				"mp5": 1.12,
				"grenade": 1.20,
			}
			l.trap_scale = {
				"bear_trap": 0.95,
				"barbed_wire": 1.42,
				"landmine": 2.20,
			}
			l.fx_scale = 1.70
			l.overlay_scale = 1.28
			l.gib_scale = 0.62
			l.barrier_scale = 1.0
			l.barrier_side_view = true
			l.hide_weapon_flavor = true
			l.shadow_strength = 1.75
			l.hp_bar_gap_px = 3.0
			l.hp_bar_min_world_y = 222.0
			l.hud_auto_fire_x = 1008.0
			l.hud_auto_fire_y = 668.0
			l.hide_trap_hud_at_night = true
			l.far_bg_path = "res://assets/sprites/world/grass_field_far.png"
			l.ground_path = "res://assets/sprites/world/grass_field_ground.png"
			l.structure_path = ""
			l.scene_path = "res://assets/sprites/world/grass_field_scene.png"
			l.map_label = "GRASS FIELD  •  scaling sandbox"
		_:
			l.walkable_min_x = 48.0
			l.walkable_max_x = 980.0
			l.walkable_min_y = 156.0
			l.walkable_max_y = 640.0
			l.zombie_spawn_x = 56.0
			l.character_scale = 1.0
			l.far_bg_path = "res://assets/sprites/world/neighborhood_far.png"
			l.ground_path = "res://assets/sprites/world/neighborhood_ground.png"
			l.structure_path = "res://assets/sprites/world/neighborhood_structure.png"


func _bldg(id, name, flavor, danger, surv, loot, pool, pos, extra: Dictionary = {}) -> BuildingData:
	var b := BuildingData.new()
	b.id = id
	b.display_name = name
	b.flavor = flavor
	b.danger_rating = danger
	b.survivor_chance = surv
	b.loot_weights = loot
	b.weapon_pool = pool
	b.map_position = pos
	b.hour_cost = int(extra.get("hour_cost", 1))
	b.building_type = str(extra.get("building_type", "Building"))
	b.loot_hint = str(extra.get("loot_hint", "Supplies"))
	b.gun_chance = float(extra.get("gun_chance", 0.18))
	var hours: int = maxi(1, b.hour_cost)
	b.supplies_min = int(extra.get("supplies_min", hours * 4))
	b.supplies_max = int(extra.get("supplies_max", hours * 8))
	b.trap_chance = float(extra.get("trap_chance", 0.22))
	var trap_ids = extra.get("trap_pool", null)
	if trap_ids is PackedStringArray:
		b.trap_pool = trap_ids
	elif trap_ids is Array:
		b.trap_pool = PackedStringArray(trap_ids)
	else:
		b.trap_pool = PackedStringArray(["bear_trap", "barbed_wire", "landmine"])
	return b


func _surv(id, name, flavor, hp, fi, dmg, weapon := "pistol", variant := "") -> SurvivorData:
	var s := SurvivorData.new()
	s.id = id
	s.display_name = name
	s.flavor = flavor
	s.max_hp = hp
	s.fire_interval = fi
	s.damage = dmg
	s.weapon_id = weapon
	s.variant_id = variant if variant != "" else SurvivorRoster.variant_for(id)
	return s


func _night(n, name, flavor, groan, pressure, waves) -> NightData:
	var d := NightData.new()
	d.night_number = n
	d.display_name = name
	d.flavor = flavor
	d.pre_groan_seconds = groan
	d.pressure = pressure
	d.waves = waves
	return d
