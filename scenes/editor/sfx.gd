class_name Sfx
extends Node
## Sound effects, synthesised at start-up (no audio files): lever click, breaker trip clack,
## electric shock buzz, WAGO snap and the rest. play(name) with a name from SOUNDS.
## Muting is remembered in user://settings.cfg.

const RATE: int = 22050
const VOICES: int = 6
const SETTINGS_PATH: String = "user://settings.cfg"
const SOUNDS: Array[String] = ["switch", "trip", "shock", "place", "cable", "snap", "unsnap", "remove", "refuse", "sizzle"]

var muted: bool = false
var _streams: Dictionary = {}  # name -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 7  # same sounds every run
	for i: int in VOICES:
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	for n: String in SOUNDS:
		_streams[n] = _wav(_synth(n))
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		muted = bool(cfg.get_value("audio", "muted", false))


func play(sound_name: String) -> void:
	if muted or not _streams.has(sound_name):
		return
	var p: AudioStreamPlayer = _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = _streams[sound_name]
	p.play()


func set_muted(on: bool) -> void:
	muted = on
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("audio", "muted", muted)
	cfg.save(SETTINGS_PATH)


# ---- synthesis: each returns mono samples in -1..1 ----

func _synth(sound_name: String) -> PackedFloat32Array:
	match sound_name:
		"switch":  # mechanical lever: sharp click plus a short plastic body knock
			return _mix([_click(0.0, 0.8, 3000.0), _tone(0.0, 0.03, 180.0, 0.5, 60.0), _click(0.018, 0.35, 2200.0)], 0.07)
		"trip":  # breaker trip: loud clack, low thump, spring ring
			return _mix([_click(0.0, 1.0, 2600.0), _noise(0.0, 0.025, 0.9, 120.0),
				_tone(0.0, 0.12, 110.0, 0.9, 25.0), _tone(0.005, 0.18, 950.0, 0.15, 18.0),
				_click(0.03, 0.5, 1800.0)], 0.22)
		"shock":  # 50 Hz mains buzz with crackle
			return _mix([_buzz(0.0, 0.5, 100.0, 0.55), _crackle(0.0, 0.5, 0.7)], 0.5)
		"place":  # soft pop, falling pitch
			return _mix([_sweep(0.0, 0.08, 420.0, 140.0, 0.7)], 0.09)
		"cable":  # two quick taps (staples)
			return _mix([_click(0.0, 0.6, 1400.0), _tone(0.0, 0.04, 300.0, 0.4, 70.0),
				_click(0.07, 0.6, 1400.0), _tone(0.07, 0.04, 300.0, 0.4, 70.0)], 0.13)
		"snap":  # WAGO lever closing
			return _mix([_click(0.0, 0.7, 4200.0), _tone(0.0, 0.025, 2400.0, 0.35, 120.0)], 0.04)
		"unsnap":
			return _mix([_click(0.0, 0.5, 2600.0), _tone(0.0, 0.03, 1300.0, 0.3, 90.0)], 0.045)
		"remove":  # low falling thud
			return _mix([_sweep(0.0, 0.14, 260.0, 60.0, 0.8), _noise(0.0, 0.02, 0.3, 150.0)], 0.15)
		"refuse":  # two short low beeps
			return _mix([_square(0.0, 0.07, 190.0, 0.35), _square(0.1, 0.07, 160.0, 0.35)], 0.18)
		"sizzle":  # burning insulation
			return _mix([_crackle(0.0, 0.7, 0.45), _noise(0.0, 0.7, 0.25, 4.0)], 0.7)
	return PackedFloat32Array()


func _mix(parts: Array, length: float) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(int(length * RATE))
	for part: Dictionary in parts:
		var start: int = int(float(part["t"]) * RATE)
		var data: PackedFloat32Array = part["d"]
		for i: int in data.size():
			if start + i < out.size():
				out[start + i] += data[i]
	for i: int in out.size():
		out[i] = clampf(out[i], -1.0, 1.0)
	return out


func _env(i: int, decay: float) -> float:
	return exp(-float(i) / RATE * decay)


## Very short filtered noise burst: the edge of a click.
func _click(t: float, amp: float, bright: float) -> Dictionary:
	var n: int = int(0.006 * RATE)
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(n)
	var last: float = 0.0
	var k: float = clampf(bright / RATE * 6.0, 0.05, 1.0)
	for i: int in n:
		last += (_rng.randf_range(-1.0, 1.0) - last) * k
		d[i] = last * amp * _env(i, 900.0) * 2.0
	return {"t": t, "d": d}


func _tone(t: float, dur: float, freq: float, amp: float, decay: float) -> Dictionary:
	var n: int = int(dur * RATE)
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(n)
	for i: int in n:
		d[i] = sin(TAU * freq * i / RATE) * amp * _env(i, decay)
	return {"t": t, "d": d}


func _sweep(t: float, dur: float, f0: float, f1: float, amp: float) -> Dictionary:
	var n: int = int(dur * RATE)
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(n)
	var phase: float = 0.0
	for i: int in n:
		var f: float = lerpf(f0, f1, float(i) / n)
		phase += TAU * f / RATE
		d[i] = sin(phase) * amp * (1.0 - float(i) / n)
	return {"t": t, "d": d}


func _noise(t: float, dur: float, amp: float, decay: float) -> Dictionary:
	var n: int = int(dur * RATE)
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(n)
	for i: int in n:
		d[i] = _rng.randf_range(-1.0, 1.0) * amp * _env(i, decay)
	return {"t": t, "d": d}


func _square(t: float, dur: float, freq: float, amp: float) -> Dictionary:
	var n: int = int(dur * RATE)
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(n)
	for i: int in n:
		var edge: float = minf(1.0, minf(i, n - i) / (0.004 * RATE))  # no hard start/stop pops
		d[i] = (1.0 if fmod(freq * i / RATE, 1.0) < 0.5 else -1.0) * amp * edge
	return {"t": t, "d": d}


## Mains buzz: a rich 100 Hz wave (the hum of 50 Hz current), fading at the ends.
func _buzz(t: float, dur: float, freq: float, amp: float) -> Dictionary:
	var n: int = int(dur * RATE)
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(n)
	for i: int in n:
		var x: float = TAU * freq * i / RATE
		var w: float = sin(x) + 0.5 * sin(2.0 * x) + 0.33 * sin(3.0 * x) + 0.25 * sin(5.0 * x)
		var edge: float = minf(1.0, minf(i, n - i) / (0.02 * RATE))
		d[i] = w * 0.45 * amp * edge
	return {"t": t, "d": d}


## Random sharp sparks.
func _crackle(t: float, dur: float, amp: float) -> Dictionary:
	var n: int = int(dur * RATE)
	var d: PackedFloat32Array = PackedFloat32Array()
	d.resize(n)
	var spark: float = 0.0
	for i: int in n:
		if _rng.randf() < 0.004:
			spark = _rng.randf_range(0.5, 1.0)
		spark *= 0.93
		d[i] = _rng.randf_range(-1.0, 1.0) * spark * amp
	return {"t": t, "d": d}


func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i: int in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w: AudioStreamWAV = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	return w
