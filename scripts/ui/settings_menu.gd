extends Control

var from_pause: bool = false
var master_s: HSlider
var music_s: HSlider
var sfx_s: HSlider
var full_cb: CheckBox
var vsync_cb: CheckBox
var res_opt: OptionButton


func _ready() -> void:
	ThemeUtil.paint_root(self)
	ThemeUtil.label(self, "SETTINGS", Vector2(80, 50), 32, ThemeUtil.AMBER)
	ThemeUtil.label(self, "Volume buses and display. Changes apply immediately.", Vector2(80, 96), 14, ThemeUtil.DIM)
	ThemeUtil.label(self, "Master", Vector2(80, 150), 16)
	master_s = _slider(Vector2(80, 176), SettingsManager.master_volume)
	master_s.name = "MasterSlider"
	master_s.value_changed.connect(func(v): SettingsManager.set_master(v))
	ThemeUtil.label(self, "Music", Vector2(80, 230), 16)
	music_s = _slider(Vector2(80, 256), SettingsManager.music_volume)
	music_s.name = "MusicSlider"
	music_s.value_changed.connect(func(v): SettingsManager.set_music(v))
	ThemeUtil.label(self, "SFX", Vector2(80, 310), 16)
	sfx_s = _slider(Vector2(80, 336), SettingsManager.sfx_volume)
	sfx_s.name = "SfxSlider"
	sfx_s.value_changed.connect(func(v): SettingsManager.set_sfx(v))
	full_cb = CheckBox.new()
	full_cb.text = "Fullscreen"
	full_cb.button_pressed = SettingsManager.fullscreen
	full_cb.position = Vector2(80, 400)
	full_cb.name = "FullscreenToggle"
	full_cb.toggled.connect(func(v): SettingsManager.set_fullscreen(v))
	add_child(full_cb)
	vsync_cb = CheckBox.new()
	vsync_cb.text = "VSync"
	vsync_cb.button_pressed = SettingsManager.vsync
	vsync_cb.position = Vector2(80, 440)
	vsync_cb.name = "VsyncToggle"
	vsync_cb.toggled.connect(func(v): SettingsManager.set_vsync(v))
	add_child(vsync_cb)
	ThemeUtil.label(self, "Resolution", Vector2(80, 490), 16)
	res_opt = OptionButton.new()
	res_opt.position = Vector2(80, 516)
	res_opt.size = Vector2(240, 32)
	res_opt.name = "ResolutionOption"
	for r in SettingsManager.RESOLUTIONS:
		res_opt.add_item("%d x %d" % [r.x, r.y])
		if r == SettingsManager.resolution:
			res_opt.selected = res_opt.item_count - 1
	res_opt.item_selected.connect(func(i): SettingsManager.set_resolution(SettingsManager.RESOLUTIONS[i]))
	add_child(res_opt)
	var save_btn := ThemeUtil.button(self, "Save", Vector2(80, 580), Vector2(160, 40))
	save_btn.name = "SaveButton"
	save_btn.pressed.connect(func(): SettingsManager.save_settings())
	var back := ThemeUtil.button(self, "Back", Vector2(260, 580), Vector2(160, 40))
	back.name = "BackButton"
	back.pressed.connect(_back)


func _slider(pos: Vector2, value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 1
	s.step = 0.01
	s.value = value
	s.position = pos
	s.size = Vector2(360, 24)
	add_child(s)
	return s


func _back() -> void:
	if from_pause:
		queue_free()
		return
	get_tree().change_scene_to_file("res://scenes/ui/main_menu.tscn")
