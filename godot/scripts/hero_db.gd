extends Node
## Loads hero and mode data exported from the web app (src/lib/game/heroes.js
## and modes.js) so the Base44 hub and the Godot client share one source of truth.

var heroes: Dictionary = {}
var classes: Dictionary = {}
var modes: Dictionary = {}
## How each hero's weapon feels (viewmodel, recoil, tracer, sound): data/weapon_feel.json.
var feel: Dictionary = {}

## Hero select order: fighters, mages, healers.
const PLAYABLE := ["bulwark", "nova", "prism", "cinder", "aegis", "gearwork"]


func _ready() -> void:
	var hero_data: Dictionary = _load_json("res://data/heroes.json")
	classes = hero_data.get("classes", {})
	for h in hero_data.get("heroes", []):
		heroes[h["id"]] = h
	for m in _load_json("res://data/modes.json").get("modes", []):
		modes[m["id"]] = m
	feel = _load_json("res://data/weapon_feel.json")


func get_hero(id: String) -> Dictionary:
	return heroes.get(id, heroes.get("bulwark", {}))


func get_feel(hero_id: String) -> Dictionary:
	return feel.get(hero_id, feel.get("bulwark", {}))


func get_mode(id: String) -> Dictionary:
	return modes.get(id, modes.get("tdm", {}))


func _load_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("HeroDB: cannot open %s" % path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}
