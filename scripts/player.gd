## Postać gracza: ruch WASD względem kamery (NavigationAgent3D zostaje dla trybu testowego --walk).
## Postać w płaszczu z kapturem, twarz zawsze ukryta pod parasolem; w lewej ręce broń.
## Kolor parasola (jedyna personalizacja) i wybrana broń zapisują się w user://settings.cfg.
extends CharacterBody3D

const Figure = preload("res://scripts/figure.gd")
const Footsteps = preload("res://scripts/footsteps.gd")
const SwordCombat = preload("res://scripts/sword_combat.gd")
const PistolCombat = preload("res://scripts/pistol_combat.gd")
const SETTINGS_PATH := "user://settings.cfg"

const UMBRELLA_COLORS := [
	["bordowy", Color(0.55, 0.04, 0.07)],
	["czarny", Color(0.03, 0.03, 0.035)],
	["neonowy róż", Color(0.85, 0.1, 0.45)],
	["cyjan", Color(0.05, 0.6, 0.75)],
	["żółty", Color(0.85, 0.65, 0.08)],
	["butelkowa zieleń", Color(0.04, 0.32, 0.18)],
	["fiolet", Color(0.3, 0.15, 0.7)],
	["biały", Color(0.8, 0.82, 0.86)],
]

signal avatar_changed(message: String)
signal health_changed(hp: float, max_hp: float, damaged: bool)
signal died
signal respawned

const MAX_HP := 100.0
const RESPAWN_TIME := 2.5
## po trafieniu krótka nietykalność, żeby kilku przeciwników nie zbiło gracza w jednej klatce
const INVULN_TIME := 0.45

@export var walk_speed := 3.0
@export var run_multiplier := 2.2

var agent: NavigationAgent3D
var visual: Node3D
var flashlight: SpotLight3D
var footsteps: Node
var combat: Node
var gun: Node
## kamera z widoku pikselowego (żyje w SubViewporcie, więc nie ma jej w get_viewport())
var camera: Camera3D
var rim: OmniLight3D
var umbrella_index := 0
var weapon: int = Figure.Weapon.SWORD
var hp := MAX_HP
var alive := true
var spawn_point := Vector3.ZERO
var _invuln := 0.0
var _heal_audio: AudioStreamPlayer
var _dead_t := 0.0
var _knock := Vector3.ZERO
var _has_target := false
var _phase := 0.0
var _step := 0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 8
	spawn_point = position
	floor_max_angle = deg_to_rad(50)

	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	shape.shape = cap
	shape.position.y = 0.9
	add_child(shape)

	_load_settings()
	visual = Figure.build(Color(0.16, 0.15, 0.17), UMBRELLA_COLORS[umbrella_index][1], false, true)
	add_child(visual)
	Figure.set_weapon(visual, weapon)
	footsteps = Footsteps.new()
	add_child(footsteps)
	_heal_audio = AudioStreamPlayer.new()
	_heal_audio.stream = _make_heal_chime()
	_heal_audio.volume_db = -10.0
	add_child(_heal_audio)
	combat = SwordCombat.new()
	combat.figure = visual
	add_child(combat)
	gun = PistolCombat.new()
	gun.figure = visual
	add_child(gun)

	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.6
	agent.target_desired_distance = 0.35
	agent.radius = 0.5
	agent.height = 1.8
	agent.path_max_distance = 3.0
	add_child(agent)

	# delikatne światło "postaciowe", żeby gracz był czytelny w ciemnych zaułkach
	# stoi od strony kamery, pod parasolem, żeby płaszcz i broń odcinały się od tła
	rim = OmniLight3D.new()
	rim.top_level = true
	rim.light_color = Color(0.6, 0.7, 1.0)
	rim.light_energy = 1.4
	rim.omni_range = 4.0
	rim.light_specular = 0.2
	add_child(rim)

	flashlight = SpotLight3D.new()
	flashlight.position = Vector3(0.2, 1.3, -0.2)
	flashlight.rotation.x = deg_to_rad(-14)
	flashlight.light_color = Color(1.0, 0.95, 0.85)
	flashlight.light_energy = 6.0
	flashlight.spot_range = 18.0
	flashlight.spot_angle = 24.0
	flashlight.shadow_enabled = true
	flashlight.light_volumetric_fog_energy = 2.0
	flashlight.visible = false
	visual.add_child(flashlight)


func set_destination(p: Vector3) -> void:
	if not alive:
		return
	agent.target_position = p
	_has_target = true


func toggle_flashlight() -> void:
	flashlight.visible = not flashlight.visible


func cycle_umbrella_color() -> void:
	umbrella_index = (umbrella_index + 1) % UMBRELLA_COLORS.size()
	Figure.set_umbrella_color(visual, UMBRELLA_COLORS[umbrella_index][1])
	_save_settings()
	avatar_changed.emit("parasol: %s" % UMBRELLA_COLORS[umbrella_index][0])


func select_weapon(kind: int) -> void:
	weapon = kind
	Figure.set_weapon(visual, weapon)
	_save_settings()
	avatar_changed.emit("broń: %s" % Figure.WEAPON_NAMES[weapon])


## Następna (step = 1) lub poprzednia (step = -1) broń, w kółko.
func cycle_weapon(step: int) -> void:
	var kinds := [Figure.Weapon.SWORD, Figure.Weapon.PISTOL]
	var i := maxi(kinds.find(weapon), 0)
	select_weapon(kinds[posmod(i + step, kinds.size())])


## Podstawowy atak w stronę punktu na ziemi: cięcie (combo) albo strzał.
func attack_at(point) -> bool:
	if not alive:
		return true
	match weapon:
		Figure.Weapon.SWORD:
			_has_target = false
			combat.attack(_dir_to(point))
			return true
		Figure.Weapon.PISTOL:
			_has_target = false
			gun.fire(_dir_to(point))
			return true
	return false


## Umiejętność „Wir”.
func skill_at(point) -> bool:
	if not alive:
		return true
	if weapon != Figure.Weapon.SWORD:
		return false
	# Wir nie przerywa marszu: kręci się w kierunku ruchu albo w stronę kursora
	var flat := Vector3(velocity.x, 0, velocity.z)
	return combat.skill(flat.normalized() if flat.length() > 0.5 else _dir_to(point))


func _dir_to(point) -> Vector3:
	if point == null:
		return Vector3(-sin(visual.rotation.y), 0, -cos(visual.rotation.y))
	var d: Vector3 = point - global_position
	d.y = 0.0
	return d.normalized()


## Obrażenia od przeciwnika (z kierunku `dir`, w którym leci cios).
func take_damage(amount: float, dir: Vector3) -> void:
	if not alive or _invuln > 0.0:
		return
	hp = maxf(hp - amount, 0.0)
	_invuln = INVULN_TIME
	dir.y = 0.0
	_knock = dir.normalized() * 6.0
	health_changed.emit(hp, MAX_HP, true)
	if hp <= 0.0:
		_die()


## Leczenie (np. podniesione serduszko).
func heal(amount: float) -> void:
	if not alive:
		return
	hp = minf(hp + amount, MAX_HP)
	health_changed.emit(hp, MAX_HP, false)
	_heal_audio.play()


## Radosne „plum-plum” przy leczeniu: szybkie wznoszące arpeggio (C–E–G–C)
## z dzwonkową barwą (sinus + oktawa + lekki alikwot) i krótkim pogłosem z echa.
func _make_heal_chime() -> AudioStreamWAV:
	const RATE := 22050
	const NOTES := [523.25, 659.25, 783.99, 1046.5]
	const STEP := 0.07
	var length := int(RATE * 0.75)
	var buf := PackedFloat32Array()
	buf.resize(length)
	for n in NOTES.size():
		var f: float = NOTES[n]
		var start := int(n * STEP * RATE)
		# ostatnia nuta wybrzmiewa dłużej
		var decay := 7.0 if n == NOTES.size() - 1 else 14.0
		for i in range(start, length):
			var t := float(i - start) / RATE
			var env := (1.0 - exp(-t * 600.0)) * exp(-t * decay)
			if env < 0.0005 and t > 0.05:
				break
			var v := sin(TAU * f * t) + 0.35 * sin(TAU * f * 2.0 * t) * exp(-t * 20.0) \
				+ 0.12 * sin(TAU * f * 3.0 * t) * exp(-t * 35.0)
			buf[i] += v * env * 0.32
	# delikatne echo, żeby nie brzmiało sucho
	var echo := int(RATE * 0.11)
	for i in range(echo, length):
		buf[i] += buf[i - echo] * 0.25
	var data := PackedByteArray()
	data.resize(length * 2)
	for i in length:
		# łagodne wyciszenie na końcu
		var fade := clampf(float(length - i) / (RATE * 0.05), 0.0, 1.0)
		data.encode_s16(i * 2, int(clampf(buf[i] * fade, -1.0, 1.0) * 32767.0 * 0.85))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	return wav


func _die() -> void:
	alive = false
	_dead_t = 0.0
	_has_target = false
	died.emit()


func _respawn() -> void:
	alive = true
	hp = MAX_HP
	global_position = spawn_point
	velocity = Vector3.ZERO
	_knock = Vector3.ZERO
	_invuln = 1.5
	var body := visual.get_node("Body") as Node3D
	body.rotation = Vector3.ZERO
	body.position = Vector3.ZERO
	health_changed.emit(hp, MAX_HP, false)
	respawned.emit()


## Upadek: postać przewraca się na plecy, parasol wypada z ręki.
func _dead_process(delta: float) -> void:
	_dead_t += delta
	var body := visual.get_node("Body") as Node3D
	var k := clampf(_dead_t / 0.5, 0.0, 1.0)
	k = 1.0 - pow(1.0 - k, 3.0)
	body.rotation.x = lerpf(0.0, 1.45, k)
	body.position.y = lerpf(0.0, 0.25, k)
	_knock *= exp(-6.0 * delta)
	velocity = Vector3(_knock.x, -0.5, _knock.z)
	move_and_slide()
	if _dead_t > RESPAWN_TIME:
		_respawn()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	umbrella_index = clampi(int(cfg.get_value("avatar", "umbrella", 0)), 0, UMBRELLA_COLORS.size() - 1)
	weapon = clampi(int(cfg.get_value("avatar", "weapon", weapon)), 0, Figure.Weapon.size() - 1)


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("avatar", "umbrella", umbrella_index)
	cfg.set_value("avatar", "weapon", weapon)
	cfg.save(SETTINGS_PATH)


func _physics_process(delta: float) -> void:
	if not alive:
		_dead_process(delta)
		return
	_invuln = maxf(_invuln - delta, 0.0)
	_knock *= exp(-10.0 * delta)
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var dir := Vector3.ZERO

	if input_dir.length() > 0.1 and camera:
		_has_target = false
		var cam := camera
		var fwd := -cam.global_transform.basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var right := cam.global_transform.basis.x
		right.y = 0.0
		right = right.normalized()
		dir = (right * input_dir.x - fwd * input_dir.y).normalized()
	elif _has_target:
		if agent.is_navigation_finished():
			_has_target = false
		else:
			var to_next := agent.get_next_path_position() - global_position
			to_next.y = 0.0
			if to_next.length() > 0.05:
				dir = to_next.normalized()

	var running := Input.is_action_pressed("run")
	var speed := walk_speed * (run_multiplier if running else 1.0)
	var target_vel := dir * speed
	# cios z miejsca blokuje ruch; Wir (mobile) pozwala dalej iść i biec
	var attacking: bool = (combat.active and not combat.mobile) or gun.active
	if attacking:
		# w trakcie ciosu postać nie idzie, tylko robi krótki wypad do przodu
		_has_target = false
		var lunge: Vector3 = combat.lunge_velocity()
		velocity.x = lunge.x
		velocity.z = lunge.z
	else:
		velocity.x = lerpf(velocity.x, target_vel.x, 1.0 - exp(-14.0 * delta))
		velocity.z = lerpf(velocity.z, target_vel.z, 1.0 - exp(-14.0 * delta))
	velocity.x += _knock.x * delta * 10.0
	velocity.z += _knock.z * delta * 10.0
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 20.0 * delta
	move_and_slide()

	var flat := Vector2(velocity.x, velocity.z)
	if dir != Vector3.ZERO and not attacking:
		gun.cancel_aim()
	if flat.length() > 0.3 and not combat.active and not gun.aiming:
		var yaw := atan2(-flat.x, -flat.y)
		visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp(-12.0 * delta))
	if camera:
		var to_cam := camera.global_position - global_position
		to_cam.y = 0.0
		rim.global_position = global_position + to_cam.normalized() * 1.3 + Vector3(0, 1.5, 0)
	_phase = Figure.animate(visual, _phase, 0.0 if attacking else flat.length(), delta, walk_speed, walk_speed * run_multiplier)
	combat.update(delta)
	gun.update(delta)
	var step := Figure.step_index(_phase)
	if step != _step:
		_step = step
		if is_on_floor():
			footsteps.play(running and flat.length() > walk_speed * 1.2)
