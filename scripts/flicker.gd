## Migotanie neonów / zepsutych latarni (mode 0) albo miarowe mruganie (mode 1).
extends Node3D

var mode := 0
var lights: Array[Light3D] = []
var materials: Array[StandardMaterial3D] = []
var labels: Array[Label3D] = []

var _light_base: Array[float] = []
var _mat_base: Array[float] = []
var _label_base: Array[Color] = []
var _timer := 0.0
var _burst := 0.0
var _time := 0.0


func _ready() -> void:
	for l in lights:
		_light_base.append(l.light_energy)
	for m in materials:
		_mat_base.append(m.emission_energy_multiplier)
	for lb in labels:
		_label_base.append(lb.modulate)
	_time = randf() * 10.0
	_timer = randf_range(1.0, 6.0)


func _apply(k: float) -> void:
	for i in lights.size():
		lights[i].light_energy = _light_base[i] * k
	for i in materials.size():
		materials[i].emission_energy_multiplier = _mat_base[i] * k
	for i in labels.size():
		var c := _label_base[i]
		labels[i].modulate = Color(c.r * k + 0.04, c.g * k + 0.04, c.b * k + 0.04, c.a)


func _process(delta: float) -> void:
	_time += delta
	if mode == 1:
		_apply(1.0 if fmod(_time, 1.6) < 0.18 else 0.0)
		return
	_timer -= delta
	if _burst > 0.0:
		_burst -= delta
		_apply(1.0 if randf() > 0.45 else randf_range(0.0, 0.2))
		if _burst <= 0.0:
			_apply(1.0)
	elif _timer <= 0.0:
		_burst = randf_range(0.15, 1.2)
		_timer = randf_range(1.5, 8.0)
