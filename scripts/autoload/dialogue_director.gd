extends Node

signal line_spoken(speaker: String, text: String)

var last_line: String = ""
var last_speaker: String = ""
var history: Array = []

const CONVICT_PAGER := [
	"Pager just buzzed. 'Stay inside.' Yeah, no kidding. Real timely.",
	"That's the third page from a number that doesn't exist anymore.",
	"If this thing starts playing hold music I'm throwing it in the yard.",
	"Beep all you want. Nobody's coming to pick me up. I already did my time.",
]

const CONVICT := [
	"I got out on a Tuesday. World ended on a Wednesday. That's a hell of a parole plan.",
	"Don't look at me like that. I stole cars, not people.",
	"Keep the porch light. Kill the rest. They hunt like drunks — toward anything warm.",
	"If I go down, don't do a speech. Just take the mag off my belt.",
]

const MIKE := [
	"This is my street. Dead or not, they don't get the porch.",
	"I used to yell at kids for cutting through the yard. I'd take that job back.",
	"Big man, big mouth, same shotgun. Don't make it a personality test.",
	"You hold that lane. I hold this one. We argue about it in the morning.",
]

const SHARED := [
	"Highland's quiet in the wrong way. No dogs. That's the tell.",
	"Caddo Corner still has a sale banner. Ten percent off the apocalypse.",
]


func speak(speaker: String, text: String) -> void:
	last_speaker = speaker
	last_line = text
	history.append({"speaker": speaker, "text": text})
	if history.size() > 24:
		history.pop_front()
	line_spoken.emit(speaker, text)


func convict_pager() -> void:
	speak("The Convict", CONVICT_PAGER[randi() % CONVICT_PAGER.size()])


func line_for(character_id: String, _event: String = "") -> String:
	if character_id == "convict":
		return CONVICT[randi() % CONVICT.size()]
	if character_id == "big_mike":
		return MIKE[randi() % MIKE.size()]
	return SHARED[randi() % SHARED.size()]


func night_start_banter() -> void:
	var ids: Array = []
	for p in Net.players.values():
		ids.append(str(p.get("character", "")))
	if "convict" in ids:
		speak("The Convict", CONVICT[0] if GameState.night_index == 1 else CONVICT[2])
	if "big_mike" in ids:
		speak("Big Mike", MIKE[0] if GameState.night_index == 1 else MIKE[3])


func barricade_comment(pct: float) -> void:
	if pct <= 25.0:
		speak("Big Mike", "That's not a barricade anymore. That's a suggestion.")
	elif pct <= 50.0:
		speak("The Convict", "Furniture's having a worse night than we are.")
