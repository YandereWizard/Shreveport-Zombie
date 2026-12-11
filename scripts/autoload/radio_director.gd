extends Node

signal radio_toggled(on: bool)
signal broadcast_changed(entry: Dictionary)

var on: bool = false
var index: int = 0
var current: Dictionary = {}


func toggle() -> void:
	set_on(not on)


func set_on(v: bool) -> void:
	on = v
	if on:
		AudioDirector.play("radio_static")
		show_index(index)
	radio_toggled.emit(on)


func next() -> void:
	index = (index + 1) % max(Catalog.radio_lines.size(), 1)
	show_index(index)


func show_index(i: int) -> void:
	if Catalog.radio_lines.is_empty():
		current = {"title": "Dead air", "body": "Nothing but static from Shreveport."}
	else:
		current = Catalog.radio_lines[i % Catalog.radio_lines.size()]
	broadcast_changed.emit(current)
