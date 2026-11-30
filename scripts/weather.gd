## Deszcz (cząsteczki podążające za kamerą), rozbryzgi, błyskawice i proceduralny szum deszczu/grzmotów.
extends Node3D

var moon: DirectionalLight3D
var environment: Environment
var follow: Node3D

var _moon_energy := 0.0
var _ambient_energy := 0.0
var _next_lightning := 12.0
var _thunder_delay := -1.0
var _thunder_amp := 0.0

var _playback: AudioStreamGeneratorPlayback
var _lp := [0.0, 0.0]
var _lp2 := [0.0, 0.0]
var _brown := [0.0, 0.0]
var _drip := [0.0, 0.0]


func _ready() -> void:
	_moon_energy = moon.light_energy
	_ambient_energy = environment.ambient_light_energy
	_next_lightning = randf_range(8.0, 20.0)
	_build_rain()
	_build_splashes()
	_build_audio()


func _build_rain() -> void:
	var p := GPUParticles3D.new()
	p.amount = 3000
	p.lifetime = 0.6
	p.preprocess = 1.0
	p.position = Vector3(0, 13, 0)
	p.visibility_aabb = AABB(Vector3(-40, -16, -40), Vector3(80, 20, 80))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(30, 0.5, 30)
	m.direction = Vector3(0.12, -1.0, 0.06)
	m.spread = 1.5
	m.initial_velocity_min = 22.0
	m.initial_velocity_max = 27.0
	m.gravity = Vector3(0, -4, 0)
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.8)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.6, 0.7, 0.9, 0.22)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.billboard_keep_scale = true
	q.material = mat
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func _build_splashes() -> void:
	var p := GPUParticles3D.new()
	p.amount = 1000
	p.lifetime = 0.35
	p.preprocess = 0.5
	p.position = Vector3(0, 0.08, 0)
	p.visibility_aabb = AABB(Vector3(-35, -1, -35), Vector3(70, 3, 70))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = Vector3(28, 0.0, 28)
	m.direction = Vector3.UP
	m.spread = 55.0
	m.initial_velocity_min = 0.8
	m.initial_velocity_max = 1.8
	m.gravity = Vector3(0, -9, 0)
	m.scale_min = 0.5
	m.scale_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	var ct := CurveTexture.new()
	ct.curve = curve
	m.scale_curve = ct
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.8, 1.0, 0.35)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	q.material = mat
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func _build_audio() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.25
	var player := AudioStreamPlayer.new()
	player.stream = gen
	player.volume_db = -6.0
	add_child(player)
	player.play()
	_playback = player.get_stream_playback() as AudioStreamGeneratorPlayback


func _process(delta: float) -> void:
	if follow:
		global_position = follow.global_position

	_next_lightning -= delta
	if _next_lightning <= 0.0:
		_next_lightning = randf_range(14.0, 40.0)
		_lightning()

	if _thunder_delay > 0.0:
		_thunder_delay -= delta
		if _thunder_delay <= 0.0:
			_thunder_amp = randf_range(0.6, 1.0)

	_fill_audio()


func _lightning() -> void:
	var tw := create_tween()
	var peaks := [randf_range(2.0, 4.0), 0.3, randf_range(1.5, 3.5), randf_range(0.5, 1.0)]
	for e in peaks:
		tw.tween_callback(_set_flash.bind(e))
		tw.tween_interval(randf_range(0.04, 0.12))
	tw.tween_method(_set_flash, 1.0, 0.0, 0.6)
	_thunder_delay = randf_range(0.8, 3.0)


func _set_flash(k: float) -> void:
	moon.light_energy = _moon_energy + k * 1.6
	environment.ambient_light_energy = _ambient_energy + k * 0.9


func _fill_audio() -> void:
	if _playback == null:
		return
	var frames := _playback.get_frames_available()
	var thunder_decay := pow(0.99995, 1.0)
	for i in frames:
		var out := [0.0, 0.0]
		for c in 2:
			var w := randf() * 2.0 - 1.0
			_lp[c] += (w - _lp[c]) * 0.45
			_lp2[c] += (_lp[c] - _lp2[c]) * 0.25
			var rain: float = (_lp[c] - _lp2[c]) * 0.55 + _lp2[c] * 0.25
			if randf() < 0.0015:
				_drip[c] = randf_range(0.2, 0.5)
			_drip[c] *= 0.93
			rain += _drip[c] * (randf() * 2.0 - 1.0)
			_brown[c] = clampf(_brown[c] * 0.998 + w * 0.025, -1.0, 1.0)
			out[c] = rain * 0.5 + _brown[c] * _thunder_amp * 1.6
		_thunder_amp *= thunder_decay
		_playback.push_frame(Vector2(out[0], out[1]))
