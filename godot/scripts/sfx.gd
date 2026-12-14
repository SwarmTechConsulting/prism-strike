class_name Sfx
extends RefCounted
## Sound lookup by name. Loads art/audio/sfx/<name>.wav, which
## tools/audio/generate.py synthesises (original, no licence needed). Any name
## without a file falls back to the tiny in-code synth below, so a missing file
## never silences the game. Swap in recorded sounds by replacing the WAVs.

const RATE := 22050
const FOLDER := "res://art/audio/sfx/"

## Gunshots that also play a long distance tail (see game.play_sfx_local).
const TAILS := {
	"shotgun_close": "tail_heavy", "shotgun": "tail_heavy", "smg": "tail_light", "rail": "tail_rail",
	"sniper": "tail_rail", "ember": "tail_light", "pistol": "tail_light", "rivet": "tail_light", "auto": "tail_light",
}

static var _cache := {}


static func get_stream(sound: String) -> AudioStream:
	if not _cache.has(sound):
		var path := FOLDER + sound + ".wav"
		_cache[sound] = load(path) if ResourceLoader.exists(path) else _build(sound)
	return _cache[sound]


static func clear() -> void:
	_cache.clear()


static func _build(sound: String) -> AudioStreamWAV:
	match sound:
		"shotgun":
			return _render(0.32, func(t, n): return _noise(n) * exp(-t * 14.0) * 0.9 + sin(TAU * 70.0 * t) * exp(-t * 18.0) * 0.8, 0.35)
		"sniper":
			return _render(0.45, func(t, n): return sin(TAU * lerpf(2200.0, 260.0, minf(t / 0.3, 1.0)) * t) * exp(-t * 7.0) * 0.6 + _noise(n) * exp(-t * 60.0) * 0.6, 0.0)
		"auto":
			return _render(0.09, func(t, n): return _noise(n) * exp(-t * 45.0) * 0.7 + sin(TAU * 520.0 * t) * exp(-t * 50.0) * 0.4, 0.5)
		"burst":
			return _render(0.1, func(t, n): return signf(sin(TAU * 880.0 * t)) * exp(-t * 40.0) * 0.35 + _noise(n) * exp(-t * 70.0) * 0.4, 0.4)
		"drone":
			return _render(0.07, func(t, _n): return sin(TAU * 1400.0 * t) * exp(-t * 50.0) * 0.4, 0.0)
		"ability":
			return _render(0.3, func(t, _n): return sin(TAU * lerpf(300.0, 900.0, t / 0.3) * t) * (1.0 - t / 0.3) * 0.5, 0.0)
		"ultimate":
			return _render(0.8, func(t, _n): return (sin(TAU * 220.0 * t) + sin(TAU * 277.0 * t) + sin(TAU * 330.0 * t)) * minf(t * 8.0, 1.0) * exp(-t * 3.0) * 0.25, 0.0)
		"explosion":
			return _render(0.7, func(t, n): return _noise(n) * exp(-t * 6.0) * 0.8 + sin(TAU * 48.0 * t) * exp(-t * 5.0) * 0.9, 0.85)
		"hit":
			return _render(0.05, func(t, _n): return sin(TAU * 2100.0 * t) * exp(-t * 80.0) * 0.5, 0.0)
		"headshot":
			return _render(0.09, func(t, _n): return (sin(TAU * 2600.0 * t) + sin(TAU * 1300.0 * t)) * exp(-t * 45.0) * 0.35, 0.0)
		"kill":
			return _render(0.22, func(t, _n): return sin(TAU * (1200.0 if t < 0.08 else 1800.0) * t) * exp(-t * 12.0) * 0.45, 0.0)
		"hurt":
			return _render(0.14, func(t, n): return _noise(n) * exp(-t * 25.0) * 0.5, 0.8)
	return _render(0.05, func(_t, _n): return 0.0, 0.0)


## Renders `fn(t, sample_index)` into 16-bit mono PCM. `smooth` (0 to 0.95) is a
## one-pole low-pass that darkens noisy sounds.
static func _render(seconds: float, fn: Callable, smooth: float) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var prev := 0.0
	for i in count:
		var v: float = fn.call(float(i) / RATE, i)
		prev = lerpf(v, prev, smooth)
		data.encode_s16(i * 2, int(clampf(prev, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


static func _noise(i: int) -> float:
	# cheap deterministic white noise so every play of a sound is identical
	var x := (i * 1103515245 + 12345) & 0x7fffffff
	return float(x % 2001) / 1000.0 - 1.0
