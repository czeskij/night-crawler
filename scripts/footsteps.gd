## Delikatne, mokre kroki: kilka krótkich próbek generowanych przy starcie
## (stłumione uderzenie obcasa + chlupnięcie wody), odtwarzanych z losową wysokością.
extends Node

const MIX_RATE := 22050
const VARIANTS := 6

var _samples: Array[AudioStreamWAV] = []
var _player: AudioStreamPlayer


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in VARIANTS:
		_samples.append(_make_step(rng))
	_player = AudioStreamPlayer.new()
	_player.max_polyphony = 4
	add_child(_player)


func play(running := false) -> void:
	_player.stream = _samples[randi() % _samples.size()]
	_player.pitch_scale = randf_range(0.88, 1.12) * (1.08 if running else 1.0)
	_player.volume_db = (-13.0 if running else -17.0) + randf_range(-1.5, 1.0)
	_player.play()


func _make_step(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var length := int(MIX_RATE * 0.22)
	var data := PackedByteArray()
	data.resize(length * 2)
	var thump_hz := rng.randf_range(70.0, 95.0)
	var splash_delay := rng.randf_range(0.008, 0.02)
	var lp := 0.0
	var lp2 := 0.0
	var drop := 0.0
	for i in length:
		var t := float(i) / MIX_RATE
		# głuche uderzenie obcasa
		var thump := sin(TAU * thump_hz * t) * exp(-t * 38.0) * 0.55
		# chlupnięcie: szum pasmowy z szybkim narastaniem i zanikiem
		var n := rng.randf() * 2.0 - 1.0
		lp += (n - lp) * 0.35
		lp2 += (lp - lp2) * 0.12
		var band := lp - lp2
		var ts := maxf(t - splash_delay, 0.0)
		var env := (1.0 - exp(-ts * 400.0)) * exp(-ts * 22.0) if t >= splash_delay else 0.0
		var splash := band * env * 0.9
		# pojedyncze kropelki
		if rng.randf() < 0.0012 and t < 0.12:
			drop = rng.randf_range(0.15, 0.3)
		drop *= 0.9
		var s := clampf(thump + splash + drop * n, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0 * 0.8))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
