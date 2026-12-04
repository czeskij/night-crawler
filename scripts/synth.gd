class_name Synth
extends RefCounted
## Wspólna końcówka proceduralnych dźwięków: zamienia próbki na gotowy strumień audio.


## Mono, 16 bitów. Próbki są przycinane do -1..1 i mnożone przez `gain`.
static func to_wav(samples: PackedFloat32Array, rate: int, gain := 1.0) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0 * gain))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav
