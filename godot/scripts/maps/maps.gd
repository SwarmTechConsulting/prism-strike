class_name Maps
extends RefCounted
## The map list: what the menus and the online lobby offer. Every map supports
## every mode (each one has spawns, health packs, a control zone and an escort track).

const DEFAULT := "lumen_terrace"
const LIST := [
	{
		"id": "lumen_terrace",
		"name": "Lumen Terrace",
		"tagline": "Rooftop at twilight",
		"description": "A white rooftop arena over a neon city. A skywalk on the west, a covered hall on the east and a prism monolith in the middle.",
		"accent": "#67e8f9",
	},
	{
		"id": "halo_crescent",
		"name": "Halo Crescent",
		"tagline": "Megastructure ring",
		"description": "A curved terrace wrapped round an open light well, under giant white arches. Glass bridges cross to the hub; mind the drop.",
		"accent": "#c4b5fd",
	},
	{
		"id": "neon_vault",
		"name": "Neon Vault",
		"tagline": "Indoor neon arena",
		"description": "An esports hall under neon rigs. A round stage in the middle, catwalks down both sides and the crowd behind the glass.",
		"accent": "#ff4fd8",
	},
]


static func ids() -> Array[String]:
	var out: Array[String] = []
	for m in LIST:
		out.append(m.id)
	return out


static func info(id: String) -> Dictionary:
	for m in LIST:
		if m.id == id:
			return m
	return LIST[0]


static func create(id: String) -> MapBase:
	match id:
		"halo_crescent":
			return HaloCrescent.new()
		"neon_vault":
			return NeonVault.new()
	return LumenTerrace.new()


## A preview image for menu cards (art/maps/<id>.jpg), or null if there is none yet.
static func preview(id: String) -> Texture2D:
	var path := "res://art/maps/%s.jpg" % id
	return load(path) if ResourceLoader.exists(path) else null
