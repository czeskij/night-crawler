## Walka mieczem (miecz jest w lewej ręce postaci):
## - combo na prawy przycisk myszy: cięcie skośne → poziome → cios z góry,
##   kolejne kliknięcie w trakcie ciosu przechodzi do następnego;
## - umiejętność „Wir” na Spację: obrót 360° z mieczem, z czasem odnowienia.
## Ruchy są kluczowane ręcznie: krótki zamach, bardzo szybkie cięcie (ostre wygładzenie),
## chwila zawieszenia. Ostrze zostawia biały ślad, każde cięcie ma proceduralny świst.
extends Node

signal impact(strength: float)
## cios dosięgnął przeciwnika (do zatrzymania klatki i wstrząsu)
signal hit_landed(strength: float)

const Figure = preload("res://scripts/figure.gd")

const TRAIL_LIFE := 0.15
## ile po skończeniu ciosu można jeszcze kliknąć, żeby kontynuować combo
const COMBO_GRACE := 0.35
const SPIN_COOLDOWN := 2.5
## próbki śladu na klatkę: cięcie trwa kilka klatek, więc bez tego łuk byłby kanciasty
const TRAIL_SUBSTEPS := 6
## bazowy obrót broni w dłoni (figure.gd) i obrót „ostrze w przedłużeniu ręki”
const WEAPON_REST_X := -1.05

# Poza: [ax, ay, az, chest, lean] = obrót lewej ręki (X: 0 w dół, PI/2 do przodu, PI w górę;
# Y: + w lewo; Z: - na zewnątrz), skręt barków, pochylenie ciała (ujemne = do przodu).
# Klucz: [czas 0..1, poza, rwane?] — rwane przejście startuje gwałtownie i hamuje (ease-out).
const MOVES := {
	"slash1": {
		"dur": 0.3, "trail": [0.2, 0.5], "lunge": 3.0, "cancel": 0.5, "impact": 0.0,
		"keys": [
			[0.0, [0.4, 0.0, -0.2, 0.0, 0.0], false],
			[0.2, [2.6, 0.45, -0.6, 0.45, 0.05], true],
			[0.42, [0.75, -0.75, 0.3, -0.45, -0.18], true],
			[1.0, [0.8, -0.6, 0.25, -0.35, -0.12], false],
		],
	},
	"slash2": {
		"dur": 0.28, "trail": [0.18, 0.48], "lunge": 3.0, "cancel": 0.5, "impact": 0.0,
		"keys": [
			[0.0, [0.8, -0.6, 0.25, -0.35, -0.12], false],
			[0.18, [1.45, -1.35, 0.0, -0.6, -0.05], true],
			[0.42, [1.5, 1.55, 0.0, 0.65, -0.16], true],
			[1.0, [1.3, 1.3, -0.1, 0.45, -0.1], false],
		],
	},
	"slash3": {
		"dur": 0.46, "trail": [0.26, 0.52], "lunge": 6.0, "cancel": 1.0, "impact": 0.45,
		"keys": [
			# kończący: nisko przez ciało, potem mocno skośnie w górę na zewnątrz (poza parasolem)
			[0.0, [1.3, 1.3, -0.1, 0.45, -0.1], false],
			[0.26, [0.35, -1.05, 0.55, -0.7, -0.3], true],
			[0.46, [2.25, 1.35, -0.95, 0.75, 0.04], true],
			[1.0, [2.0, 1.2, -0.8, 0.6, 0.0], false],
		],
	},
	# Wir: ręka wyprostowana w bok, szybki obrót; można go użyć w biegu (mobile),
	# a ślad sięga dalej niż ostrze (reach), jak podmuch cięcia
	"spin": {
		"dur": 0.34, "trail": [0.06, 0.86], "lunge": 0.0, "cancel": 1.0, "impact": 0.6,
		"spin": [0.06, 0.8], "mobile": true, "reach": 1.0,
		"keys": [
			[0.0, [0.4, 0.0, -0.2, 0.0, 0.0], false],
			[0.06, [1.57, 1.45, -0.05, 0.5, -0.1], true],
			[0.8, [1.57, 1.45, -0.05, 0.5, -0.12], false],
			[1.0, [0.7, 0.4, -0.2, 0.1, -0.06], false],
		],
	},
}
const COMBO_NEXT := {"slash1": "slash2", "slash2": "slash3"}
## [obrażenia, odrzut, zasięg, połowa kąta łuku w stopniach]
const DAMAGE := {
	"slash1": [24.0, 4.0, 2.5, 80.0],
	"slash2": [24.0, 5.0, 2.5, 95.0],
	"slash3": [45.0, 12.0, 2.7, 85.0],
	"spin": [30.0, 9.0, 3.1, 180.0],
}

var figure: Node3D  # visual gracza (figure.gd)
var active: bool:
	get:
		return _move != ""
## ruch, w trakcie którego postać może dalej chodzić i biec (Wir)
var mobile: bool:
	get:
		return _move != "" and MOVES[_move].get("mobile", false)
var spin_cooldown := 0.0

var _move := ""
var _t := 0.0
var _yaw := 0.0
var _queued := false
var _queued_dir := Vector3.ZERO
var _last_combo := ""
var _since_end := 99.0
var _weight := 0.0
var _pose: Array = [0.4, 0.0, -0.2, 0.0, 0.0]
var _whooshed := false
var _impacted := false
var _clock := 0.0
var _trail: Array = []  # [base, tip, czas]
var _trail_mesh: ImmediateMesh
var _audio: AudioStreamPlayer
var _whooshes: Dictionary = {}
var _hit: Array = []  # przeciwnicy trafieni bieżącym ciosem


func _ready() -> void:
	_trail_mesh = ImmediateMesh.new()
	var mi := MeshInstance3D.new()
	mi.mesh = _trail_mesh
	mi.top_level = true
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 16384.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	mi.material_override = m
	add_child(mi)

	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	_whooshes["slash1"] = _make_whoosh(rng, 0.17, 1700.0)
	_whooshes["slash2"] = _make_whoosh(rng, 0.16, 2000.0)
	_whooshes["slash3"] = _make_whoosh(rng, 0.22, 1200.0)
	_whooshes["spin"] = _make_whoosh(rng, 0.38, 1500.0)
	_audio = AudioStreamPlayer.new()
	_audio.max_polyphony = 3
	_audio.volume_db = -9.0
	add_child(_audio)


## Podstawowy atak: zaczyna combo albo zapamiętuje kliknięcie, by przejść do kolejnego cięcia.
func attack(dir: Vector3) -> void:
	if _move == "":
		var next := "slash1"
		if _since_end < COMBO_GRACE and COMBO_NEXT.has(_last_combo):
			next = COMBO_NEXT[_last_combo]
		_start(next, dir)
	elif COMBO_NEXT.has(_move) and _t / MOVES[_move].dur > 0.2:
		_queued = true
		_queued_dir = dir


## Umiejętność „Wir”; zwraca false, jeśli trwa odnowienie.
func skill(dir: Vector3) -> bool:
	if spin_cooldown > 0.0 or _move == "spin":
		return false
	spin_cooldown = SPIN_COOLDOWN
	_start("spin", dir)
	return true


## Prędkość krótkiego wypadu do przodu podczas cięcia (gracz ją stosuje zamiast chodu).
func lunge_velocity() -> Vector3:
	if _move == "":
		return Vector3.ZERO
	var m: Dictionary = MOVES[_move]
	var a: float = m.trail[0] - 0.05
	var u: float = _t / m.dur
	if u < a or u > a + 0.3:
		return Vector3.ZERO
	var k: float = 1.0 - (u - a) / 0.3
	return Vector3(-sin(_yaw), 0, -cos(_yaw)) * m.lunge * k * k


func _start(move: String, dir: Vector3) -> void:
	_move = move
	_t = 0.0
	_queued = false
	_hit.clear()
	_whooshed = false
	_impacted = false
	dir.y = 0.0
	if dir.length() > 0.01:
		_yaw = atan2(-dir.x, -dir.z)
	else:
		_yaw = figure.rotation.y
	# zwrot w stronę kursora natychmiast, bez obracania się — ruch ma być rwany
	figure.rotation.y = _yaw
	if Figure.is_skeletal(figure):
		# postać ze szkieletem: cios gra animacja, rozciągnięta do czasu trwania ruchu
		figure.play_action(move, MOVES[move].dur)


## Wywoływane przez gracza po Figure.animate: nakłada pozę ataku na pozę chodu.
func update(delta: float) -> void:
	_clock += delta
	spin_cooldown = maxf(spin_cooldown - delta, 0.0)
	_since_end += delta

	# postać ze szkieletem (mixamo_character.gd) ma pozy z animacji; proceduralną pozujemy tutaj
	var posed := not Figure.is_skeletal(figure)
	var holder := Figure.weapon_holder(figure)
	var body: Node3D
	var chest: Node3D
	var arm: Node3D
	var leg_l: Node3D
	var leg_r: Node3D
	var loco := []
	if posed:
		body = figure.get_node("Body") as Node3D
		chest = body.get_node("Chest") as Node3D
		arm = chest.get_node("ArmL") as Node3D
		leg_l = body.get_node("Pelvis/LegL") as Node3D
		leg_r = body.get_node("Pelvis/LegR") as Node3D
		# poza chodu z tej klatki — od niej mieszamy
		loco = [arm.rotation, chest.rotation.y, body.rotation.x, leg_l.rotation.x, leg_r.rotation.x]

	var t_prev := _t
	if _move != "":
		_t += delta
		var m: Dictionary = MOVES[_move]
		var u: float = _t / m.dur
		if not _whooshed and u >= m.trail[0]:
			_whooshed = true
			_audio.stream = _whooshes[_move]
			_audio.pitch_scale = randf_range(0.93, 1.08)
			_audio.play()
		if not _impacted and m.impact > 0.0 and u >= m.impact:
			_impacted = true
			impact.emit(0.6 if _move == "spin" else 1.0)
		if _queued and u >= m.cancel:
			var next: String = COMBO_NEXT[_move]
			_start(next, _queued_dir)
			t_prev = 0.0
		elif u >= 1.0:
			_last_combo = _move
			_since_end = 0.0
			_move = ""

	var target_w := 1.0 if _move != "" else 0.0
	_weight = move_toward(_weight, target_w, delta / (0.03 if _move != "" else 0.14))

	if _move != "":
		var m: Dictionary = MOVES[_move]
		for i in TRAIL_SUBSTEPS:
			var f := float(i + 1) / TRAIL_SUBSTEPS
			var tt := lerpf(t_prev, _t, f)
			var u: float = tt / m.dur
			if posed:
				_pose = _sample(m, u)
				_apply(body, chest, arm, holder, leg_l, leg_r, loco, _pose, _weight, not m.get("mobile", false))
			if m.has("spin"):
				var s0: float = m.spin[0]
				var s1: float = m.spin[1]
				var sp := clampf((u - s0) / (s1 - s0), 0.0, 1.0)
				figure.rotation.y = _yaw + TAU * sp * sp * (3.0 - 2.0 * sp)
			else:
				figure.rotation.y = _yaw
			if u >= m.trail[0] and u <= m.trail[1]:
				_push_trail(holder, _clock - delta * (1.0 - f), m.get("reach", 0.0))
	elif _weight > 0.0 and posed:
		_apply(body, chest, arm, holder, leg_l, leg_r, loco, _pose, _weight, _last_combo != "spin")

	_check_hits()
	_draw_trail()


## Każdy przeciwnik może oberwać tylko raz na cios, w czasie trwania śladu ostrza.
func _check_hits() -> void:
	if _move == "":
		return
	var m: Dictionary = MOVES[_move]
	var u: float = _t / m.dur
	if u < m.trail[0] or u > m.trail[1]:
		return
	var d: Array = DAMAGE[_move]
	var origin := figure.global_position
	var facing := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var landed := 0.0
	for e in figure.get_tree().get_nodes_in_group("enemies"):
		if e in _hit or not e.is_alive():
			continue
		var to: Vector3 = e.global_position - origin
		to.y = 0.0
		if to.length() > d[2]:
			continue
		if d[3] < 180.0 and rad_to_deg(facing.angle_to(to)) > d[3]:
			continue
		_hit.append(e)
		e.hit(d[0], to, d[1])
		landed = maxf(landed, d[0])
	if landed > 0.0:
		hit_landed.emit(landed / 45.0)


func _sample(m: Dictionary, u: float) -> Array:
	var keys: Array = m.keys
	if u <= 0.0:
		return keys[0][1]
	for k in range(1, keys.size()):
		if u <= keys[k][0]:
			var a: Array = keys[k - 1]
			var b: Array = keys[k]
			var f: float = (u - a[0]) / (b[0] - a[0])
			# rwane: gwałtowny start i ostre hamowanie; zwykłe: łagodne
			f = 1.0 - pow(1.0 - f, 4.0) if b[2] else f * f * (3.0 - 2.0 * f)
			var out := []
			for j in 5:
				out.append(lerpf(a[1][j], b[1][j], f))
			return out
	return keys[keys.size() - 1][1]


func _apply(body: Node3D, chest: Node3D, arm: Node3D, holder: Node3D, leg_l: Node3D, leg_r: Node3D,
		loco: Array, pose: Array, w: float, stance := true) -> void:
	var arm_loco: Vector3 = loco[0]
	arm.rotation = arm_loco.lerp(Vector3(pose[0], pose[1], pose[2]), w)
	chest.rotation.y = lerpf(loco[1], pose[3], w)
	body.rotation.x = lerpf(loco[2], pose[4], w)
	# ostrze w przedłużeniu ręki
	holder.rotation.x = lerpf(0.0, -PI / 2.0 - WEAPON_REST_X, w)
	if not stance:
		return  # w ruchu nogi zostają z animacji chodu
	# szeroka, pewna postawa: lewa noga z przodu
	leg_l.rotation.x = lerpf(loco[3], 0.4, w)
	leg_r.rotation.x = lerpf(loco[4], -0.35, w)


func _push_trail(holder: Node3D, time: float, reach := 0.0) -> void:
	if holder.get_child_count() == 0:
		return
	var weapon := holder.get_child(holder.get_child_count() - 1) as Node3D
	var xf := weapon.global_transform
	_trail.append([xf * Vector3(0, 0, -0.3), xf * Vector3(0, 0, -1.02 - reach), time])


func _draw_trail() -> void:
	while _trail.size() > 0 and _clock - float(_trail[0][2]) > TRAIL_LIFE:
		_trail.pop_front()
	_trail_mesh.clear_surfaces()
	if _trail.size() < 2:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for s in _trail:
		var age := clampf((_clock - float(s[2])) / TRAIL_LIFE, 0.0, 1.0)
		var life := 1.0 - age
		# wstęga zwęża się ku czubkowi ostrza i blednie z wiekiem
		var tip: Vector3 = s[1]
		var base: Vector3 = tip.lerp(s[0], life)
		var a := life * life
		_trail_mesh.surface_set_color(Color(1, 1, 1, a * 0.15))
		_trail_mesh.surface_add_vertex(base)
		_trail_mesh.surface_set_color(Color(1, 1, 1, a))
		_trail_mesh.surface_add_vertex(tip)
	_trail_mesh.surface_end()


## Świst: szum pasmowy, którego środek pasma najpierw rośnie, potem opada.
func _make_whoosh(rng: RandomNumberGenerator, length_s: float, center_hz: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * length_s)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var bp := 0.0
	for i in n:
		var x := float(i) / n
		var env := sin(PI * pow(x, 0.6)) * (1.0 - x * 0.3)
		var fc := center_hz * (0.5 + 0.9 * sin(PI * x))
		var g := clampf(TAU * fc / rate, 0.0, 0.95)
		var noise := rng.randf() * 2.0 - 1.0
		# prosty filtr pasmowy (state-variable)
		lp += g * bp
		var hp := noise - lp - 0.6 * bp
		bp += g * hp
		var s := clampf(bp * env * 0.9, -1.0, 1.0)
		data.encode_s16(i * 2, int(s * 32767.0 * 0.7))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
