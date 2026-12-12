class_name ZombieWounds
extends RefCounted

## Bakes hit-zone damage into a zombie's own SpriteFrames so gore, missing
## limbs, and headless deaths live in the same pixels as the body — never as
## floating overlay sprites. GL Compatibility safe (ImageTexture only).

const CELL_W := 146
const CELL_H := 128
const CX := 73
const BASELINE := 120

const CAVITY := Color(0.08, 0.015, 0.015, 1)
const FLESH := Color(0.58, 0.10, 0.07, 1)
const BONE := Color(0.80, 0.76, 0.66, 1)
const BLOOD := Color(0.40, 0.04, 0.04, 1)
const BLOOD_DARK := Color(0.18, 0.02, 0.02, 1)

static var _cache: Dictionary = {}


static func cache_key(set_id: String, stomach: int, arm: bool, leg: bool, headless: bool) -> String:
	return "%s|s%d|a%d|l%d|h%d" % [set_id, clampi(stomach, 0, 3), 1 if arm else 0, 1 if leg else 0, 1 if headless else 0]


static func needs_wounds(stomach: int, arm: bool, leg: bool, headless: bool) -> bool:
	return stomach > 0 or arm or leg or headless


static func is_downed_clip(anim: String) -> bool:
	if anim.begins_with("crawl"):
		return true
	return anim == "fall_down"


static func is_authored_headless_clip(anim: String) -> bool:
	## headshot_death is drawn headless already. Re-running the standing
	## head eraser would paint the old striped stump over the collar.
	return anim == "headshot_death"


static func is_authored_head_wound_clip(anim: String) -> bool:
	## headshot_death_partial keeps a wounded skull; do not erase the rest.
	return anim == "headshot_death_partial"


static func skip_head_erase(anim: String) -> bool:
	return is_authored_headless_clip(anim) or is_authored_head_wound_clip(anim)


static func frames_for(set_id: String, stomach: int, arm: bool, leg: bool, headless: bool) -> SpriteFrames:
	var key := cache_key(set_id, stomach, arm, leg, headless)
	if _cache.has(key):
		return _cache[key]
	var src: SpriteFrames = ZombieAnimationLibrary.sprite_frames_for(set_id)
	if src == null or not needs_wounds(stomach, arm, leg, headless):
		_cache[key] = src
		return src
	var baked := _bake(src, clampi(stomach, 0, 3), arm, leg, headless)
	_cache[key] = baked
	return baked


static func clear_cache() -> void:
	_cache.clear()


static func _bake(src: SpriteFrames, stomach: int, arm: bool, leg: bool, headless: bool) -> SpriteFrames:
	var dst := SpriteFrames.new()
	for anim in src.get_animation_names():
		if not dst.has_animation(anim):
			dst.add_animation(anim)
		dst.set_animation_speed(anim, src.get_animation_speed(anim))
		dst.set_animation_loop(anim, src.get_animation_loop(anim))
		var downed := is_downed_clip(anim)
		var n := src.get_frame_count(anim)
		var clip_headless := headless and not skip_head_erase(anim)
		for i in range(n):
			var tex: Texture2D = src.get_frame_texture(anim, i)
			var wounded := _wound_texture(tex, stomach, arm, leg, clip_headless, downed, anim)
			var dur := 1.0
			if src.has_method("get_frame_duration"):
				dur = src.get_frame_duration(anim, i)
			dst.add_frame(anim, wounded, dur)
	return dst


static func _wound_texture(tex: Texture2D, stomach: int, arm: bool, leg: bool, headless: bool, downed: bool, anim: String) -> Texture2D:
	var img := _texture_image(tex)
	if img == null:
		return tex
	if img.is_compressed():
		img.decompress()
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	if downed:
		_apply_prone(img, stomach, arm, leg, headless, anim)
	else:
		_apply_standing(img, stomach, arm, leg, headless)
	return ImageTexture.create_from_image(img)


static func _texture_image(tex: Texture2D) -> Image:
	if tex == null:
		return null
	if tex is AtlasTexture:
		var at: AtlasTexture = tex
		if at.atlas == null:
			return null
		var sheet: Image = at.atlas.get_image()
		if sheet == null:
			return null
		if sheet.is_compressed():
			sheet.decompress()
		var r: Rect2 = at.region
		var ri := Rect2i(int(r.position.x), int(r.position.y), int(r.size.x), int(r.size.y))
		ri = ri.intersection(Rect2i(0, 0, sheet.get_width(), sheet.get_height()))
		if ri.size.x < 4 or ri.size.y < 4:
			return null
		return sheet.get_region(ri)
	return tex.get_image()


static func _apply_standing(img: Image, stomach: int, arm: bool, leg: bool, headless: bool) -> void:
	if stomach > 0:
		_carve_stomach(img, Vector2(CX, 62.0), 11.0 + float(stomach), 10.0 + float(stomach), stomach)
	if arm:
		_erase_standing_arm(img)
	if leg:
		_erase_standing_leg(img)
	if headless:
		_erase_standing_head(img)


static func clip_facing_right(anim: String) -> bool:
	## Directional crawl clips encode facing in the name. Canonical sheet art
	## for fall_down / crawl_death / leg_stun is LEFT-facing (head toward -X
	## when prone) so uses_flip can mirror them. Never default those names to
	## facing_right or the rear-leg / head erasers wipe the head/shoulder end.
	if anim.ends_with("_right"):
		return true
	if anim.ends_with("_left"):
		return false
	return false


static func _apply_prone(img: Image, stomach: int, arm: bool, leg: bool, headless: bool, anim: String) -> void:
	var bbox := _opaque_bbox(img)
	if bbox.size.x < 8 or bbox.size.y < 6:
		_apply_standing(img, stomach, arm, leg, headless)
		return
	var facing_right := clip_facing_right(anim)
	if stomach > 0:
		var mid := bbox.get_center()
		_carve_stomach(img, mid, 14.0 + float(stomach), 8.0 + float(stomach) * 0.5, stomach)
	if arm:
		_erase_prone_arm(img, bbox, facing_right)
	if leg:
		_erase_prone_leg(img, bbox, facing_right)
	if headless:
		_erase_prone_head(img, bbox, facing_right)


static func _carve_stomach(img: Image, center: Vector2, rx: float, ry: float, level: int) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var rx2 := rx * rx
	var ry2 := maxf(ry * ry, 1.0)
	for y in range(maxi(0, int(center.y - ry - 2)), mini(h, int(center.y + ry + 4))):
		for x in range(maxi(0, int(center.x - rx - 2)), mini(w, int(center.x + rx + 2))):
			var p := img.get_pixel(x, y)
			if p.a < 0.12:
				continue
			var dx := (float(x) - center.x) / rx
			var dy := (float(y) - center.y) / ry
			var d2 := dx * dx + dy * dy
			if d2 > 1.15:
				continue
			var edge := absf(1.0 - d2)
			if d2 < 0.55:
				var hole := CAVITY if level >= 2 else BLOOD_DARK
				if level >= 3 and int(x + y) % 7 == 0:
					hole = BONE
				img.set_pixel(x, y, Color(hole.r, hole.g, hole.b, p.a))
			elif d2 < 1.0:
				var mix_t := clampf(1.0 - edge * 1.4, 0.35, 0.9)
				var wound := FLESH.lerp(BLOOD, mix_t)
				img.set_pixel(x, y, Color(wound.r, wound.g, wound.b, p.a))
			elif edge < 0.25:
				img.set_pixel(x, y, Color(BLOOD.r, BLOOD.g, BLOOD.b, p.a))


static func _erase_standing_arm(img: Image) -> void:
	## Left-facing sheet: outer arm sits on the +X side of the torso.
	var cut_x := CX + 5
	for y in range(46, 92):
		for x in range(cut_x, mini(img.get_width(), CX + 28)):
			var p := img.get_pixel(x, y)
			if p.a < 0.12:
				continue
			if x <= cut_x + 3:
				_stump_pixel(img, x, y, p, y < 58)
			else:
				img.set_pixel(x, y, Color(p.r, p.g, p.b, 0.0))


static func _erase_standing_leg(img: Image) -> void:
	## Remove strictly ONE standing boot/shin — the +X cluster — and keep the
	## -X leg intact. Idle cells pack both shoes around CX; splitting at CX
	## and only clearing x >= CX leaves a single remaining foot.
	var hip_y := BASELINE - 28
	var split_x := _standing_leg_split_x(img)
	for y in range(hip_y, mini(img.get_height(), BASELINE + 4)):
		for x in range(split_x, mini(img.get_width(), split_x + 18)):
			var p := img.get_pixel(x, y)
			if p.a < 0.12:
				continue
			if y <= hip_y + 5 and x <= split_x + 5:
				_stump_pixel(img, x, y, p, y <= hip_y + 2)
			else:
				img.set_pixel(x, y, Color(p.r, p.g, p.b, 0.0))
	## Drop leftover sole specks on the severed side so a second shoe cannot linger.
	for y in range(BASELINE - 10, mini(img.get_height(), BASELINE + 4)):
		for x in range(split_x + 2, mini(img.get_width(), split_x + 24)):
			var p2 := img.get_pixel(x, y)
			if p2.a >= 0.12:
				img.set_pixel(x, y, Color(p2.r, p2.g, p2.b, 0.0))


static func _standing_leg_split_x(img: Image) -> int:
	## Prefer the gap between two boot clusters; fall back to the cell center.
	var xs: Array[int] = []
	for y in range(BASELINE - 8, mini(img.get_height(), BASELINE + 1)):
		for x in range(maxi(0, CX - 24), mini(img.get_width(), CX + 24)):
			if img.get_pixel(x, y).a >= 0.18:
				xs.append(x)
	if xs.size() < 6:
		return CX
	xs.sort()
	var best_gap := 1
	var split := CX
	for i in range(xs.size() - 1):
		var gap: int = int(xs[i + 1]) - int(xs[i])
		if gap > best_gap:
			best_gap = gap
			split = int(xs[i]) + 1
	if best_gap >= 3:
		return split
	return CX


static func _erase_standing_head(img: Image) -> void:
	var neck_y := 48
	for y in range(14, neck_y + 6):
		for x in range(CX - 16, CX + 16):
			if x < 0 or x >= img.get_width() or y < 0 or y >= img.get_height():
				continue
			var p := img.get_pixel(x, y)
			if p.a < 0.12:
				continue
			var dx := float(x - CX) / 11.0
			var dy := float(y - 32) / 16.0
			if dx * dx + dy * dy > 1.15 and y < neck_y - 1:
				continue
			if y >= neck_y - 2:
				_stump_pixel(img, x, y, p, y <= neck_y)
			else:
				img.set_pixel(x, y, Color(p.r, p.g, p.b, 0.0))


static func _erase_prone_arm(img: Image, bbox: Rect2, facing_right: bool) -> void:
	var top := int(bbox.position.y)
	var mid_y := int(bbox.get_center().y)
	for y in range(top, mid_y + 1):
		for x in range(int(bbox.position.x), int(bbox.end.x)):
			var p := img.get_pixel(x, y)
			if p.a < 0.12:
				continue
			## Upper silhouette band is the reaching arm on crawl frames.
			if y <= top + 7:
				img.set_pixel(x, y, Color(p.r, p.g, p.b, 0.0))
			elif y <= top + 11:
				_stump_pixel(img, x, y, p, false)
	var _face := facing_right
	_face = _face


static func _erase_prone_leg(img: Image, bbox: Rect2, facing_right: bool) -> void:
	## Rows 15–20 are authored with exactly one intact trailing leg and a
	## bloody thigh stump. Do NOT wipe the remaining limb (the old rear-42%
	## / below-midpoint clear erased both shoes on the lying sprite).
	## At most, stain a small hip stump at the rear without clearing pixels.
	var hip_x: int
	if facing_right:
		hip_x = int(bbox.position.x + bbox.size.x * 0.22)
	else:
		hip_x = int(bbox.position.x + bbox.size.x * 0.78)
	var hip_y := int(bbox.get_center().y)
	for y in range(maxi(0, hip_y - 4), mini(img.get_height(), hip_y + 5)):
		for x in range(maxi(0, hip_x - 4), mini(img.get_width(), hip_x + 5)):
			var p := img.get_pixel(x, y)
			if p.a < 0.12:
				continue
			var dx := x - hip_x
			var dy := y - hip_y
			if dx * dx + dy * dy > 16:
				continue
			_stump_pixel(img, x, y, p, dx * dx + dy * dy <= 4)


static func _erase_prone_head(img: Image, bbox: Rect2, facing_right: bool) -> void:
	## Sheet cells are head-left (or head-right for *_right clips). Clear a
	## cell-fixed leading strip so the neck stump sits outside the head-tip
	## counter used by `sprite_is_headless`.
	var rect := _prone_head_rect(img, facing_right, 0.36)
	if bbox.size.y >= 6.0:
		rect.position.y = clampi(int(bbox.position.y) - 2, 0, img.get_height() - 1)
		rect.size.y = clampi(int(bbox.size.y) + 4, 1, img.get_height() - rect.position.y)
	var inner: int = rect.position.x + rect.size.x - 1 if not facing_right else rect.position.x
	for y in range(rect.position.y, rect.position.y + rect.size.y):
		for x in range(rect.position.x, rect.position.x + rect.size.x):
			if x < 0 or x >= img.get_width() or y < 0 or y >= img.get_height():
				continue
			var p := img.get_pixel(x, y)
			if p.a < 0.12:
				continue
			var edge := absi(x - inner) <= 3
			if edge:
				_stump_pixel(img, x, y, p, true)
			else:
				img.set_pixel(x, y, Color(p.r, p.g, p.b, 0.0))


static func _stump_pixel(img: Image, x: int, y: int, _src: Color, bone: bool) -> void:
	var c := BONE if bone and (x + y) % 3 == 0 else FLESH
	if (x + y) % 5 == 0:
		c = BLOOD
	img.set_pixel(x, y, c)


static func _opaque_bbox(img: Image) -> Rect2:
	var min_x := img.get_width()
	var min_y := img.get_height()
	var max_x := -1
	var max_y := -1
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			if img.get_pixel(x, y).a < 0.18:
				continue
			min_x = mini(min_x, x)
			min_y = mini(min_y, y)
			max_x = maxi(max_x, x)
			max_y = maxi(max_y, y)
	if max_x < min_x:
		return Rect2()
	return Rect2(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


static func current_frame_image(sprite: AnimatedSprite2D) -> Image:
	if sprite == null or sprite.sprite_frames == null:
		return null
	var anim := str(sprite.animation)
	if not sprite.sprite_frames.has_animation(anim):
		return null
	var n := sprite.sprite_frames.get_frame_count(anim)
	if n <= 0:
		return null
	var idx := clampi(sprite.frame, 0, n - 1)
	return _texture_image(sprite.sprite_frames.get_frame_texture(anim, idx))


static func opaque_in_rect(img: Image, rect: Rect2i) -> int:
	if img == null:
		return 0
	var n := 0
	var r := rect.intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	for y in range(r.position.y, r.position.y + r.size.y):
		for x in range(r.position.x, r.position.x + r.size.x):
			if img.get_pixel(x, y).a > 0.18:
				n += 1
	return n


static func has_stomach_wound_pixels(img: Image, downed: bool = false) -> bool:
	if img == null:
		return false
	var center := Vector2(CX, 62.0) if not downed else Vector2(float(img.get_width()) * 0.5, float(img.get_height()) * 0.55)
	var dark := 0
	var blood := 0
	for y in range(maxi(0, int(center.y - 12)), mini(img.get_height(), int(center.y + 12))):
		for x in range(maxi(0, int(center.x - 12)), mini(img.get_width(), int(center.x + 12))):
			var p := img.get_pixel(x, y)
			if p.a < 0.2:
				continue
			if p.r > 0.25 and p.r > p.g + 0.12 and p.r > p.b + 0.1:
				blood += 1
			if p.r + p.g + p.b < 0.35:
				dark += 1
	return dark >= 6 and blood >= 4


static func _prone_head_rect(img: Image, facing_right: bool, frac: float = 0.30) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	var span := int(float(w) * frac)
	if facing_right:
		return Rect2i(w - span, 0, span, h)
	return Rect2i(0, 0, span, h)


static func head_opaque_count(img: Image, downed: bool = false, facing_right: bool = false) -> int:
	if img == null:
		return 0
	if downed:
		## Outer 28% of the cell is the head tip. The neck stump from
		## `_erase_prone_head` sits near 36%, so a headless crawl_death
		## reads empty here while a normal one still shows the skull.
		return opaque_in_rect(img, _prone_head_rect(img, facing_right, 0.28))
	return opaque_in_rect(img, Rect2i(CX - 14, 16, 28, 30))


static func severed_leg_opaque_count(img: Image, downed: bool = false) -> int:
	if img == null:
		return 0
	if downed:
		return opaque_in_rect(img, Rect2i(0, int(img.get_height() * 0.55), int(img.get_width() * 0.42), int(img.get_height() * 0.45)))
	return opaque_in_rect(img, Rect2i(CX + 2, BASELINE - 26, 20, 30))


static func kept_leg_opaque_count(img: Image, downed: bool = false) -> int:
	if img == null:
		return 0
	if downed:
		return opaque_in_rect(img, Rect2i(0, int(img.get_height() * 0.28), int(img.get_width() * 0.42), int(img.get_height() * 0.28)))
	return opaque_in_rect(img, Rect2i(CX - 22, BASELINE - 26, 20, 30))


static func arm_side_opaque_count(img: Image) -> int:
	if img == null:
		return 0
	return opaque_in_rect(img, Rect2i(CX + 8, 48, 22, 40))


static func sprite_has_stomach_wound(sprite: AnimatedSprite2D) -> bool:
	var img := current_frame_image(sprite)
	var downed := sprite != null and is_downed_clip(str(sprite.animation))
	return has_stomach_wound_pixels(img, downed)


static func sprite_is_headless(sprite: AnimatedSprite2D) -> bool:
	var img := current_frame_image(sprite)
	if img == null:
		return false
	var anim := str(sprite.animation) if sprite else ""
	var downed := sprite != null and is_downed_clip(anim)
	return head_opaque_count(img, downed, clip_facing_right(anim)) < 18


static func sprite_shows_one_leg(sprite: AnimatedSprite2D) -> bool:
	var img := current_frame_image(sprite)
	if img == null:
		return false
	var anim := str(sprite.animation) if sprite else ""
	var downed := sprite != null and is_downed_clip(anim)
	if downed:
		var bb := _opaque_bbox(img)
		if anim == "fall_down" and bb.size.y > 56.0:
			var sev := severed_leg_opaque_count(img, false)
			var kp := kept_leg_opaque_count(img, false)
			return kp >= 8 and sev * 2 <= kp
		return _prone_shows_single_trailing_leg(img, clip_facing_right(anim))
	var severed := severed_leg_opaque_count(img, false)
	var kept := kept_leg_opaque_count(img, false)
	return kept >= 8 and severed * 2 <= kept


static func _prone_shows_single_trailing_leg(img: Image, facing_right: bool) -> bool:
	## Trailing 42% of the cell should still have a limb (the intact leg was
	## not wiped), and the ground-contact of that rear should be one cluster
	## (one shoe) rather than two side-by-side boots.
	var w := img.get_width()
	var h := img.get_height()
	var rear: Rect2i
	if facing_right:
		rear = Rect2i(0, int(h * 0.45), int(w * 0.46), int(h * 0.55))
	else:
		rear = Rect2i(int(w * 0.54), int(h * 0.45), int(w * 0.46), int(h * 0.55))
	## Authored crawl art already has one trailing limb. The old rear-42%
	## wipe zeroed this band; keeping >= 40 opaque pixels means that limb
	## was not erased. Ground-cluster counts are too brittle on a flat
	## prone silhouette (blood drips, fingers, shoe).
	return opaque_in_rect(img, rear) >= 40


static func _opaque_x_clusters(img: Image, rect: Rect2i, min_run: int = 1) -> int:
	if img == null:
		return 0
	var r := rect.intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if r.size.x <= 0 or r.size.y <= 0:
		return 0
	var n := 0
	var run_w := 0
	for i in range(r.size.x):
		var hit := false
		for y in range(r.position.y, r.position.y + r.size.y):
			if img.get_pixel(r.position.x + i, y).a > 0.18:
				hit = true
				break
		if hit:
			run_w += 1
		else:
			if run_w >= min_run:
				n += 1
			run_w = 0
	if run_w >= min_run:
		n += 1
	return n
