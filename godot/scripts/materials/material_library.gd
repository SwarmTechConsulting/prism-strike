class_name MaterialLibrary
extends RefCounted
## PBR texture sets in art/materials/<name>/ (albedo, OpenGL normal and packed
## occlusion/roughness/metalness), fetched from CC0 ambientCG sets by
## tools/materials/fetch_cc0.py. Maps, heroes and the first-person weapons share them.

const FOLDER := "res://art/materials/"

static var _cache := {}


static func has(name: String) -> bool:
	return ResourceLoader.exists(FOLDER + name + "/albedo.jpg")


static func tex(name: String, map: String) -> Texture2D:
	var key := name + "/" + map
	if not _cache.has(key):
		var p := FOLDER + key + ".jpg"
		_cache[key] = load(p) if ResourceLoader.exists(p) else null
	return _cache[key]


## Fine surface normal used as detail on the first-person weapons.
static func detail_normal() -> Texture2D:
	return tex("pearl", "normal")


## Puts a texture set on a material. World-space triplanar by default, so pieces
## line up without UVs; object-space for things that move (heroes).
static func apply(m: StandardMaterial3D, name: String, metres: float, world := true, use_metal := false) -> bool:
	if not has(name):
		return false
	m.albedo_texture = tex(name, "albedo")
	m.normal_enabled = true
	m.normal_texture = tex(name, "normal")
	m.roughness_texture = tex(name, "orm")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = tex(name, "orm")
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.ao_light_affect = 0.4
	if use_metal:
		m.metallic_texture = tex(name, "orm")
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE / metres
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return true
